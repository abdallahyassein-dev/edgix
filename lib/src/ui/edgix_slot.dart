import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../core/edgix_engine.dart';
import '../core/quick_back_detector.dart';
import '../models/user_context.dart';
import 'edgix_item.dart';

/// Callback invoked when a user interacts with an [EdgixItem].
typedef EdgixInteractionCallback = void Function(
  String itemId,
  int timeToTapMs,
);

/// Optional builder controlling how ranked [children] are laid out
/// (defaults to a vertical [Column] with `MainAxisSize.min`).
typedef EdgixSlotLayoutBuilder = Widget Function(
  BuildContext context,
  List<Widget> children,
);

/// A plug-and-play widget that dynamically orders [candidates] on-device
/// via [EdgixEngine] while enforcing UX guardrails:
///
/// - **No Mid-Session Layout Shift:** Ranking runs strictly once at screen /
///   session entry and stays locked for the lifetime of this widget state.
/// - **Muscle Memory Guardrails:** Respects [pinnedIds] (locked in their exact
///   original indices) and [EdgixEngine]'s Shadow Warm-Up threshold.
/// - **Smooth Transitions:** Uses [AnimatedSwitcher] with configurable
///   [transitionDuration] and [transitionCurve].
/// - **Passive Auto-Telemetry:** Automatically measures `Time-to-Tap`,
///   `card_clicked` (`isTop3`), bypassed `ignore` penalties, and `quick_back`
///   detection without interfering with child button/gesture handlers.
class EdgixSlot extends StatefulWidget {
  /// Creates an [EdgixSlot].
  const EdgixSlot({
    super.key,
    required this.slotId,
    required this.context,
    required this.candidates,
    this.pinnedIds = const <String>[],
    this.warmBiasPriors = const <String, double>{},
    this.engine,
    this.quickBackDetector,
    this.onInteraction,
    this.layoutBuilder,
    this.enableTransitions = true,
    this.transitionDuration = const Duration(milliseconds: 280),
    this.transitionCurve = Curves.easeOutCubic,
    this.transitionBuilder,
    this.ignoreDwellThresholdMs = 1500,
    this.nowProvider,
  });

  /// Unique identifier for this adaptive UI slot (e.g. `'home_quick_actions'`).
  final String slotId;

  /// Contextual snapshot captured at screen/session entry.
  final UserContext context;

  /// Candidate widgets eligible for adaptive ordering.
  final List<EdgixItem> candidates;

  /// Item IDs that must never be reordered (Guardrail).
  final List<String> pinnedIds;

  /// Optional warm bias priors (`b[0]`) for cold-start initialization.
  final Map<String, double> warmBiasPriors;

  /// Optional [EdgixEngine] instance. Falls back to
  /// [EdgixEngine.defaultInstance]; if both are `null`, renders [candidates]
  /// in their static order without throwing.
  final EdgixEngine? engine;

  /// Optional [QuickBackDetector] override (defaults to
  /// [QuickBackDetector.instance]).
  final QuickBackDetector? quickBackDetector;

  /// Optional manual interaction callback invoked alongside Auto-Telemetry.
  final EdgixInteractionCallback? onInteraction;

  /// Optional layout builder (e.g., `Row`, `Wrap`, `Column`). Defaults to a
  /// vertical [Column] with `MainAxisSize.min`.
  final EdgixSlotLayoutBuilder? layoutBuilder;

  /// Whether to wrap the slot in an [AnimatedSwitcher] transition when the
  /// initial session order resolves. Defaults to `true`.
  ///
  /// Automatically bypassed when `false`, when [transitionDuration] is
  /// [Duration.zero], or when the user disables OS animations via Accessibility.
  final bool enableTransitions;

  /// Duration of the smooth visual transition when [enableTransitions] is `true`.
  final Duration transitionDuration;

  /// Animation curve for smooth transitions.
  final Curve transitionCurve;

  /// Optional custom transition builder (e.g., slide or scale) passed to
  /// [AnimatedSwitcher]. Defaults to [AnimatedSwitcher.defaultTransitionBuilder].
  final AnimatedSwitcherTransitionBuilder? transitionBuilder;

  /// Minimum view duration (in milliseconds) before leaving a slot with zero
  /// taps counts as ignoring the top movable candidate.
  final int ignoreDwellThresholdMs;

  /// Optional clock override for deterministic widget tests.
  final DateTime Function()? nowProvider;

  @override
  State<EdgixSlot> createState() => _EdgixSlotState();
}

class _EdgixSlotState extends State<EdgixSlot> {
  static const double _maxTapSlopPx = 18.0;

  late DateTime _mountedAt;
  late List<String> _lockedOrder;
  Float64List? _sessionContextVector;

  final Set<String> _tappedIds = <String>{};
  int? _highestTappedPosition;
  final Map<int, Offset> _pointerDownPositions = <int, Offset>{};
  bool _hasRankedForSession = false;

  EdgixEngine? get _activeEngine =>
      widget.engine ?? EdgixEngine.defaultInstance;

  QuickBackDetector get _quickBackDetector =>
      widget.quickBackDetector ?? QuickBackDetector.instance;

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _initSessionState();
  }

  void _initSessionState() {
    _mountedAt = _now();
    _tappedIds.clear();
    _highestTappedPosition = null;
    _hasRankedForSession = false;
    _lockedOrder = widget.candidates
        .map((item) => item.id)
        .toList(growable: false);

    final engine = _activeEngine;
    if (engine != null) {
      _sessionContextVector = engine.encoder.encode(widget.context);
      _rankOnceForSession(engine);
    } else {
      _sessionContextVector = null;
    }
  }

  Future<void> _rankOnceForSession(EdgixEngine engine) async {
    final vec = _sessionContextVector;
    if (_hasRankedForSession || vec == null || widget.candidates.length <= 1) {
      return;
    }
    _hasRankedForSession = true;

    final candidateIds = widget.candidates
        .map((c) => c.id)
        .toList(growable: false);
    final ranked = await engine.rankSlot(
      slotId: widget.slotId,
      contextVector: vec,
      candidateIds: candidateIds,
      pinnedIds: widget.pinnedIds,
      warmBiasPriors: widget.warmBiasPriors,
    );

    if (!mounted) {
      return;
    }

    if (!_listEquals(_lockedOrder, ranked)) {
      setState(() {
        _lockedOrder = ranked;
      });
    }
  }

  @override
  void didUpdateWidget(covariant EdgixSlot oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Only start a new session if the slotId itself changed.
    // Rebuilds with new UserContext or updated engine weights MUST NOT trigger
    // mid-session layout shifts!
    if (oldWidget.slotId != widget.slotId) {
      _recordSessionIgnores(oldWidget);
      _initSessionState();
      return;
    }

    // Reconcile candidate additions/removals without reordering existing items.
    final currentIds = widget.candidates.map((c) => c.id).toSet();
    final reconciled = <String>[
      for (final id in _lockedOrder)
        if (currentIds.contains(id)) id,
      for (final item in widget.candidates)
        if (!_lockedOrder.contains(item.id)) item.id,
    ];
    if (!_listEquals(_lockedOrder, reconciled)) {
      _lockedOrder = List<String>.unmodifiable(reconciled);
    }

    // If candidates arrived asynchronously from a backend (previously empty),
    // rank them once now and lock the order for the remainder of the session.
    final engine = _activeEngine;
    if (!_hasRankedForSession &&
        engine != null &&
        widget.candidates.length > 1) {
      _sessionContextVector ??= engine.encoder.encode(widget.context);
      _rankOnceForSession(engine);
    }
  }

  @override
  void dispose() {
    _recordSessionIgnores(widget);
    super.dispose();
  }

  void _recordSessionIgnores(EdgixSlot targetWidget) {
    final engine = targetWidget.engine ?? EdgixEngine.defaultInstance;
    final vec = _sessionContextVector;
    if (engine == null ||
        engine.isDisposed ||
        vec == null ||
        !engine.config.enableAutoTelemetry) {
      return;
    }

    final pinnedSet = targetWidget.pinnedIds.toSet();

    if (_highestTappedPosition != null) {
      // Any non-pinned item placed above the tapped item was bypassed/ignored.
      final limit = _highestTappedPosition!;
      for (var i = 0; i < limit && i < _lockedOrder.length; i++) {
        final id = _lockedOrder[i];
        if (!pinnedSet.contains(id) && !_tappedIds.contains(id)) {
          unawaited(
            engine.recordIgnore(
              slotId: targetWidget.slotId,
              itemId: id,
              contextVector: vec,
            ),
          );
        }
      }
      return;
    }

    // No card was tapped at all: if user viewed the slot long enough, apply
    // mild ignore penalty to the top non-pinned candidate.
    final dwellMs = _now().difference(_mountedAt).inMilliseconds;
    if (dwellMs >= targetWidget.ignoreDwellThresholdMs) {
      for (final id in _lockedOrder) {
        if (!pinnedSet.contains(id)) {
          unawaited(
            engine.recordIgnore(
              slotId: targetWidget.slotId,
              itemId: id,
              contextVector: vec,
            ),
          );
          break;
        }
      }
    }
  }

  void _handleItemTap(String itemId, int position) {
    final tapTime = _now();
    final elapsedMs = tapTime.difference(_mountedAt).inMilliseconds;
    final timeToTapMs = elapsedMs < 0 ? 0 : elapsedMs;

    _tappedIds.add(itemId);
    if (_highestTappedPosition == null || position > _highestTappedPosition!) {
      _highestTappedPosition = position;
    }

    widget.onInteraction?.call(itemId, timeToTapMs);

    final engine = _activeEngine;
    final vec = _sessionContextVector;
    if (engine == null || vec == null || !engine.config.enableAutoTelemetry) {
      return;
    }

    unawaited(
      engine.recordTap(
        slotId: widget.slotId,
        itemId: itemId,
        contextVector: vec,
        timeToTapMs: timeToTapMs,
        position: position,
        emitClickTelemetry: true,
      ),
    );

    final detector = _quickBackDetector;
    detector.onQuickBack = (event) {
      unawaited(
        engine.recordQuickBack(
          slotId: event.slotId,
          itemId: event.cardId!,
          contextVector: vec,
          dwellTimeMs: event.dwellTimeMs,
          position: event.position,
        ),
      );
    };
    detector.recordCardTap(
      slotId: widget.slotId,
      cardId: itemId,
      position: position,
      mode: engine.config.mode,
      timestamp: tapTime,
    );
  }

  @override
  Widget build(BuildContext context) {
    final byId = <String, EdgixItem>{
      for (final item in widget.candidates) item.id: item,
    };

    final orderedChildren = <Widget>[];
    for (var i = 0; i < _lockedOrder.length; i++) {
      final id = _lockedOrder[i];
      final item = byId[id];
      if (item == null) {
        continue;
      }
      final position = orderedChildren.length;
      orderedChildren.add(
        KeyedSubtree(
          key: ValueKey<String>(item.id),
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (event) {
              _pointerDownPositions[event.pointer] = event.position;
            },
            onPointerCancel: (event) {
              _pointerDownPositions.remove(event.pointer);
            },
            onPointerUp: (event) {
              final downPos = _pointerDownPositions.remove(event.pointer);
              if (downPos != null &&
                  (event.position - downPos).distance <= _maxTapSlopPx) {
                _handleItemTap(item.id, position);
              }
            },
            child: item.widget,
          ),
        ),
      );
    }

    final layout = widget.layoutBuilder != null
        ? widget.layoutBuilder!(context, orderedChildren)
        : Column(mainAxisSize: MainAxisSize.min, children: orderedChildren);

    final osDisablesAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final shouldAnimate =
        widget.enableTransitions &&
        widget.transitionDuration > Duration.zero &&
        !osDisablesAnimations;

    if (!shouldAnimate) {
      return layout;
    }

    return AnimatedSwitcher(
      duration: widget.transitionDuration,
      switchInCurve: widget.transitionCurve,
      switchOutCurve: widget.transitionCurve,
      transitionBuilder:
          widget.transitionBuilder ?? AnimatedSwitcher.defaultTransitionBuilder,
      child: KeyedSubtree(
        key: ValueKey<String>(_lockedOrder.join('|')),
        child: layout,
      ),
    );
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}

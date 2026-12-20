import 'dart:math' as math;
import 'dart:typed_data';

import '../models/edgix_config.dart';
import '../models/edgix_telemetry_event.dart';
import '../models/interaction_event.dart';
import '../models/user_context.dart';
import '../storage/in_memory_storage_adapter.dart';
import '../storage/storage_adapter.dart';
import 'bandit_policy.dart';
import 'context_feature_encoder.dart';
import 'epsilon_greedy_explorer.dart';
import 'lin_ucb_policy.dart';
import 'reward_calculator.dart';

/// Factory signature for creating a per-slot [BanditPolicy] instance.
typedef BanditPolicyFactory = BanditPolicy Function(
  int dimension,
  EdgixConfig config,
);

/// Pure-Dart orchestrator for the On-Device Edgix.
///
/// Connects [BanditPolicy] (defaulting to Discounted [LinUcbPolicy]),
/// [StorageAdapter], [ContextFeatureEncoder], Shadow Warm-Up, `pinnedIds`
/// guardrails, `staticControl` A/B mode, and `ranking_latency_ms` telemetry.
///
/// Contains zero Flutter imports and supports deterministic clock injection
/// for fast offline simulations.
class EdgixEngine {
  /// Creates an [EdgixEngine] instance.
  ///
  /// - [storage] defaults to [InMemoryStorageAdapter] if omitted.
  /// - [clock] defaults to `DateTime.now`; inject a fixed/stepped clock in
  ///   tests and simulations for full determinism.
  /// - [policyFactory] defaults to Discounted [LinUcbPolicy] and allows
  ///   swapping scoring strategies without touching storage or guardrails.
  EdgixEngine({
    this.config = const EdgixConfig(),
    StorageAdapter? storage,
    this.encoder = const ContextFeatureEncoder(),
    this.rewardCalculator = const RewardCalculator(),
    DateTime Function()? clock,
    math.Random? random,
    BanditPolicyFactory? policyFactory,
  }) : _storage = storage ?? InMemoryStorageAdapter(),
       _clock = clock ?? DateTime.now,
       _explorer = EpsilonGreedyExplorer(
         explorationRate: config.explorationRate,
         random: random,
       ),
       _policyFactory = policyFactory ?? _defaultPolicyFactory;

  static BanditPolicy _defaultPolicyFactory(int dimension, EdgixConfig config) {
    return LinUcbPolicy(
      dimension: dimension,
      alpha: config.linUcbAlpha,
      lambda: config.linUcbLambda,
      gamma: config.discountGamma,
    );
  }

  /// Optional shared default engine instance used by static convenience hooks.
  static EdgixEngine? defaultInstance;

  /// Active SDK configuration.
  final EdgixConfig config;

  /// Active context feature encoder.
  final ContextFeatureEncoder encoder;

  /// Active reward shaping function for taps, ignores, and quick-backs.
  final RewardCalculator rewardCalculator;

  final StorageAdapter _storage;
  final DateTime Function() _clock;
  final EpsilonGreedyExplorer _explorer;
  final BanditPolicyFactory _policyFactory;

  final Map<String, BanditPolicy> _policiesBySlot = <String, BanditPolicy>{};
  bool _disposed = false;

  /// Active local storage adapter.
  StorageAdapter get storage => _storage;

  /// Whether [dispose] has been called on this engine.
  bool get isDisposed => _disposed;

  /// Initializes the underlying [StorageAdapter].
  Future<void> initialize() {
    _disposed = false;
    return _storage.initialize();
  }

  /// Closes the underlying [StorageAdapter] and clears in-memory policy cache.
  Future<void> dispose() async {
    _disposed = true;
    _policiesBySlot.clear();
    await _storage.close();
  }

  /// Hydrates (if needed) and returns the [BanditPolicy] for [slotId].
  Future<BanditPolicy> _getOrLoadPolicy(String slotId) async {
    final existing = _policiesBySlot[slotId];
    if (existing != null) {
      return existing;
    }

    final policy = _policyFactory(encoder.dimension, config);
    if (policy is LinUcbPolicy) {
      final persistedArms = await _storage.getSlotArmStates(slotId);
      if (persistedArms.isNotEmpty) {
        policy.loadArmStates(persistedArms.values);
      }
    }
    _policiesBySlot[slotId] = policy;
    return policy;
  }

  /// Convenience wrapper around [rankSlot] that encodes [context] using
  /// [encoder] before ranking.
  Future<List<String>> rankSlotForContext({
    required String slotId,
    required UserContext context,
    required List<String> candidateIds,
    List<String> pinnedIds = const <String>[],
    Map<String, double> warmBiasPriors = const <String, double>{},
    bool countSession = true,
  }) {
    return rankSlot(
      slotId: slotId,
      contextVector: encoder.encode(context),
      candidateIds: candidateIds,
      pinnedIds: pinnedIds,
      warmBiasPriors: warmBiasPriors,
      countSession: countSession,
    );
  }

  /// Ranks [candidateIds] for [slotId] given an encoded [Float64List]
  /// [contextVector], respecting:
  /// - [EdgixMode.staticControl] (preserves original order untouched).
  /// - Shadow Warm-Up (`sessionCount < config.minSessionsBeforeReorder`).
  /// - [pinnedIds] (locked in their exact original indices).
  /// - Emits a `ranking_latency_ms` [EdgixTelemetryEvent] via
  ///   [EdgixConfig.onTelemetryEvent].
  Future<List<String>> rankSlot({
    required String slotId,
    required Float64List contextVector,
    required List<String> candidateIds,
    List<String> pinnedIds = const <String>[],
    Map<String, double> warmBiasPriors = const <String, double>{},
    bool countSession = true,
  }) async {
    final policy = await _getOrLoadPolicy(slotId);
    if (policy is LinUcbPolicy && warmBiasPriors.isNotEmpty) {
      for (final entry in warmBiasPriors.entries) {
        policy.ensureArm(entry.key, initialBiasPrior: entry.value);
      }
    }

    final currentSessionCount = await _storage.getSessionCount(slotId);
    final effectiveSessionCount = countSession
        ? currentSessionCount + 1
        : currentSessionCount;

    // Measure pure synchronous on-device inference latency (excluding async
    // storage I/O and Flutter frame-scheduling gaps across awaits).
    final stopwatch = Stopwatch()..start();
    final List<String> result;
    if (config.mode == EdgixMode.staticControl ||
        effectiveSessionCount < config.minSessionsBeforeReorder ||
        candidateIds.length <= 1) {
      // Static control or Shadow Warm-Up: preserve exact default order.
      result = List<String>.unmodifiable(candidateIds);
    } else {
      result = _rankRespectingPinned(
        policy: policy,
        contextVector: contextVector,
        candidateIds: candidateIds,
        pinnedIds: pinnedIds,
      );
    }
    stopwatch.stop();

    if (countSession) {
      await _storage.incrementSessionCount(slotId);
    }

    config.onTelemetryEvent?.call(
      EdgixTelemetryEvent.rankingLatency(
        slotId: slotId,
        latencyMs: stopwatch.elapsedMicroseconds / 1000.0,
        candidateCount: candidateIds.length,
        mode: config.mode,
        timestamp: _clock(),
      ),
    );

    return result;
  }

  List<String> _rankRespectingPinned({
    required BanditPolicy policy,
    required Float64List contextVector,
    required List<String> candidateIds,
    required List<String> pinnedIds,
  }) {
    if (pinnedIds.isEmpty) {
      final ranked = policy.rank(
        contextVector: contextVector,
        candidateIds: candidateIds,
      );
      return List<String>.unmodifiable(_explorer.maybeExplore(ranked));
    }

    final pinnedSet = pinnedIds.toSet();
    final movableIds = <String>[];
    for (final id in candidateIds) {
      if (!pinnedSet.contains(id)) {
        movableIds.add(id);
      }
    }

    if (movableIds.length <= 1) {
      return List<String>.unmodifiable(candidateIds);
    }

    final rankedMovable = _explorer.maybeExplore(
      policy.rank(contextVector: contextVector, candidateIds: movableIds),
    );

    final merged = List<String>.filled(candidateIds.length, '');
    var movableCursor = 0;
    for (var i = 0; i < candidateIds.length; i++) {
      final id = candidateIds[i];
      if (pinnedSet.contains(id)) {
        merged[i] = id;
      } else {
        merged[i] = rankedMovable[movableCursor++];
      }
    }

    return List<String>.unmodifiable(merged);
  }

  /// Records observed feedback ([reward]) for [itemId] in [slotId] under
  /// [contextVector], updating the bandit model and persisting both the
  /// updated [ArmModelState] and [InteractionEvent] locally.
  ///
  /// When [emitClickTelemetry] is `true` and [position] is provided, emits a
  /// privacy-safe `card_clicked` [EdgixTelemetryEvent].
  Future<void> recordFeedback({
    required String slotId,
    required String itemId,
    required Float64List contextVector,
    required double reward,
    InteractionType type = InteractionType.tap,
    int? position,
    int? timeToTapMs,
    bool emitClickTelemetry = false,
  }) async {
    if (_disposed) {
      return;
    }
    final now = _clock();
    final policy = await _getOrLoadPolicy(slotId);
    if (_disposed) {
      return;
    }

    policy.update(itemId: itemId, contextVector: contextVector, reward: reward);

    if (policy is LinUcbPolicy) {
      final armState = policy.exportArmState(
        slotId: slotId,
        itemId: itemId,
        updatedAt: now,
      );
      if (_disposed) {
        return;
      }
      await _storage.saveArmState(armState);
    }

    if (_disposed) {
      return;
    }
    await _storage.saveEvent(
      InteractionEvent(
        slotId: slotId,
        itemId: itemId,
        type: type,
        timestamp: now,
        timeToTapMs: timeToTapMs,
        reward: reward,
        contextVector: contextVector,
      ),
    );

    if (emitClickTelemetry && position != null) {
      config.onTelemetryEvent?.call(
        EdgixTelemetryEvent.cardClicked(
          slotId: slotId,
          cardId: itemId,
          position: position,
          mode: config.mode,
          timestamp: now,
        ),
      );
    }
  }

  /// Records a tap interaction using [rewardCalculator] (`+1.0` for fast taps,
  /// decaying smoothly down to `+0.25` for slower taps).
  Future<void> recordTap({
    required String slotId,
    required String itemId,
    required Float64List contextVector,
    int? timeToTapMs,
    int? position,
    bool emitClickTelemetry = true,
  }) {
    return recordFeedback(
      slotId: slotId,
      itemId: itemId,
      contextVector: contextVector,
      reward: rewardCalculator.forTap(timeToTapMs: timeToTapMs),
      type: InteractionType.tap,
      position: position,
      timeToTapMs: timeToTapMs,
      emitClickTelemetry: emitClickTelemetry,
    );
  }

  /// Records an ignored candidate using [rewardCalculator]'s negative penalty.
  Future<void> recordIgnore({
    required String slotId,
    required String itemId,
    required Float64List contextVector,
  }) {
    return recordFeedback(
      slotId: slotId,
      itemId: itemId,
      contextVector: contextVector,
      reward: rewardCalculator.forIgnore(),
      type: InteractionType.ignore,
    );
  }

  /// Records a `quick_back` / undo interaction, feeding a negative reward
  /// (`rewardCalculator.undoOrBackPenalty`, default `-0.50`) into the bandit.
  Future<void> recordQuickBack({
    required String slotId,
    required String itemId,
    required Float64List contextVector,
    int? dwellTimeMs,
    int? position,
  }) {
    return recordFeedback(
      slotId: slotId,
      itemId: itemId,
      contextVector: contextVector,
      reward: rewardCalculator.forUndoOrBack(dwellTimeMs: dwellTimeMs),
      type: InteractionType.undoOrBack,
      position: position,
    );
  }

  /// Returns the current learned linear weight vector ($\theta = A^{-1} b$)
  /// for `(slotId, itemId)` if the active policy is [LinUcbPolicy].
  Future<Float64List?> getArmWeights(String slotId, String itemId) async {
    final policy = await _getOrLoadPolicy(slotId);
    if (policy is LinUcbPolicy) {
      return policy.getWeights(itemId);
    }
    return null;
  }

  /// Clears learned state, events, and session counts for [slotId].
  Future<void> resetSlot(String slotId) async {
    _policiesBySlot.remove(slotId);
    await _storage.clearSlot(slotId);
  }

  /// Clears all locally persisted SDK data across all slots.
  Future<void> resetAll() async {
    _policiesBySlot.clear();
    await _storage.clearAll();
  }

  /// Static convenience hook matching the target Developer API snippet.
  ///
  /// Full reward calculation from [timeToTapMs] will be wired in T-07.
  static void recordReward(String itemId, int timeToTapMs) {
    // TODO(T-07): Delegate to RewardCalculator + defaultInstance.
  }
}

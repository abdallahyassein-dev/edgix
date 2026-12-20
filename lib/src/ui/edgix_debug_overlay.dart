import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../core/edgix_engine.dart';
import '../models/edgix_telemetry_event.dart';

/// Snapshot of diagnostic data rendered by [EdgixDebugOverlay].
class _DebugSnapshot {
  const _DebugSnapshot({
    required this.sessionCount,
    required this.weightsByItem,
    required this.pullCountsByItem,
  });

  final int sessionCount;
  final Map<String, Float64List> weightsByItem;
  final Map<String, int> pullCountsByItem;
}

/// Lightweight, Material-free (`widgets.dart` only) diagnostic panel displaying
/// live Discounted LinUCB model weights ($\theta$), pull counts, **Before vs
/// After** Top-3 Hit Rate, `quick_back` guardrails, and on-device
/// `ranking_latency_ms`.
///
/// Designed for internal QA, Demo Apps (T-12 / T-13), and pilot presentations.
class EdgixDebugOverlay extends StatefulWidget {
  /// Creates an [EdgixDebugOverlay] inspecting [slotId] on [engine].
  const EdgixDebugOverlay({
    super.key,
    required this.engine,
    required this.slotId,
    required this.candidateIds,
    this.telemetryEvents = const <EdgixTelemetryEvent>[],
    this.refreshToken = 0,
  });

  /// Active [EdgixEngine] to inspect.
  final EdgixEngine engine;

  /// Slot identifier being inspected.
  final String slotId;

  /// Candidate item IDs whose learned weights ($\theta$) are shown.
  final List<String> candidateIds;

  /// Collected telemetry events used to compute Top-3 Hit Rate (Before vs
  /// After), `quick_back` count, and average `ranking_latency_ms`.
  final List<EdgixTelemetryEvent> telemetryEvents;

  /// Increment this counter to trigger a live refresh of model weights.
  final int refreshToken;

  @override
  State<EdgixDebugOverlay> createState() => _EdgixDebugOverlayState();
}

class _EdgixDebugOverlayState extends State<EdgixDebugOverlay> {
  Future<_DebugSnapshot>? _snapshotFuture;

  @override
  void initState() {
    super.initState();
    _snapshotFuture = _loadSnapshot();
  }

  @override
  void didUpdateWidget(covariant EdgixDebugOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken ||
        oldWidget.slotId != widget.slotId ||
        oldWidget.engine != widget.engine ||
        oldWidget.telemetryEvents.length != widget.telemetryEvents.length) {
      _snapshotFuture = _loadSnapshot();
    }
  }

  Future<_DebugSnapshot> _loadSnapshot() async {
    final sessionCount = await widget.engine.storage.getSessionCount(
      widget.slotId,
    );
    final persistedArms = await widget.engine.storage.getSlotArmStates(
      widget.slotId,
    );

    final weightsByItem = <String, Float64List>{};
    final pullCountsByItem = <String, int>{};

    for (final id in widget.candidateIds) {
      final weights = await widget.engine.getArmWeights(widget.slotId, id);
      if (weights != null) {
        weightsByItem[id] = weights;
      }
      pullCountsByItem[id] = persistedArms[id]?.pullCount ?? 0;
    }

    return _DebugSnapshot(
      sessionCount: sessionCount,
      weightsByItem: weightsByItem,
      pullCountsByItem: pullCountsByItem,
    );
  }

  @override
  Widget build(BuildContext context) {
    final slotEvents = widget.telemetryEvents
        .where((e) => e.slotId == widget.slotId)
        .toList(growable: false);

    final clickEvents = slotEvents
        .where((e) => e.name == EdgixTelemetryEvent.cardClickedEventName)
        .toList(growable: false);
    final staticClicks = clickEvents
        .where((e) => e.variant == 'static')
        .toList(growable: false);
    final adaptiveClicks = clickEvents
        .where((e) => e.variant == 'adaptive')
        .toList(growable: false);

    final quickBacks = slotEvents
        .where((e) => e.name == EdgixTelemetryEvent.quickBackEventName)
        .length;
    final latencyEvents = slotEvents
        .where((e) => e.name == EdgixTelemetryEvent.rankingLatencyEventName)
        .toList(growable: false);

    final avgLatencyMs = latencyEvents.isEmpty
        ? 0.0
        : latencyEvents.map((e) => e.latencyMs ?? 0.0).reduce((a, b) => a + b) /
              latencyEvents.length;

    final staticTop3Pct = _top3Percent(staticClicks);
    final adaptiveTop3Pct = _top3Percent(adaptiveClicks);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Color(0xFFE2E8F0),
          fontSize: 12,
          height: 1.35,
        ),
        child: FutureBuilder<_DebugSnapshot>(
          future: _snapshotFuture,
          builder: (context, snapshot) {
            final data = snapshot.data;
            final sessionCount = data?.sessionCount ?? 0;
            final minSessions = widget.engine.config.minSessionsBeforeReorder;
            final isWarmingUp = sessionCount < minSessions;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'EDGIX • DEBUG OVERLAY',
                      style: TextStyle(
                        color: Color(0xFF38BDF8),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    _Badge(
                      label: widget.engine.config.mode.variantName
                          .toUpperCase(),
                      color: widget.engine.config.mode.variantName == 'adaptive'
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetricTile(
                      label: 'Sessions',
                      value: isWarmingUp
                          ? '$sessionCount/$minSessions (Warm-Up)'
                          : '$sessionCount (Active)',
                    ),
                    _MetricTile(
                      label: 'Avg Latency',
                      value: '${avgLatencyMs.toStringAsFixed(2)} ms',
                      valueColor: avgLatencyMs < 10.0
                          ? const Color(0xFF34D399)
                          : const Color(0xFFF87171),
                    ),
                    _MetricTile(
                      label: 'Top-3 (Static)',
                      value: staticTop3Pct == null
                          ? '—'
                          : '${staticTop3Pct.toStringAsFixed(0)}%',
                    ),
                    _MetricTile(
                      label: 'Top-3 (Adaptive)',
                      value: adaptiveTop3Pct == null
                          ? '—'
                          : '${adaptiveTop3Pct.toStringAsFixed(0)}%',
                      valueColor: const Color(0xFF34D399),
                    ),
                    _MetricTile(
                      label: 'Quick-Backs',
                      value: '$quickBacks',
                      valueColor: quickBacks == 0
                          ? const Color(0xFFE2E8F0)
                          : const Color(0xFFFBBF24),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Learned Arm Weights (Bias θ[0] & Pulls)',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                if (data != null)
                  ...widget.candidateIds.map((id) {
                    final weights = data.weightsByItem[id];
                    final bias = (weights != null && weights.isNotEmpty)
                        ? weights[0]
                        : 0.0;
                    final pulls = data.pullCountsByItem[id] ?? 0;
                    return _ArmWeightRow(
                      itemId: id,
                      biasWeight: bias,
                      pullCount: pulls,
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }

  static double? _top3Percent(List<EdgixTelemetryEvent> clicks) {
    if (clicks.isEmpty) {
      return null;
    }
    final hits = clicks.where((e) => e.isTop3 ?? false).length;
    return (hits / clicks.length) * 100.0;
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.valueColor = const Color(0xFFF8FAFC),
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ArmWeightRow extends StatelessWidget {
  const _ArmWeightRow({
    required this.itemId,
    required this.biasWeight,
    required this.pullCount,
  });

  final String itemId;
  final double biasWeight;
  final int pullCount;

  @override
  Widget build(BuildContext context) {
    final normalized = ((biasWeight + 1.0) / 2.0).clamp(0.05, 1.0);
    final barColor = biasWeight >= 0.0
        ? const Color(0xFF38BDF8)
        : const Color(0xFFF87171);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: Text(
              itemId,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: normalized,
                child: Container(
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: Text(
              'θ=${biasWeight.toStringAsFixed(2)} ($pullCount)',
              textAlign: TextAlign.end,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

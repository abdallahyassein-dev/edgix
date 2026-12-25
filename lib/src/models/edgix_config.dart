import 'edgix_telemetry_event.dart';

/// Configuration options for the on-device [EdgixEngine].
class EdgixConfig {
  /// Creates an [EdgixConfig] with sensible production defaults.
  const EdgixConfig({
    this.mode = EdgixMode.adaptive,
    this.explorationRate = 0.10,
    this.linUcbAlpha = 0.5,
    this.linUcbLambda = 1.0,
    this.discountGamma = 0.95,
    this.minSessionsBeforeReorder = 3,
    this.quickBackThresholdMs = 3000,
    this.enableAutoTelemetry = true,
    this.onTelemetryEvent,
  })  : assert(
          explorationRate >= 0.0 && explorationRate <= 1.0,
          'explorationRate must be between 0.0 and 1.0',
        ),
        assert(linUcbAlpha >= 0.0, 'linUcbAlpha must be non-negative'),
        assert(linUcbLambda > 0.0, 'linUcbLambda must be strictly positive'),
        assert(
          discountGamma > 0.0 && discountGamma <= 1.0,
          'discountGamma must be in (0.0, 1.0]',
        ),
        assert(
          minSessionsBeforeReorder >= 0,
          'minSessionsBeforeReorder must be non-negative',
        ),
        assert(
          quickBackThresholdMs > 0,
          'quickBackThresholdMs must be strictly positive',
        );

  /// Experiment execution mode (`adaptive` vs `staticControl`).
  ///
  /// In [EdgixMode.staticControl], candidate order remains untouched while
  /// identical telemetry events are emitted for fair A/B evaluation.
  final EdgixMode mode;

  /// Probability of exploring an alternative ordering (Epsilon-Greedy).
  ///
  /// Defaults to `0.10` (10% exploration) to adapt to behavior shifts
  /// without disrupting the user experience.
  final double explorationRate;

  /// Exploration-exploitation trade-off parameter (`alpha`) for LinUCB.
  final double linUcbAlpha;

  /// Ridge regularization prior (`lambda > 0`) for LinUCB cold-start
  /// initialization (`A_inv = (1 / lambda) * I_d`).
  ///
  /// Higher values shrink early weight estimates more strongly toward zero
  /// and prevent singular matrices on cold start. Defaults to `1.0`.
  final double linUcbLambda;

  /// Discount factor (`gamma` in `(0.0, 1.0]`) for Discounted LinUCB.
  ///
  /// Enables adapting to non-stationary user habits by exponentially decaying
  /// older observations (`A_inv /= gamma`, `b *= gamma`) before each update.
  /// Set to `1.0` to disable discounting. Defaults to `0.95`.
  final double discountGamma;

  /// Guardrail: minimum number of completed sessions before reordering items,
  /// protecting user muscle memory during cold start (Shadow Warm-Up).
  final int minSessionsBeforeReorder;

  /// Maximum dwell time in milliseconds after tapping a card for a return
  /// navigation to be classified as a `quick_back` guardrail event.
  ///
  /// Defaults to `3000` (3 seconds).
  final int quickBackThresholdMs;

  /// Whether [EdgixSlot] automatically tracks impressions, taps,
  /// and time-to-tap without requiring manual telemetry hooks.
  final bool enableAutoTelemetry;

  /// Optional privacy-safe callback for forwarding evaluation and guardrail
  /// events (`card_clicked`, `quick_back`, `ranking_latency_ms`) to the host
  /// app's analytics provider or local logs.
  final EdgixTelemetryCallback? onTelemetryEvent;
}

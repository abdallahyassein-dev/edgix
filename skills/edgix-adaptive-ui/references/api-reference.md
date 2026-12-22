# Edgix API Reference

## Core Classes & Defaults

### `EdgixConfig`

| Parameter | Type | Default | Notes |
|---|---|---|---|
| `mode` | `EdgixMode` | `EdgixMode.adaptive` | `adaptive` or `staticControl` |
| `explorationRate` | `double` | `0.10` | Probability (`0.0..1.0`) of single-item swap |
| `linUcbAlpha` | `double` | `0.5` | UCB exploration bonus weight (`>= 0`) |
| `linUcbLambda` | `double` | `1.0` | Ridge regularization prior (`> 0`) |
| `discountGamma` | `double` | `0.95` | Discounted LinUCB forgetting factor (`0 < gamma <= 1.0`) |
| `minSessionsBeforeReorder` | `int` | `3` | Shadow Warm-Up sessions before reordering |
| `quickBackThresholdMs` | `int` | `3000` | Max dwell time (ms) for `quick_back` penalty |
| `enableAutoTelemetry` | `bool` | `true` | Passive tap, ignore, and `quick_back` tracking in `EdgixSlot` |
| `onTelemetryEvent` | `EdgixTelemetryCallback?` | `null` | Privacy-safe callback (`EdgixTelemetryEvent`) |

### `EdgixSlot`

Key constructor parameters:
- `slotId` (`String`, required): Unique slot identifier.
- `context` (`UserContext`, required): Snapshot from `UserContext.autoDetect(...)`.
- `candidates` (`List<EdgixItem>`, required): Candidate `(id, widget)` pairs.
- `pinnedIds` (`List<String>`, default `const []`): IDs locked at their exact original indices.
- `warmBiasPriors` (`Map<String, double>`, default `const {}`): Optional initial `b[0]` bias priors.
- `engine` (`EdgixEngine?`): Falls back to `EdgixEngine.defaultInstance`, then static order.
- `layoutBuilder` (`EdgixSlotLayoutBuilder?`): Custom layout (`Column`, `Row`, `Wrap`, `GridView`, etc.).
- `enableTransitions` (`bool`, default `true`): Optional `AnimatedSwitcher` (respects OS reduced-motion).
- `onInteraction` (`void Function(String itemId, int timeToTapMs)?`): Optional manual callback.

### Headless / Pure-Dart Usage (`package:edgix/edgix_core.dart`)

```dart
import 'package:edgix/edgix_core.dart';

final engine = EdgixEngine(
  config: const EdgixConfig(minSessionsBeforeReorder: 0),
);
await engine.initialize();

final ctx = UserContext.autoDetect(now: DateTime(2026, 12, 22, 9));
final features = engine.encoder.encode(ctx);

final orderedIds = await engine.rankSlot(
  slotId: 'home_cards',
  candidateIds: const ['wallet', 'expenses', 'coffee'],
  contextVector: features,
  pinnedIds: const ['wallet'],
);

await engine.recordTap(
  slotId: 'home_cards',
  itemId: 'coffee',
  contextVector: features,
  timeToTapMs: 420,
);

await engine.recordQuickBack(
  slotId: 'home_cards',
  itemId: 'expenses',
  contextVector: features,
  dwellTimeMs: 900,
);

await engine.dispose();
```

### Telemetry Payloads (`EdgixTelemetryEvent.toAnalyticsMap()`)

- `card_clicked`: `slot_id`, `card_id`, `position`, `is_top3`, `variant`, `timestamp`
- `quick_back`: `slot_id`, `card_id`, `position`, `dwell_time_ms`, `variant`, `timestamp`
- `ranking_latency_ms`: `slot_id`, `latency_ms`, `candidate_count`, `variant`, `timestamp`

### Built-In Storage Adapters

- `InMemoryStorageAdapter({int maxEventsPerSlot = 500})` — RAM-only, all platforms.
- `LocalFileStorageAdapter({required File file, int maxEventsPerSlot = 500, int maxFileSizeBytes = 5 * 1024 * 1024, bool resetOnCorruption = true, StoragePayloadTransform? encrypt, StoragePayloadTransform? decrypt})` — Native (`dart:io`) only.
- `WebLocalStorageAdapter({String storageKey = 'edgix_state_v1', int maxEventsPerSlot = 500, int maxPayloadChars = 2 * 1024 * 1024, bool resetOnCorruption = true, StoragePayloadTransform? encrypt, StoragePayloadTransform? decrypt})` — Web JS & Wasm (`dart:js_interop`) only.
- Custom persistence: implement `StorageAdapter` (events, arm states, session counters).

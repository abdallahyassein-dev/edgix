---
name: edgix-adaptive-ui
description: >-
  Integrate and configure the edgix on-device adaptive UX engine (Discounted
  LinUCB contextual bandit) in Flutter and pure-Dart apps. Use when adding
  EdgixSlot, EdgixEngine, pinnedIds, Shadow Warm-Up, A/B testing (EdgixMode),
  cross-platform persistence (LocalFileStorageAdapter vs
  WebLocalStorageAdapter), auto-telemetry (EdgixNavigationObserver,
  EdgixScrollTracker), or EdgixDebugOverlay.
---

# Edgix — On-Device Adaptive UX Engine

`edgix` dynamically ranks UI items (quick actions, categories, home cards,
shortcuts) directly on the user's device using **Discounted LinUCB** with zero
external runtime dependencies, zero network calls, and zero PII.

## Imports

- **Flutter UI + Core:** `import 'package:edgix/edgix.dart';`
- **Pure-Dart Core Only (no Flutter imports):** `import 'package:edgix/edgix_core.dart';`

`edgix` UI widgets depend only on `package:flutter/widgets.dart` (no
`material.dart` or `cupertino.dart`), so they work seamlessly with Material,
Cupertino, or custom design systems.

## Quick Integration Workflow

1. **Choose the right `StorageAdapter` for the target platform:**
   - **Android / iOS / macOS / Windows / Linux:** `LocalFileStorageAdapter(file: File('$dir/edgix.json'))`
   - **Web (JS & WebAssembly / Wasm):** `WebLocalStorageAdapter()` (persists across reloads in `window.localStorage`)
   - **Tests / ephemeral sessions:** `InMemoryStorageAdapter()` (default if `storage` is omitted)
   - Never construct `LocalFileStorageAdapter` on Web or `WebLocalStorageAdapter` on native — guard with `kIsWeb` when supporting both.

2. **Initialize `EdgixEngine` once and call `await engine.initialize()`:**

```dart
import 'package:edgix/edgix.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

final StorageAdapter storage = kIsWeb
    ? WebLocalStorageAdapter()
    : InMemoryStorageAdapter(); // Or LocalFileStorageAdapter(file: ...)

final engine = EdgixEngine(
  storage: storage,
  config: EdgixConfig(
    mode: assignEdgixMode(anonymousUserId), // Deterministic 50/50 A/B split
    minSessionsBeforeReorder: 3, // Shadow Warm-Up protects muscle memory
    discountGamma: 0.95, // Adapts to changing habits
    onTelemetryEvent: (event) {
      // Forward PII-free map to analytics: event.name, event.toAnalyticsMap()
    },
  ),
);
await engine.initialize();
```

3. **Wrap adaptive UI items in `EdgixSlot`:**

```dart
EdgixSlot(
  slotId: 'home_quick_actions',
  context: UserContext.autoDetect(tracker: contextTracker),
  engine: engine,
  pinnedIds: const ['wallet'], // Never moves from index 0
  layoutBuilder: (context, children) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: children,
  ),
  candidates: [
    EdgixItem(id: 'wallet', widget: WalletCard()),
    EdgixItem(id: 'coffee', widget: CoffeeCard()),
    EdgixItem(id: 'offers', widget: OffersCard()),
    EdgixItem(id: 'expenses', widget: ExpensesCard()),
  ],
)
```

4. **Wire automatic context & `quick_back` detection (recommended):**
   - Create one `final tracker = EdgixContextTracker();`.
   - Attach `EdgixNavigationObserver(tracker: tracker, onTelemetryEvent: ...)` to `navigatorObservers`. It automatically strips URL `?query` and `#fragment` to prevent PII leakage and detects `quick_back` returns (`<= 3000ms`).
   - Optionally wrap scrollable screens in `EdgixScrollTracker(tracker: tracker, child: ...)` to capture scroll velocity passively.

5. **Clean up on logout or disposal:**
   - Call `await engine.resetAll()` on user logout (or `await engine.resetSlot(slotId)` for one slot).
   - Call `await engine.dispose()` when tearing down an app-owned engine.

## Critical Guardrails & Rules

- **No Mid-Session Layout Shift:** `EdgixSlot` ranks strictly once per mount/session and locks order until the next mount/session. Do **not** force re-ranking while the user is actively interacting.
- **Async Backend Items:** It is safe to mount `EdgixSlot` with `candidates: const []` while loading from an API; `EdgixSlot` automatically waits and ranks once when `candidates.length > 1` arrives.
- **Stable Item IDs:** Every `EdgixItem.id` in a slot must be unique and stable across sessions (never use list indices or random UUIDs).
- **Shadow Warm-Up:** During the first `minSessionsBeforeReorder` sessions (default `3`), `EdgixEngine` keeps the static default order while learning silently in the background. Set `minSessionsBeforeReorder: 0` only in demos or when immediate reordering is desired.
- **A/B Testing (`EdgixMode.staticControl`):** In `staticControl` mode, order stays untouched while the exact same `card_clicked`, `quick_back`, and `ranking_latency_ms` telemetry events still fire for fair Control vs. Treatment comparison.
- **Debug Overlay:** Wrap `EdgixDebugOverlay(engine: engine, slotId: '...', candidateIds: [...], currentContext: ctx)` behind `if (kDebugMode)` so it never ships in release builds.

## Further Reference

For complete configuration parameter tables, default values, headless Pure-Dart
usage (`rankSlot`, `recordTap`, `recordIgnore`, `recordQuickBack`), and custom
`StorageAdapter` implementation details, see [references/api-reference.md](references/api-reference.md).

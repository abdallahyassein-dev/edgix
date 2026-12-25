# edgix

On-device UI personalization and recommendation engine for Flutter — dynamically reorders home cards, quick actions, and categories locally in `0.015 ms` with zero servers, zero external dependencies, and zero PII.

[![pub package](https://img.shields.io/pub/v/edgix.svg)](https://pub.dev/packages/edgix)
[![CI](https://github.com/abdallahyassein-dev/edgix/actions/workflows/ci.yml/badge.svg)](https://github.com/abdallahyassein-dev/edgix/actions/workflows/ci.yml)
[![Live Demo](https://img.shields.io/badge/demo-try%20live%20on%20web-ff5a00.svg)](https://abdallahyassein-dev.github.io/edgix/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://github.com/abdallahyassein-dev/edgix/blob/main/LICENSE)
[![Zero Dependencies](https://img.shields.io/badge/dependencies-zero%20external-brightgreen.svg)](https://pub.dev/packages/edgix)

<p align="center">
  <img src="https://raw.githubusercontent.com/abdallahyassein-dev/edgix/main/doc/assets/edgix_demo.gif" alt="Edgix on-device adaptive UI demo" width="300" />
</p>

<p align="center">
  <a href="https://abdallahyassein-dev.github.io/edgix/"><strong>Try the Live Interactive Web Demo</strong></a>
  &nbsp;•&nbsp;
  <a href="https://youtube.com/shorts/YwZPFOUU11M">Watch 60s Video</a>
</p>

```dart
EdgixSlot(
  slotId: 'home_quick_actions',
  context: UserContext.autoDetect(),
  engine: engine,
  pinnedIds: const ['wallet'], // Never moves from index 0
  candidates: const [
    EdgixItem(id: 'wallet', widget: WalletCard()),
    EdgixItem(id: 'coffee', widget: CoffeeCard()),
    EdgixItem(id: 'offers', widget: OffersCard()),
  ],
)
```

---

## Why On-Device?

| Dimension | Static Layout | Cloud Personalization | **Edgix (On-Device)** |
|---|---|---|---|
| **Ranking Latency** | `0 ms` | `150–600 ms` (network round-trip) | **`0.0153 ms` avg** (`0.0300 ms` P95, Apple Silicon) |
| **Offline / Airplane Mode** | Works | Fails / falls back | **100% offline learning & ranking** |
| **User Privacy (PII)** | No data sent | Behavioral logs sent to server | **Zero PII, zero outbound network calls** |
| **Infrastructure Cost** | `$0` | API servers, DBs, ML pipelines | **`$0` server cost** |
| **Habit Adaptation** | Never adapts | Delayed batch retraining | **Real-time Discounted LinUCB (`gamma = 0.95`)** |
| **Integration Effort** | Baseline | Backend + SDK + data contracts | **Wrap existing widgets in `EdgixSlot`** |

---

## How It Works (in 30 Seconds)

1. **Extract Context:** `UserContext.autoDetect()` captures local temporal & behavioral signals (cyclical hour & day of week, weekend flag, scroll speed, session depth, and hashed previous screen) into a compact 12-element `Float64List`.
2. **Score Locally:** `LinUcbPolicy` computes UCB scores (`θᵀx + α·√max(0, xᵀA⁻¹x)`) using zero-allocation `Float64List` math.
3. **Render Safely:** `EdgixSlot` locks the ranked order once at screen/session open (**No Mid-Session Layout Shift**) while respecting `pinnedIds` and Shadow Warm-Up.
4. **Learn On-Device:** Passive Auto-Telemetry captures `Time-to-Tap`, bypassed ignores, and `quick_back` (`<= 3000ms` return) to apply an `O(d²)` Discounted Sherman-Morrison update locally.
5. **Adapt Next Session:** Updated arm matrices persist locally (`LocalFileStorageAdapter` on native, `WebLocalStorageAdapter` on Web/Wasm) so the next screen open immediately reflects what the user prefers at that time of day.

---

## Key Features

- **Discounted LinUCB (`LinUcbPolicy`):** Learns context-dependent preferences (e.g., morning coffee vs. evening offers) and adapts to shifting user habits via configurable `discountGamma` (default `0.95`) with diagonal capping (`<= 1 / lambda`) to prevent numerical explosion.
- **Zero-Allocation `Float64List` Math (`MatrixOps`):** Flat 1D row-major `Float64List` buffers with pre-allocated scratch vectors (`_scratchV`, `_scratchTheta`), `O(d²)` in-place Sherman-Morrison updates, upper-triangle symmetry preservation, and strict runtime `NaN`/`Infinity`/dimension guards.
- **Pure Dart Core (`package:edgix/edgix_core.dart`):** Zero `package:flutter` imports in `core/`, `math/`, `models/`, and `storage/`, with injectable `clock` and `Random` so 1,000-session offline simulations run in milliseconds.
- **Future-Proof UI (`widgets.dart` only):** `EdgixSlot`, `EdgixDebugOverlay`, `EdgixNavigationObserver`, and `EdgixScrollTracker` import only `package:flutter/widgets.dart`—zero `material.dart` or `cupertino.dart` coupling.
- **Production UX Guardrails:** Strict **No Mid-Session Layout Shift**, `pinnedIds` (for wallet balances or sponsored slots), Shadow Warm-Up (`minSessionsBeforeReorder`), optional Warm Priors (`initialBiasPrior`), and UX-safe single-swap `EpsilonGreedyExplorer` (`10%`).
- **Built-in A/B Evaluation & Telemetry:** `EdgixMode.adaptive` vs. `EdgixMode.staticControl`, deterministic PII-free `assignEdgixMode(userId)`, and privacy-safe `EdgixTelemetryEvent` hooks (`card_clicked` with `isTop3`, `quick_back`, `ranking_latency_ms`).
- **Crash-Safe Local Storage:** Zero-dependency `LocalFileStorageAdapter` (atomic temp-file + rename writes, 5 MiB OOM size guard, corruption recovery, and optional `encrypt`/`decrypt` hooks) plus `InMemoryStorageAdapter` for tests.

---

## Installation

Add `edgix` via Flutter CLI:

```bash
flutter pub add edgix
```

Or add it directly to your `pubspec.yaml`:

```yaml
dependencies:
  edgix: ^0.1.4
```

Import the package:

```dart
import 'package:edgix/edgix.dart';
```

For headless / pure-Dart usage without Flutter widgets:

```dart
import 'package:edgix/edgix_core.dart';
```

### AI Coding Agent Skills

`edgix` ships official [Dart Package Skills](https://dart.dev/ai/package-skills) (`skills/edgix-adaptive-ui/SKILL.md`) so AI coding agents (Antigravity, Cursor, Claude Code, Gemini CLI, GitHub Copilot) automatically integrate `EdgixSlot`, `EdgixEngine`, platform-safe storage, and guardrails accurately:

```bash
dart run skills@ get
```

---

## Usage Guide

### A. Minimal Quick Start (Complete Working Widget)

```dart
import 'dart:io';
import 'package:edgix/edgix.dart';
import 'package:flutter/material.dart';

class HomeQuickActions extends StatefulWidget {
  const HomeQuickActions({super.key, required this.storageFile});

  final File storageFile;

  @override
  State<HomeQuickActions> createState() => _HomeQuickActionsState();
}

class _HomeQuickActionsState extends State<HomeQuickActions> {
  late final EdgixEngine _engine;

  @override
  void initState() {
    super.initState();
    _engine = EdgixEngine(
      storage: LocalFileStorageAdapter(file: widget.storageFile),
      config: const EdgixConfig(
        minSessionsBeforeReorder: 3, // Shadow Warm-Up
        discountGamma: 0.95,
      ),
    );
    _engine.initialize();
  }

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EdgixSlot(
      slotId: 'home_quick_actions',
      context: UserContext.autoDetect(),
      engine: _engine,
      pinnedIds: const ['wallet_balance'], // Guardrail: never moves
      candidates: [
        EdgixItem(
          id: 'wallet_balance',
          widget: ListTile(title: const Text('Wallet Balance'), onTap: () {}),
        ),
        EdgixItem(
          id: 'order_coffee',
          widget: ListTile(title: const Text('Order Coffee'), onTap: () {}),
        ),
        EdgixItem(
          id: 'track_expense',
          widget: ListTile(title: const Text('Track Expense'), onTap: () {}),
        ),
        EdgixItem(
          id: 'daily_offers',
          widget: ListTile(title: const Text('Daily Offers'), onTap: () {}),
        ),
      ],
    );
  }
}
```

### B. Works with Any Flutter Layout

`EdgixSlot` accepts any `layoutBuilder` (defaulting to `Column`), and `EdgixEngine.rankSlotForContext(...)` can also rank raw data lists for `ListView.builder` / `SliverList` or winner-takes-all banners:

```dart
// 1. GridView (e.g., Quick Actions / Categories)
EdgixSlot(
  slotId: 'home_grid',
  context: UserContext.autoDetect(),
  engine: _engine,
  layoutBuilder: (_, children) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: children,
  ),
  candidates: items,
);

// 2. Wrap (e.g., Filter Chips / Shortcuts)
EdgixSlot(
  slotId: 'filter_chips',
  context: UserContext.autoDetect(),
  engine: _engine,
  layoutBuilder: (_, children) => Wrap(spacing: 8, runSpacing: 8, children: children),
  candidates: chipItems,
);

// 3. ListView.builder / Single-Slot Winner-Takes-All Banner (Headless ranking)
final rankedIds = await _engine.rankSlotForContext(
  slotId: 'promo_banner',
  context: UserContext.autoDetect(),
  candidateIds: const ['banner_coffee', 'banner_cashback', 'banner_delivery'],
);
final winningBannerId = rankedIds.first; // Render top-ranked banner
```

### C. Guardrails, A/B Testing & Production Safety

Attach `EdgixNavigationObserver` once in `MaterialApp` to automatically capture `previousScreen`, `sessionDepth`, and `quick_back` events, and configure `EdgixConfig` for deterministic 50/50 A/B experiments:

```dart
final config = EdgixConfig(
  // Deterministic 50/50 split via FNV-1a (userId is never stored or logged)
  mode: assignEdgixMode(currentUserId, treatmentRatio: 0.5),
  minSessionsBeforeReorder: 3, // Shadow Warm-Up: keeps static order for sessions 1..2
  quickBackThresholdMs: 3000,  // Return within <= 3s triggers quick_back (-0.50)
  onTelemetryEvent: (EdgixTelemetryEvent event) {
    // Forward PII-free payloads to Firebase, Amplitude, Mixpanel, or local logs
    analytics.logEvent(name: event.name, parameters: event.toAnalyticsMap());
  },
);

MaterialApp(
  navigatorObservers: [
    EdgixNavigationObserver(
      quickBackThresholdMs: config.quickBackThresholdMs,
      onTelemetryEvent: config.onTelemetryEvent,
    ),
  ],
  home: EdgixScrollTracker(child: const HomeScreen()),
);
```

- In `EdgixMode.staticControl`, candidate order remains untouched while identical telemetry (`card_clicked`, `quick_back`, `ranking_latency_ms` with `variant: 'static'`) is emitted for fair A/B comparison.
- To disable animations completely or supply a custom transition: pass `enableTransitions: false` or `transitionBuilder: ...` to `EdgixSlot` (OS reduced-motion settings are also respected automatically).

### D. Tracking Rewards, Ignores & Quick-Back Signals

`EdgixSlot` records taps (`Time-to-Tap`), bypassed ignores, and `quick_back` penalties automatically when `enableAutoTelemetry: true` (default). For custom flows, call `EdgixEngine` directly:

```dart
final ctxVec = _engine.encoder.encode(UserContext.autoDetect());

// Positive reward (+1.0 for fast tap <= 1000ms, decaying smoothly to +0.25 at >= 10000ms)
await _engine.recordTap(
  slotId: 'home_quick_actions',
  itemId: 'order_coffee',
  contextVector: ctxVec,
  timeToTapMs: 420,
  position: 1,
);

// Mild negative reward (-0.15) when a shown item is ignored
await _engine.recordIgnore(
  slotId: 'home_quick_actions',
  itemId: 'daily_offers',
  contextVector: ctxVec,
);

// Stronger negative reward (-0.50) on quick-back / undo
await _engine.recordQuickBack(
  slotId: 'home_quick_actions',
  itemId: 'daily_offers',
  contextVector: ctxVec,
  dwellTimeMs: 1200,
  position: 0,
);
```

### E. Debug Overlay & Live Inspection

Wrap or display `EdgixDebugOverlay` in debug builds (`kDebugMode`) to inspect session counts, Shadow Warm-Up status, `Avg Latency`, `Top-3 (Static)` vs. `Top-3 (Adaptive)`, `Quick-Backs`, and learned arm bias weights (`θ[0]`):

```dart
EdgixDebugOverlay(
  engine: _engine,
  slotId: 'home_quick_actions',
  candidateIds: const ['wallet_balance', 'order_coffee', 'track_expense', 'daily_offers'],
  telemetryEvents: collectedEvents,
  refreshToken: sessionCounter,
)
```

### F. Headless / Pure-Dart Core Usage (No Flutter UI)

```dart
import 'package:edgix/edgix_core.dart';

Future<void> main() async {
  final engine = EdgixEngine(
    config: const EdgixConfig(minSessionsBeforeReorder: 0, explorationRate: 0.10),
  );
  await engine.initialize();

  final vec = UserContext.autoDetect(now: DateTime(2026, 12, 20, 8, 30)).toFeatureVector();
  final ranked = await engine.rankSlot(
    slotId: 'shortcuts',
    contextVector: vec,
    candidateIds: const ['expenses', 'offers', 'coffee'],
  );

  await engine.recordTap(
    slotId: 'shortcuts',
    itemId: ranked.first,
    contextVector: vec,
    timeToTapMs: 350,
    position: 0,
  );
  await engine.dispose();
}
```

---

## Try the Live Demo (Web & Local)

Try all 3 interactive screens directly in your browser — no install needed:

👉 **Live Interactive Web Demo:** https://abdallahyassein-dev.github.io/edgix/

Or run it locally on mobile/desktop:

```bash
git clone https://github.com/abdallahyassein-dev/edgix.git
cd edgix/example
flutter pub get
flutter run
```

**What to try in the live demo (see `example/README.md` for full walkthrough):**
1. **Delivery App (Default Screen):** Opens directly to two independent `EdgixSlot`s (Categories + Stores with a pinned Sponsored partner). Tap **Coffee** at **8:30 AM**, switch to **9:00 PM** and tap **Sweets**, hit **Re-Open App (Next Visit)** to watch context-aware reordering, trigger `quick_back`, and inspect the live Insights sheet.
2. **Quickstart 2×2 Grid (`⋮` menu → Quickstart 2×2 Grid):** Tap **Coffee**, notice no mid-session shift, then tap **Next Session** to watch **Coffee** promote beside pinned **Wallet**.
3. **Advanced Lab (`⋮` menu → Advanced Lab):** Switch Morning/Midday/Evening personas, tap **Train +5 Sessions**, compare `Adaptive (LinUCB)` vs. `Static Control` in `EdgixDebugOverlay`, and toggle **Airplane Mode** to verify 100% offline learning.

---

## Architecture & Folder Structure

```text
lib/
├── edgix.dart                            # Full Flutter + Core public barrel export
├── edgix_core.dart                       # Pure-Dart core barrel export (zero Flutter imports)
└── src/
    ├── math/
    │   └── matrix_ops.dart               # Float64List dot, matVecMul, O(d^2) Discounted Sherman-Morrison
    ├── core/
    │   ├── bandit_policy.dart            # Abstract policy contract (swappable scoring strategies)
    │   ├── lin_ucb_policy.dart           # Discounted LinUCB with pre-allocated scratch buffers
    │   ├── edgix_engine.dart             # Per-slot orchestrator (Warm-Up, pinnedIds, A/B, Stopwatch)
    │   ├── context_feature_encoder.dart  # 12-dim Float64List encoder (cyclical time + FNV-1a screen hash)
    │   ├── edgix_context_tracker.dart    # In-memory live route, sessionDepth, and EMA scroll velocity
    │   ├── epsilon_greedy_explorer.dart  # UX-safe single-item 10% exploration swap
    │   ├── reward_calculator.dart        # Tap speed, ignore, and quick_back reward shaping
    │   └── quick_back_detector.dart      # Automatic quick-back (<= 3000ms) detector
    ├── models/
    │   ├── edgix_config.dart             # Hyperparameters, guardrails, A/B mode & telemetry callback
    │   ├── edgix_telemetry_event.dart    # EdgixMode, assignEdgixMode, card_clicked, quick_back, ranking_latency_ms
    │   ├── arm_model_state.dart          # Unmodifiable Float64List A_inv, b, pullCount, lambda & Warm Priors
    │   ├── interaction_event.dart        # Serializable local telemetry record
    │   └── user_context.dart             # Immutable on-device context snapshot
    ├── storage/
    │   ├── storage_adapter.dart            # Persistence contract (events, arm states, session counters)
    │   ├── in_memory_storage_adapter.dart  # Fast RAM adapter for tests and offline simulations
    │   ├── local_file_storage_adapter.dart # Native atomic file persistence + OOM & encryption hooks
    │   └── web_local_storage_adapter.dart  # Zero-dependency browser localStorage persistence (JS & Wasm)
    └── ui/                               # widgets.dart ONLY (no material.dart or cupertino.dart)
        ├── edgix_slot.dart               # Session-locked adaptive layout slot + Auto-Telemetry
        ├── edgix_item.dart               # Candidate (id, widget) wrapper
        ├── edgix_navigation_observer.dart# Route sanitizer + sessionDepth + quick_back hook
        ├── edgix_scroll_tracker.dart     # Passive NotificationListener<ScrollNotification> tracker
        └── edgix_debug_overlay.dart      # Material-free live diagnostic overlay
```

---

## Configuration & API Reference

### `EdgixConfig` Parameters

| Parameter | Type | Default | Description |
|---|---|---|---|
| `mode` | `EdgixMode` | `EdgixMode.adaptive` | `adaptive` (reorders) or `staticControl` (untouched order + identical telemetry). |
| `explorationRate` | `double` | `0.10` | Probability (`0.0..1.0`) of a gentle single-card exploration swap. |
| `linUcbAlpha` | `double` | `0.5` | UCB exploration-exploitation trade-off weight (`α >= 0`). |
| `linUcbLambda` | `double` | `1.0` | Ridge regularization prior (`λ > 0`, initializes `A⁻¹ = (1/λ)·I`). |
| `discountGamma` | `double` | `0.95` | Discounted LinUCB forgetting factor (`0.0 < gamma <= 1.0`). Set `1.0` to disable. |
| `minSessionsBeforeReorder` | `int` | `3` | Shadow Warm-Up sessions keeping default order while learning silently. |
| `quickBackThresholdMs` | `int` | `3000` | Max dwell time (ms) after tap for a return pop to count as `quick_back`. |
| `enableAutoTelemetry` | `bool` | `true` | Enables passive tap, `Time-to-Tap`, ignore, and `quick_back` tracking in `EdgixSlot`. |
| `onTelemetryEvent` | `EdgixTelemetryCallback?` | `null` | Privacy-safe callback receiving `EdgixTelemetryEvent` payloads. |

### `RewardCalculator` Defaults

| Signal | Parameter | Default |
|---|---|---|
| Fast tap (`<= fastTapThresholdMs` = `1000ms`) | `maxTapReward` | `+1.0` |
| Slow tap (`>= slowTapThresholdMs` = `10000ms`) | `minTapReward` | `+0.25` |
| Ignored item | `ignorePenalty` | `-0.15` |
| Quick-back / Undo | `undoOrBackPenalty` | `-0.50` |

### `EdgixTelemetryEvent` Payloads (`toAnalyticsMap()`)

| Event Name | Fields Emitted (Zero PII) |
|---|---|
| `card_clicked` | `slot_id`, `card_id`, `position` (0-indexed), `is_top3` (`position <= 2`), `variant`, `timestamp` |
| `quick_back` | `slot_id`, `card_id`, `position`, `dwell_time_ms`, `variant`, `timestamp` |
| `ranking_latency_ms` | `slot_id`, `latency_ms`, `candidate_count`, `variant`, `timestamp` |

---

## Local Storage, Reset & Privacy

- **What is stored locally:** Only per-slot interaction history (capped by `maxEventsPerSlot`, default `500`), session counters, and fixed-size per-arm LinUCB matrices (`A⁻¹` and `b`: ~2 KB per item regardless of app lifetime).
- **Zero PII & zero network calls:** `edgix` makes zero HTTP/socket calls and never stores or logs raw user IDs. `EdgixNavigationObserver` strips URL query parameters (`?...`) and fragments (`#...`) automatically.
- **User Logout / Reset:** Call `await engine.resetAll()` on user logout (or `await engine.resetSlot('home_quick_actions')` for a single slot) to wipe local state cleanly.
- **Web & Wasm Persistence (`WebLocalStorageAdapter`):** On Flutter Web (both JS and WebAssembly), pass `storage: WebLocalStorageAdapter()` to `EdgixEngine` to persist learned state across page reloads in `window.localStorage` with zero external dependencies (falls back gracefully in Private Mode / quota limits).
- **Custom Storage & Encryption-at-Rest:** Implement `StorageAdapter` to back `edgix` with SQLite/ObjectBox/Hive, or pass custom `encrypt` / `decrypt` hooks directly to `LocalFileStorageAdapter` or `WebLocalStorageAdapter`.

---

## Offline Simulation & Measured Benchmarks

Measured locally on **macOS (Apple Silicon `darwin-arm64`), Dart `3.13.7`** using a synchronous `Stopwatch` wrapping `EdgixEngine.rankSlot` (pure in-memory scoring across `d = 12` features and 6 candidates) in [`test/core/convergence_simulation_test.dart`](https://github.com/abdallahyassein-dev/edgix/blob/main/test/core/convergence_simulation_test.dart):

| Benchmark Scenario | Measured Result |
|---|---|
| **1,000-Session Contextual Convergence** (6 cards, 1 pinned, 3 personas, `explorationRate: 0.10`, `gamma: 0.98`) | **Top-3 Hit Rate:** `93.0%` Adaptive vs. `0.0%` Static Control (late Top-1 movable: `87.5%`) |
| **On-Device Ranking Latency** (1,000 sessions, `d = 12`, 6 candidates) | **Avg:** `0.0153 ms` • **P95:** `0.0300 ms` • **Max:** `1.7540 ms` (target `< 10 ms`) |
| **Non-Stationary Habit Shift** (`discountGamma: 0.95`, target flips at session 500) | **Phase 1 (sessions 300–499):** `87.5%` Top-1 • **Phase 2 (sessions 700–999):** `90.0%` Top-1 |
| **Throughput Stress Test** (1,000 full encode + rank + Sherman-Morrison update cycles, 10 arms, `d = 12`) | **`11 ms` total** (`~0.011 ms` per full cycle) |

> **Note on production business metrics:** Offline simulations validate algorithm convergence, habit adaptation, and sub-millisecond latency. Real-world conversion/CTR lift should be measured via the built-in `EdgixMode.staticControl` vs. `EdgixMode.adaptive` A/B split during a production pilot.

---

## Troubleshooting & FAQ

- **Why didn't the order change right after I tapped a card?**
  Two intentional guardrails: (1) **No Mid-Session Layout Shift** locks the order until the screen/session reopens, and (2) **Shadow Warm-Up** (`minSessionsBeforeReorder: 3`) keeps the static order for the first 2 sessions while learning silently.
- **What happens when new items arrive from a backend or items are removed?**
  `EdgixSlot` waits until async candidates arrive (`length > 1`) before running its single session rank. Removed IDs are ignored safely, and brand-new IDs initialize with cold-start uncertainty so LinUCB naturally explores them. Keep `itemId` values stable and unique (use category/service IDs rather than one-off ephemeral IDs).
- **How do I reset learned state during QA?**
  Call `await engine.resetAll()` (or `await engine.resetSlot(slotId)`).
- **Should I ship `EdgixDebugOverlay` in release builds?**
  Wrap it in `if (kDebugMode)` (or a hidden internal QA toggle) so end users never see diagnostic weights.

---

## Roadmap

- Pluggable `BanditPolicy` implementations (e.g., Linear Thompson Sampling) reusing the existing `ArmModelState` and `MatrixOps`.
- Multi-platform core ports (Kotlin / Swift) sharing the same Discounted LinUCB specification.
- Optional cloud observability & A/B reporting adapter after initial pilot validation.

---

## Contributing, License, Author & Contact

Contributions are welcome! See [CONTRIBUTING.md](https://github.com/abdallahyassein-dev/edgix/blob/main/CONTRIBUTING.md) for local setup and PR guidelines.

Released under the [MIT License](https://github.com/abdallahyassein-dev/edgix/blob/main/LICENSE).

### Author & Contact

**Abdallah Yassein**
- GitHub: https://github.com/abdallahyassein-dev
- Email (Yahoo): [abdallahyassein@yahoo.com](mailto:abdallahyassein@yahoo.com)
- Email (Gmail): [abdallahyassein351998@gmail.com](mailto:abdallahyassein351998@gmail.com)
- LinkedIn: https://www.linkedin.com/in/abdallah-yassein/
- Facebook: https://www.facebook.com/abdallahmohamed.yassein/

Interested in feedback, collaboration, or running a **free 30-day A/B pilot** on your production Flutter app? Reach out via email or LinkedIn!

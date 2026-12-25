## 0.1.4

- **Example App & Live Demo:** Set the realistic Delivery App as the default landing screen in `example/` (with AppBar menu access to Quickstart Grid and Advanced Lab) and updated `README.md` with the live interactive Web demo walkthrough.

## 0.1.3

- **Live Web Demo Deployment:** Added GitHub Pages workflow (`.github/workflows/deploy-demo.yml`) to deploy the interactive Flutter Web demo automatically.
- **pub.dev README & Discoverability:** Reorganized `README.md` to open with a one-sentence summary, demo GIF, live web demo link, and 10-line quickstart snippet; removed raw Mermaid/LaTeX syntax that does not render on `pub.dev`; updated `pubspec.yaml` description and search `topics` (`adaptive-ui`, `personalization`, `recommendation`, `on-device`, `machine-learning`).

## 0.1.2

- **Broader SDK Compatibility:** Lowered minimum SDK constraint from `^3.13.7` to `sdk: ^3.5.0` / `flutter: ">=3.24.0"` (and `flutter_lints: ">=5.0.0 <7.0.0"`) so projects on Flutter 3.24+ can install `edgix` cleanly.
- **Dart Package Skills (`skills/edgix-adaptive-ui`):** Bundled official [Agent Skills](https://dart.dev/ai/package-skills) (`SKILL.md` + `references/api-reference.md`) so AI coding agents can discover and integrate `edgix` cleanly via `dart run skills@ get`.
- **Documentation:** Added live demo GIF to `README.md`, unified latency benchmark reporting with device/method details, and documented `dart run skills@ get` integration.

## 0.1.1

- **Full Web & Wasm Support + Persistent Web Storage (`WebLocalStorageAdapter`):**
  - Added zero-dependency `WebLocalStorageAdapter` backed by browser `window.localStorage` via `dart:js_interop` (works on both Flutter Web JS and WebAssembly / Wasm, persisting learned state across page reloads with payload size guards, corruption recovery, and optional `encrypt`/`decrypt` hooks).
  - Added conditional exports (`dart.library.io` / `dart.library.js_interop`) so `edgix` compiles cleanly across all 6 Flutter platforms (**Android, iOS, Linux, macOS, Web, Windows**) including Wasm.
- **Flutter 3.47+ Compatibility:** Removed `package:flutter/material.dart` from SDK tests (100% `widgets.dart` across both `lib/` and `test/`) and cleaned up CI analysis across the root package and `example/`.

## 0.1.0

Initial public release of **Edgix** — an on-device, privacy-first adaptive UX engine for Flutter powered by Discounted LinUCB.

### Highlights
- **Pure-Dart Discounted LinUCB Core (`package:edgix/edgix_core.dart`):**
  - Zero external runtime dependencies and zero Flutter imports in `core/`, `math/`, `models/`, and `storage/`.
  - `MatrixOps`: flat 1D `Float64List` linear algebra with $O(d^2)$ in-place Discounted Sherman-Morrison updates, upper-triangle symmetry preservation, diagonal cap (`<= 1 / lambda`), and runtime `NaN`/`Infinity`/dimension guards.
  - `LinUcbPolicy` (`BanditPolicy`): decoupled UCB scoring with pre-allocated scratch buffers, configurable `alpha`, `lambda`, `gamma` (default `0.95`), Warm Priors (`initialBiasPrior`), and stable cold-start tie-breaking.
  - `EpsilonGreedyExplorer` (UX-safe single-item exploration swap) and `RewardCalculator` (fast-tap positive rewards, mild ignore penalties, and `quick_back` negative rewards).
  - `EdgixEngine`: orchestrates per-slot policies, Shadow Warm-Up (`minSessionsBeforeReorder`), `pinnedIds`, `EdgixMode.staticControl` A/B passthrough, and synchronous `ranking_latency_ms` timing.
- **Automatic On-Device Context & Feature Encoding:**
  - `UserContext`, `TimeOfDayBucket`, `EdgixContextTracker`, `EdgixNavigationObserver` (with automatic URL query/fragment sanitization), `EdgixScrollTracker`, and compact 12-dim `Float64List` `ContextFeatureEncoder` (cyclical hour & day-of-week + deterministic FNV-1a screen hashing).
- **Local Persistence & Security Hardening:**
  - `StorageAdapter` contract, `InMemoryStorageAdapter`, and crash-safe atomic `LocalFileStorageAdapter` with `maxEventsPerSlot`, `maxFileSizeBytes` (5 MiB OOM guard), corruption recovery, and optional `encrypt`/`decrypt` hooks.
- **Flutter UI Widgets (`package:edgix/edgix.dart`, `widgets.dart` only):**
  - `EdgixSlot` & `EdgixItem`: session-locked ordering (no mid-session layout shifts), async backend candidate support, optional `AnimatedSwitcher` transitions (respecting OS reduced-motion), custom `layoutBuilder`, and passive Auto-Telemetry (`Time-to-Tap`, bypassed ignores, `quick_back`).
  - `EdgixDebugOverlay`: Material-free live diagnostic panel for model weights ($\theta$), Top-3 Hit Rate (Static vs. Adaptive), Quick-Backs, and average latency.
- **Privacy-Safe A/B Evaluation Hooks:**
  - `EdgixMode`, deterministic FNV-1a `assignEdgixMode(userId)` (zero PII), `EdgixTelemetryEvent` (`card_clicked`, `quick_back`, `ranking_latency_ms`), and `QuickBackDetector`.
- **Interactive Example App (`example/`):**
  - Progressive 3-level demo: Minimal 2×2 Quickstart Grid, realistic Delivery Super-App (2 independent slots + sponsored pinned partner), and Advanced A/B & Debug Lab.

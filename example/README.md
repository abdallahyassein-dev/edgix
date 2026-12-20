# Edgix Example Demo App

An interactive Flutter demo app showcasing **`edgix`** across 3 progressive levels:

1. **Quickstart Grid (`lib/main.dart`)** — Minimal 2×2 grid showing the 3 core steps to integrate `EdgixEngine` and `EdgixSlot`.
2. **Delivery App (`lib/delivery_demo_screen.dart`)** — Realistic consumer delivery UI with two independent `EdgixSlot`s (Categories 3×2 grid + Featured Stores list), a pinned Sponsored partner, a real menu + cart flow, and a live Insights bottom sheet.
3. **Advanced Lab (`lib/advanced_demo_screen.dart`)** — Full experimentation console with 3 user personas (Morning / Midday / Evening), live A/B switching (`EdgixMode.adaptive` vs. `EdgixMode.staticControl`), `Train +5 Sessions`, `Quick-Back` negative reward testing, and `EdgixDebugOverlay`.

## Run the Demo

```bash
cd example
flutter pub get
flutter run
```

*(Target a specific device with `flutter run -d macos`, `flutter run -d chrome`, or your connected iOS/Android device.)*

## Interactive Walkthrough

### 1. Level 1 — Minimal Quickstart Grid
1. Launch the app. Notice **Wallet** is pinned (`pinnedIds: ['wallet']`) at top-left, while **Coffee** sits at bottom-right.
2. Tap **Coffee** once or twice. Notice the grid does **not** jump mid-session (**No Mid-Session Layout Shift**).
3. Tap **Next Session (Apply Learned Order)**. **Coffee** smoothly moves next to **Wallet**, while **Wallet** stays locked at index `0`.

### 2. Level 2 — Realistic Delivery App
1. Tap **Delivery App** in the top AppBar.
2. Notice two independent adaptive slots: **Categories** (6 tiles) and **Popular Near You** (5 stores, with **QuickMart Express** pinned as `Sponsored • Pinned`).
3. Tap the **Coffee** category tile or open **Roast & Co. Coffee** and tap **Add** on a menu item.
4. Tap **Re-Open App (Next Visit)** (floating button) to see your preferred category and store promote automatically while **QuickMart Express** remains pinned at #1.
5. Tap a store and immediately press **Back within 3 seconds** to trigger a `quick_back` (`-0.50` negative reward).
6. Tap the **Insights** icon (`Icons.insights_rounded`) in the AppBar to inspect live `EdgixDebugOverlay` metrics for both slots.

### 3. Level 3 — Advanced Lab (Personas, A/B Mode & Debug Overlay)
1. Tap **Advanced Lab** in the top AppBar.
2. Keep **Morning** selected (`Order Coffee` is buried at the bottom) and tap **Train +5 Sessions**. Watch **Order Coffee** jump right below pinned **Wallet Balance**, and check the dark **EDGIX • DEBUG OVERLAY** panel for live weights ($\theta[0]$), **Top-3 (Adaptive)** hit rate, and **Avg Latency** (`< 1 ms`).
3. Switch persona to **Evening** and tap **Train +5 Sessions** — **Daily Offers** moves to the top for evenings. Now toggle between **Morning** and **Evening** without training to watch contextual adaptation switch live.
4. Toggle **Static Control** vs. **Adaptive (LinUCB)** to compare A/B behavior side-by-side.

### 4. Verify 100% Offline On-Device Operation
1. Turn on **Airplane Mode** (or disconnect Wi-Fi) on your phone/simulator.
2. Repeat any of the steps above — ranking, Discounted LinUCB updates, and telemetry callbacks continue working at sub-millisecond latency with zero network access.

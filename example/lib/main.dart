import 'package:edgix/edgix.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'advanced_demo_screen.dart';
import 'delivery_demo_screen.dart';

void main() {
  runApp(const EdgixDemoApp());
}

/// Minimal Quickstart Demo App for `edgix`.
///
/// Opens directly to a clean 2x2 Grid showing the 3 core steps to integrate the
/// SDK, with a button in the AppBar to explore [AdvancedDemoScreen] (Personas,
/// A/B Mode, Quick-Back, and Debug Overlay).
class EdgixDemoApp extends StatefulWidget {
  /// Creates an [EdgixDemoApp].
  const EdgixDemoApp({super.key});

  @override
  State<EdgixDemoApp> createState() => _EdgixDemoAppState();
}

class _EdgixDemoAppState extends State<EdgixDemoApp> {
  final List<EdgixTelemetryEvent> _telemetryEvents = <EdgixTelemetryEvent>[];

  // Step 1 (optional): Attach EdgixNavigationObserver once in MaterialApp
  // to automatically track previousScreen, sessionDepth, and quick_back.
  late final EdgixNavigationObserver _navObserver = EdgixNavigationObserver(
    onTelemetryEvent: (event) {
      if (mounted) {
        setState(() => _telemetryEvents.add(event));
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Edgix',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [_navObserver],
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F766E),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      ),
      home: Builder(
        builder: (homeContext) => DeliveryDemoScreen(
          telemetryEvents: _telemetryEvents,
          onTelemetryEvent: (event) {
            if (mounted) {
              setState(() => _telemetryEvents.add(event));
            }
          },
          onOpenQuickstart: () {
            Navigator.of(homeContext).push<void>(
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/quickstart'),
                builder: (_) => BasicGridScreen(
                  telemetryEvents: _telemetryEvents,
                  onTelemetryEvent: (event) {
                    if (mounted) {
                      setState(() => _telemetryEvents.add(event));
                    }
                  },
                ),
              ),
            );
          },
          onOpenAdvancedLab: () {
            Navigator.of(homeContext).push<void>(
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/advanced'),
                builder: (_) => AdvancedDemoScreen(
                  telemetryEvents: _telemetryEvents,
                  onTelemetryEvent: (event) {
                    if (mounted) {
                      setState(() => _telemetryEvents.add(event));
                    }
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Level 1 (Quickstart): A simple 2x2 Grid powered by [EdgixSlot].
///
/// Tap any card you like, then press **Next Session** to watch your favorite
/// card smoothly move to the top — while **Wallet** stays pinned!
class BasicGridScreen extends StatefulWidget {
  /// Creates a [BasicGridScreen].
  const BasicGridScreen({
    super.key,
    required this.telemetryEvents,
    required this.onTelemetryEvent,
  });

  /// Shared telemetry list passed to [AdvancedDemoScreen].
  final List<EdgixTelemetryEvent> telemetryEvents;

  /// Telemetry callback passed to [AdvancedDemoScreen].
  final EdgixTelemetryCallback onTelemetryEvent;

  @override
  State<BasicGridScreen> createState() => _BasicGridScreenState();
}

class _BasicGridScreenState extends State<BasicGridScreen> {
  // Step 2: Create and initialize the on-device EdgixEngine once.
  final EdgixEngine _engine = EdgixEngine(
    config: const EdgixConfig(
      minSessionsBeforeReorder:
          1, // Reorder immediately on next session in demo
      explorationRate: 0.0, // Pure exploitation so behavior is obvious
    ),
  );

  int _sessionNumber = 1;
  String? _lastTapped;

  @override
  void initState() {
    super.initState();
    _engine.initialize();
  }

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }

  void _startNextSession() {
    setState(() => _sessionNumber += 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edgix • Quickstart'),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/delivery_demo'),
                  builder: (_) => DeliveryDemoScreen(
                    telemetryEvents: widget.telemetryEvents,
                    onTelemetryEvent: widget.onTelemetryEvent,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.delivery_dining_rounded, size: 18),
            label: const Text('Delivery App'),
          ),
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/advanced_lab'),
                  builder: (_) => AdvancedDemoScreen(
                    telemetryEvents: widget.telemetryEvents,
                    onTelemetryEvent: widget.onTelemetryEvent,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.science_outlined, size: 18),
            label: const Text('Advanced Lab'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Session #$_sessionNumber • Tap a card, then press "Next Session" '
              'to see it move up (Wallet stays pinned).',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: const Color(0xFF475569)),
            ),
            const SizedBox(height: 16),

            // Step 3: Wrap your items in EdgixSlot.
            // Use layoutBuilder to render as any layout (Grid, Column, Row, Wrap).
            Expanded(
              child: EdgixSlot(
                key: ValueKey<int>(_sessionNumber),
                slotId: 'basic_grid',
                context: UserContext.autoDetect(),
                engine: _engine,
                pinnedIds: const ['wallet'],
                onInteraction: (itemId, _) {
                  setState(() => _lastTapped = itemId);
                },
                layoutBuilder: (_, children) => GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: children,
                ),
                candidates: [
                  EdgixItem(
                    id: 'wallet',
                    widget: _SimpleGridCard(
                      title: 'Wallet',
                      subtitle: 'Pinned 📌',
                      icon: Icons.account_balance_wallet_rounded,
                      color: const Color(0xFF0F766E),
                      onTap: () {},
                    ),
                  ),
                  EdgixItem(
                    id: 'expenses',
                    widget: _SimpleGridCard(
                      title: 'Expenses',
                      subtitle: 'Track bills',
                      icon: Icons.pie_chart_rounded,
                      color: const Color(0xFF2563EB),
                      onTap: () {},
                    ),
                  ),
                  EdgixItem(
                    id: 'offers',
                    widget: _SimpleGridCard(
                      title: 'Offers',
                      subtitle: 'Daily deals',
                      icon: Icons.local_offer_rounded,
                      color: const Color(0xFFDB2777),
                      onTap: () {},
                    ),
                  ),
                  EdgixItem(
                    id: 'coffee',
                    widget: _SimpleGridCard(
                      title: 'Coffee',
                      subtitle: 'Quick order',
                      icon: Icons.coffee_rounded,
                      color: const Color(0xFFB45309),
                      onTap: () {},
                    ),
                  ),
                ],
              ),
            ),

            if (_lastTapped != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Learned tap on "$_lastTapped" — order stays locked until Next Session.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF0F766E),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

            FilledButton.icon(
              onPressed: _startNextSession,
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Next Session (Apply Learned Order)'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SimpleGridCard extends StatelessWidget {
  const _SimpleGridCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

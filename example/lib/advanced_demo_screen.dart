import 'package:edgix/edgix.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Interactive demo personas simulating real-world user routines.
enum DemoPersona {
  morningCommuter(
    label: 'Morning',
    subtitle: '8:30 AM • Coffee & Transit',
    hour: 8,
    favoriteCardId: 'order_coffee',
    icon: Icons.wb_sunny_outlined,
  ),
  middayTracker(
    label: 'Midday',
    subtitle: '1:30 PM • Expenses & Wallet',
    hour: 13,
    favoriteCardId: 'track_expense',
    icon: Icons.work_outline,
  ),
  eveningHunter(
    label: 'Evening',
    subtitle: '8:30 PM • Offers & Delivery',
    hour: 20,
    favoriteCardId: 'daily_offers',
    icon: Icons.nights_stay_outlined,
  );

  const DemoPersona({
    required this.label,
    required this.subtitle,
    required this.hour,
    required this.favoriteCardId,
    required this.icon,
  });

  final String label;
  final String subtitle;
  final int hour;
  final String favoriteCardId;
  final IconData icon;
}

class _CardSpec {
  const _CardSpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    this.isPinned = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final bool isPinned;
}

const List<_CardSpec> _kAdvancedCards = <_CardSpec>[
  _CardSpec(
    id: 'wallet_balance',
    title: 'Wallet Balance',
    subtitle: 'Pinned Guardrail • EGP 4,250.00',
    icon: Icons.account_balance_wallet_rounded,
    accentColor: Color(0xFF0F766E),
    isPinned: true,
  ),
  _CardSpec(
    id: 'transit_pass',
    title: 'Transit Pass',
    subtitle: 'Quick metro & bus QR pass',
    icon: Icons.directions_subway_rounded,
    accentColor: Color(0xFF2563EB),
  ),
  _CardSpec(
    id: 'send_money',
    title: 'Send Money',
    subtitle: 'Instant peer-to-peer transfer',
    icon: Icons.send_rounded,
    accentColor: Color(0xFF7C3AED),
  ),
  _CardSpec(
    id: 'track_expense',
    title: 'Track Expense',
    subtitle: 'Log midday lunch or bills',
    icon: Icons.pie_chart_rounded,
    accentColor: Color(0xFF0284C7),
  ),
  _CardSpec(
    id: 'food_delivery',
    title: 'Food Delivery',
    subtitle: 'Dinner from nearby favorites',
    icon: Icons.delivery_dining_rounded,
    accentColor: Color(0xFFEA580C),
  ),
  _CardSpec(
    id: 'daily_offers',
    title: 'Daily Offers',
    subtitle: 'Evening cashback & flash deals',
    icon: Icons.local_offer_rounded,
    accentColor: Color(0xFFDB2777),
  ),
  _CardSpec(
    id: 'order_coffee',
    title: 'Order Coffee',
    subtitle: '1-tap morning iced latte',
    icon: Icons.coffee_rounded,
    accentColor: Color(0xFFB45309),
  ),
];

/// Full interactive lab demonstrating Personas, A/B mode (`adaptive` vs
/// `staticControl`), Quick-Back penalties, and [EdgixDebugOverlay].
class AdvancedDemoScreen extends StatefulWidget {
  /// Creates an [AdvancedDemoScreen].
  const AdvancedDemoScreen({
    super.key,
    required this.telemetryEvents,
    required this.onTelemetryEvent,
  });

  /// Shared telemetry log for Before vs After comparison.
  final List<EdgixTelemetryEvent> telemetryEvents;

  /// Callback invoked whenever the SDK emits a telemetry event.
  final EdgixTelemetryCallback onTelemetryEvent;

  @override
  State<AdvancedDemoScreen> createState() => _AdvancedDemoScreenState();
}

class _AdvancedDemoScreenState extends State<AdvancedDemoScreen> {
  static const String _slotId = 'advanced_quick_actions';

  late final InMemoryStorageAdapter _sharedStorage;
  late EdgixEngine _engine;

  DemoPersona _persona = DemoPersona.morningCommuter;
  EdgixMode _mode = EdgixMode.adaptive;
  bool _showDebugOverlay = true;
  int _sessionGeneration = 1;
  int _debugRefreshToken = 0;

  @override
  void initState() {
    super.initState();
    _sharedStorage = InMemoryStorageAdapter();
    _engine = _buildEngine(_mode);
    _engine.initialize();
  }

  EdgixEngine _buildEngine(EdgixMode mode) {
    return EdgixEngine(
      storage: _sharedStorage,
      config: EdgixConfig(
        mode: mode,
        explorationRate: 0.10,
        linUcbAlpha: 0.35,
        linUcbLambda: 1.0,
        discountGamma: 0.95,
        minSessionsBeforeReorder: 3,
        quickBackThresholdMs: 3000,
        onTelemetryEvent: widget.onTelemetryEvent,
      ),
    );
  }

  UserContext _currentPersonaContext() {
    final now = DateTime.now();
    return UserContext.autoDetect(
      now: DateTime(now.year, now.month, now.day, _persona.hour, 30),
    );
  }

  void _openNextSession() {
    setState(() {
      _sessionGeneration += 1;
      _debugRefreshToken += 1;
    });
  }

  void _switchMode(EdgixMode nextMode) {
    if (_mode == nextMode) {
      return;
    }
    setState(() {
      _mode = nextMode;
      _engine = _buildEngine(nextMode);
      _sessionGeneration += 1;
      _debugRefreshToken += 1;
    });
  }

  void _switchPersona(DemoPersona nextPersona) {
    setState(() {
      _persona = nextPersona;
      _sessionGeneration += 1;
      _debugRefreshToken += 1;
    });
  }

  Future<void> _simulateFiveSessions() async {
    final ctx = _currentPersonaContext();
    final vec = _engine.encoder.encode(ctx);
    final ids = _kAdvancedCards.map((c) => c.id).toList(growable: false);

    for (var i = 0; i < 5; i++) {
      final order = await _engine.rankSlot(
        slotId: _slotId,
        contextVector: vec,
        candidateIds: ids,
        pinnedIds: const ['wallet_balance'],
      );

      final favId = _persona.favoriteCardId;
      final favPos = order.indexOf(favId);
      await _engine.recordTap(
        slotId: _slotId,
        itemId: favId,
        contextVector: vec,
        timeToTapMs: 380,
        position: favPos,
        emitClickTelemetry: true,
      );

      final topMovable = order[1];
      if (topMovable != favId) {
        await _engine.recordIgnore(
          slotId: _slotId,
          itemId: topMovable,
          contextVector: vec,
        );
      }
    }

    if (!mounted) {
      return;
    }
    _openNextSession();
  }

  Future<void> _resetModel() async {
    await _engine.resetAll();
    widget.telemetryEvents.clear();
    if (!mounted) {
      return;
    }
    setState(() {
      _sessionGeneration += 1;
      _debugRefreshToken += 1;
    });
  }

  void _openCardDetail(_CardSpec card) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/card/${card.id}'),
        builder: (_) => _CardDetailScreen(card: card),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final candidateIds =
        _kAdvancedCards.map((c) => c.id).toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Advanced Lab (A/B & Debug)',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle Debug Overlay',
            onPressed: () {
              setState(() => _showDebugOverlay = !_showDebugOverlay);
            },
            icon: Icon(
              _showDebugOverlay ? Icons.bug_report : Icons.bug_report_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Reset Learned Model',
            onPressed: _resetModel,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: EdgixScrollTracker(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _SectionCard(
              title: '1. Switch User Persona (Context)',
              child: SegmentedButton<DemoPersona>(
                segments: DemoPersona.values
                    .map(
                      (p) => ButtonSegment<DemoPersona>(
                        value: p,
                        label: Text(p.label),
                        icon: Icon(p.icon, size: 16),
                      ),
                    )
                    .toList(growable: false),
                selected: <DemoPersona>{_persona},
                onSelectionChanged: (set) => _switchPersona(set.first),
              ),
            ),
            const SizedBox(height: 10),
            _SectionCard(
              title: '2. A/B Mode & Session Controls',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<EdgixMode>(
                    segments: const [
                      ButtonSegment<EdgixMode>(
                        value: EdgixMode.adaptive,
                        label: Text('Adaptive (LinUCB)'),
                        icon: Icon(Icons.auto_awesome, size: 16),
                      ),
                      ButtonSegment<EdgixMode>(
                        value: EdgixMode.staticControl,
                        label: Text('Static Control'),
                        icon: Icon(Icons.lock_outline, size: 16),
                      ),
                    ],
                    selected: <EdgixMode>{_mode},
                    onSelectionChanged: (set) => _switchMode(set.first),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _openNextSession,
                          icon: const Icon(Icons.replay_rounded, size: 18),
                          label: const Text('Next Session'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _simulateFiveSessions,
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Train +5 Sessions'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Active Persona: ${_persona.subtitle} • '
                    'Tap any card & hit Back within 3s to trigger Quick-Back (-0.50).',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_showDebugOverlay) ...[
              EdgixDebugOverlay(
                engine: _engine,
                slotId: _slotId,
                candidateIds: candidateIds,
                telemetryEvents: widget.telemetryEvents,
                refreshToken: _debugRefreshToken,
              ),
              const SizedBox(height: 14),
            ],
            Text(
              'Quick Actions (Session #$_sessionGeneration)',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            EdgixSlot(
              key: ValueKey<int>(_sessionGeneration),
              slotId: _slotId,
              context: _currentPersonaContext(),
              engine: _engine,
              pinnedIds: const ['wallet_balance'],
              onInteraction: (itemId, timeToTapMs) {
                setState(() => _debugRefreshToken += 1);
              },
              candidates: _kAdvancedCards
                  .map(
                    (card) => EdgixItem(
                      id: card.id,
                      widget: _ActionCardTile(
                        card: card,
                        isPersonaFavorite: card.id == _persona.favoriteCardId,
                        onTap: () => _openCardDetail(card),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _ActionCardTile extends StatelessWidget {
  const _ActionCardTile({
    required this.card,
    required this.isPersonaFavorite,
    required this.onTap,
  });

  final _CardSpec card;
  final bool isPersonaFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: card.isPinned
                    ? card.accentColor.withValues(alpha: 0.45)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: card.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(card.icon, color: card.accentColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            card.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          if (card.isPinned) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.push_pin_rounded,
                              size: 14,
                              color: Color(0xFF0F766E),
                            ),
                          ],
                          if (isPersonaFavorite) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Persona Target',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        card.subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardDetailScreen extends StatelessWidget {
  const _CardDetailScreen({required this.card});

  final _CardSpec card;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(card.title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(card.icon, size: 64, color: card.accentColor),
              const SizedBox(height: 16),
              Text(
                card.title,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Press Back within 3 seconds to trigger a Quick-Back '
                '(-0.50 negative reward), or stay longer to count as a '
                'successful interaction.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Go Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

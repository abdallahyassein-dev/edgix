import 'package:edgix/edgix.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class _CategorySpec {
  const _CategorySpec({
    required this.id,
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.iconColor,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color bgColor;
  final Color iconColor;
}

class _StoreSpec {
  const _StoreSpec({
    required this.id,
    required this.name,
    required this.cuisine,
    required this.rating,
    required this.deliveryMins,
    required this.feeEgp,
    required this.bannerColors,
    required this.icon,
    required this.menuItems,
    this.isSponsored = false,
  });

  final String id;
  final String name;
  final String cuisine;
  final double rating;
  final String deliveryMins;
  final int feeEgp;
  final List<Color> bannerColors;
  final IconData icon;
  final List<(String, int)> menuItems;
  final bool isSponsored;
}

const List<_CategorySpec> _kCategories = <_CategorySpec>[
  _CategorySpec(
    id: 'cat_food',
    label: 'Food',
    icon: Icons.lunch_dining_rounded,
    bgColor: Color(0xFFFFF1E6),
    iconColor: Color(0xFFFF5A00),
  ),
  _CategorySpec(
    id: 'cat_mart',
    label: 'Mart',
    icon: Icons.shopping_basket_rounded,
    bgColor: Color(0xFFECFDF5),
    iconColor: Color(0xFF059669),
  ),
  _CategorySpec(
    id: 'cat_pharmacy',
    label: 'Pharmacy',
    icon: Icons.local_pharmacy_rounded,
    bgColor: Color(0xFFEFF6FF),
    iconColor: Color(0xFF2563EB),
  ),
  _CategorySpec(
    id: 'cat_sweets',
    label: 'Sweets',
    icon: Icons.cake_rounded,
    bgColor: Color(0xFFFDF2F8),
    iconColor: Color(0xFFDB2777),
  ),
  _CategorySpec(
    id: 'cat_flowers',
    label: 'Flowers',
    icon: Icons.local_florist_rounded,
    bgColor: Color(0xFFF5F3FF),
    iconColor: Color(0xFF7C3AED),
  ),
  _CategorySpec(
    id: 'cat_coffee',
    label: 'Coffee',
    icon: Icons.coffee_rounded,
    bgColor: Color(0xFFFEF3C7),
    iconColor: Color(0xFFB45309),
  ),
];

const List<_StoreSpec> _kStores = <_StoreSpec>[
  _StoreSpec(
    id: 'store_quickmart',
    name: 'QuickMart Express',
    cuisine: 'Sponsored • Groceries & Fresh Bakery',
    rating: 4.9,
    deliveryMins: '15–20 min',
    feeEgp: 15,
    bannerColors: [Color(0xFF0F766E), Color(0xFF14B8A6)],
    icon: Icons.storefront_rounded,
    isSponsored: true,
    menuItems: [
      ('Fresh Milk 1L', 45),
      ('Butter Croissant (2 pcs)', 65),
      ('Mineral Water Pack', 55),
    ],
  ),
  _StoreSpec(
    id: 'store_pharmacy',
    name: 'CarePlus Pharmacy',
    cuisine: '24/7 Health, Vitamins & Personal Care',
    rating: 4.9,
    deliveryMins: '20–25 min',
    feeEgp: 20,
    bannerColors: [Color(0xFF1D4ED8), Color(0xFF3B82F6)],
    icon: Icons.medical_services_rounded,
    menuItems: [
      ('Vitamin C Effervescent', 95),
      ('Hand Sanitizer Gel', 50),
      ('Sunscreen SPF 50+', 320),
    ],
  ),
  _StoreSpec(
    id: 'store_burger',
    name: 'Flame House Burgers',
    cuisine: 'Burgers • Loaded Fries • Shakes',
    rating: 4.7,
    deliveryMins: '30–40 min',
    feeEgp: 25,
    bannerColors: [Color(0xFFC2410C), Color(0xFFF97316)],
    icon: Icons.lunch_dining_rounded,
    menuItems: [
      ('Classic Smash Burger', 195),
      ('Truffle Cheese Fries', 85),
      ('Double Mushroom Combo', 265),
    ],
  ),
  _StoreSpec(
    id: 'store_donuts',
    name: 'Glaze & Crumb',
    cuisine: 'Donuts • Brownies • Late-Night Sweets',
    rating: 4.6,
    deliveryMins: '25–30 min',
    feeEgp: 20,
    bannerColors: [Color(0xFFBE185D), Color(0xFFEC4899)],
    icon: Icons.bakery_dining_rounded,
    menuItems: [
      ('Assorted Box of 6 Donuts', 210),
      ('Warm Chocolate Brownie', 90),
      ('Lotus Cheesecake Slice', 115),
    ],
  ),
  _StoreSpec(
    id: 'store_coffee',
    name: 'Roast & Co. Coffee',
    cuisine: 'Specialty Coffee • Iced Latte • Breakfast',
    rating: 4.8,
    deliveryMins: '15–25 min',
    feeEgp: 15,
    bannerColors: [Color(0xFF78350F), Color(0xFFD97706)],
    icon: Icons.coffee_rounded,
    menuItems: [
      ('Iced Spanish Latte', 105),
      ('Flat White', 85),
      ('Turkey & Cheese Bagel', 130),
    ],
  ),
];

/// Realistic Delivery Super-App UI demonstrating how `edgix`
/// integrates seamlessly into a real consumer app with TWO independent
/// [EdgixSlot]s (Categories Grid + Featured Stores List).
class DeliveryDemoScreen extends StatefulWidget {
  /// Creates a [DeliveryDemoScreen].
  const DeliveryDemoScreen({
    super.key,
    required this.telemetryEvents,
    required this.onTelemetryEvent,
    this.onOpenQuickstart,
    this.onOpenAdvancedLab,
  });

  /// Shared telemetry event log.
  final List<EdgixTelemetryEvent> telemetryEvents;

  /// Telemetry callback wired to the SDK.
  final EdgixTelemetryCallback onTelemetryEvent;

  /// Optional callback to open the minimal Quickstart Grid demo.
  final VoidCallback? onOpenQuickstart;

  /// Optional callback to open the Advanced A/B & Debug Lab.
  final VoidCallback? onOpenAdvancedLab;

  @override
  State<DeliveryDemoScreen> createState() => _DeliveryDemoScreenState();
}

class _DeliveryDemoScreenState extends State<DeliveryDemoScreen> {
  static const String _categoriesSlotId = 'delivery_categories';
  static const String _storesSlotId = 'delivery_stores';

  late final EdgixEngine _engine;

  int _selectedHour = 8; // 8 AM (Morning) | 13 (Lunch) | 21 (Dinner)
  int _visitNumber = 1;
  int _cartCount = 0;
  String? _selectedCategoryFilter;

  @override
  void initState() {
    super.initState();
    _engine = EdgixEngine(
      config: EdgixConfig(
        explorationRate: 0.05,
        linUcbAlpha: 0.3,
        discountGamma: 0.95,
        minSessionsBeforeReorder: 1, // Adapt from visit #2 so demo is instant
        quickBackThresholdMs: 3000,
        onTelemetryEvent: widget.onTelemetryEvent,
      ),
    );
    _engine.initialize();
  }

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }

  UserContext _currentContext() {
    final now = DateTime.now();
    return UserContext.autoDetect(
      now: DateTime(now.year, now.month, now.day, _selectedHour, 30),
    );
  }

  void _simulateNextVisit() {
    setState(() {
      _visitNumber += 1;
    });
  }

  void _changeTimeOfDay(int hour) {
    setState(() {
      _selectedHour = hour;
      _visitNumber += 1;
    });
  }

  void _openStore(_StoreSpec store) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/store/${store.id}'),
        builder: (_) => _StoreMenuScreen(
          store: store,
          onAddToCart: (itemName) {
            setState(() => _cartCount += 1);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Added "$itemName" to cart'),
                duration: const Duration(seconds: 1),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
        ),
      ),
    );
  }

  void _openInsightsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (_, controller) {
            return ListView(
              controller: controller,
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF475569),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Live SDK Insights (2 Independent Slots)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                EdgixDebugOverlay(
                  engine: _engine,
                  slotId: _categoriesSlotId,
                  candidateIds:
                      _kCategories.map((c) => c.id).toList(growable: false),
                  telemetryEvents: widget.telemetryEvents,
                  refreshToken: _visitNumber,
                ),
                const SizedBox(height: 12),
                EdgixDebugOverlay(
                  engine: _engine,
                  slotId: _storesSlotId,
                  candidateIds:
                      _kStores.map((s) => s.id).toList(growable: false),
                  telemetryEvents: widget.telemetryEvents,
                  refreshToken: _visitNumber,
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final userContext = _currentContext();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        titleSpacing: Navigator.of(context).canPop() ? 0 : 16,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Delivering to',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Maadi, Cairo',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: Color(0xFFFF5A00),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'SDK Live Insights',
            onPressed: _openInsightsSheet,
            icon: const Icon(Icons.insights_rounded, color: Color(0xFF0F172A)),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Badge(
              isLabelVisible: _cartCount > 0,
              label: Text('$_cartCount'),
              backgroundColor: const Color(0xFFFF5A00),
              child: const Icon(
                Icons.shopping_bag_outlined,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          if (widget.onOpenQuickstart != null ||
              widget.onOpenAdvancedLab != null)
            PopupMenuButton<String>(
              tooltip: 'More Demos',
              icon:
                  const Icon(Icons.more_vert_rounded, color: Color(0xFF0F172A)),
              onSelected: (value) {
                if (value == 'quickstart') {
                  widget.onOpenQuickstart?.call();
                } else if (value == 'advanced') {
                  widget.onOpenAdvancedLab?.call();
                }
              },
              itemBuilder: (_) => [
                if (widget.onOpenQuickstart != null)
                  const PopupMenuItem<String>(
                    value: 'quickstart',
                    child: Text('Quickstart 2×2 Grid'),
                  ),
                if (widget.onOpenAdvancedLab != null)
                  const PopupMenuItem<String>(
                    value: 'advanced',
                    child: Text('Advanced Lab (A/B & Debug)'),
                  ),
              ],
            ),
        ],
      ),
      body: EdgixScrollTracker(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            // Search Bar (realistic consumer header)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.search_rounded, color: Color(0xFF94A3B8)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Search food, groceries, coffee...',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Compact Time-of-Day Demo Bar (so you can test Morning vs Evening live)
            Row(
              children: [
                _TimePill(
                  label: '☀️ 8:30 AM',
                  selected: _selectedHour == 8,
                  onTap: () => _changeTimeOfDay(8),
                ),
                const SizedBox(width: 8),
                _TimePill(
                  label: '🌤️ 1:30 PM',
                  selected: _selectedHour == 13,
                  onTap: () => _changeTimeOfDay(13),
                ),
                const SizedBox(width: 8),
                _TimePill(
                  label: '🌙 9:00 PM',
                  selected: _selectedHour == 21,
                  onTap: () => _changeTimeOfDay(21),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Promo Hero Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF5A00), Color(0xFFFF8A00)],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Free Delivery Today',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Your home screen adapts on-device to what you crave at this hour.',
                          style: TextStyle(
                            color: Color(0xFFFFEDD5),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 12),
                  Icon(
                    Icons.delivery_dining_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // ADAPTIVE SLOT #1: Categories 3x2 Grid
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Categories',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                Text(
                  'Visit #$_visitNumber',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            EdgixSlot(
              key: ValueKey<String>('cats_$_visitNumber'),
              slotId: _categoriesSlotId,
              context: userContext,
              engine: _engine,
              layoutBuilder: (_, children) => GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.05,
                children: children,
              ),
              candidates: _kCategories
                  .map(
                    (cat) => EdgixItem(
                      id: cat.id,
                      widget: _CategoryTile(
                        spec: cat,
                        isSelected: _selectedCategoryFilter == cat.id,
                        onTap: () {
                          setState(() {
                            _selectedCategoryFilter =
                                _selectedCategoryFilter == cat.id
                                    ? null
                                    : cat.id;
                          });
                        },
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 22),

            // ADAPTIVE SLOT #2: Popular Stores Near You (with Sponsored Pinned #1)
            const Text(
              'Popular Near You',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 10),
            EdgixSlot(
              key: ValueKey<String>('stores_$_visitNumber'),
              slotId: _storesSlotId,
              context: userContext,
              engine: _engine,
              // Sponsored partner stays pinned at index 0 (Business Guardrail)
              pinnedIds: const ['store_quickmart'],
              candidates: _kStores
                  .map(
                    (store) => EdgixItem(
                      id: store.id,
                      widget: _StoreCard(
                        store: store,
                        onTap: () => _openStore(store),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        onPressed: _simulateNextVisit,
        icon: const Icon(Icons.replay_rounded),
        label: const Text('Re-Open App (Next Visit)'),
      ),
    );
  }
}

class _TimePill extends StatelessWidget {
  const _TimePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF0F172A) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color:
                  selected ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.spec,
    required this.isSelected,
    required this.onTap,
  });

  final _CategorySpec spec;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFFF5A00)
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: spec.bgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(spec.icon, color: spec.iconColor, size: 24),
              ),
              const SizedBox(height: 6),
              Text(
                spec.label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({required this.store, required this.onTap});

  final _StoreSpec store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Store Hero Banner
                Container(
                  height: 92,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: store.bannerColors),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (store.isSponsored)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.push_pin_rounded,
                                color: Colors.white,
                                size: 12,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Sponsored • Pinned',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                      Icon(
                        store.icon,
                        color: Colors.white.withValues(alpha: 0.9),
                        size: 46,
                      ),
                    ],
                  ),
                ),

                // Store Metadata
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            store.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: Color(0xFFF59E0B),
                                size: 16,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                store.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        store.cuisine,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            store.deliveryMins,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Icon(
                            Icons.delivery_dining_rounded,
                            size: 14,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'EGP ${store.feeEgp}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreMenuScreen extends StatelessWidget {
  const _StoreMenuScreen({required this.store, required this.onAddToCart});

  final _StoreSpec store;
  final void Function(String itemName) onAddToCart;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(store.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: store.bannerColors),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(store.icon, color: Colors.white, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${store.deliveryMins} • EGP ${store.feeEgp} delivery',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Popular Items',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ...store.menuItems.map(
            (item) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(
                  item.$1,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('EGP ${item.$2}'),
                trailing: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5A00),
                  ),
                  onPressed: () => onAddToCart(item.$1),
                  child: const Text('Add'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Tip: Pressing Back within 3s triggers a Quick-Back (-0.50) penalty on this store.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}

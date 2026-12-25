import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shared contract test suite verifying any [StorageAdapter] implementation.
void runStorageAdapterContractTests({
  required String name,
  required Future<StorageAdapter> Function({int maxEventsPerSlot})
      createAdapter,
}) {
  group('$name (StorageAdapter contract)', () {
    late StorageAdapter adapter;

    setUp(() async {
      adapter = await createAdapter(maxEventsPerSlot: 3);
      await adapter.initialize();
    });

    tearDown(() async {
      await adapter.close();
    });

    test(
      'saves and retrieves events newest-first with limit and slot isolation',
      () async {
        final t1 = DateTime(2026, 12, 15, 10, 0);
        final t2 = DateTime(2026, 12, 15, 10, 1);
        final t3 = DateTime(2026, 12, 15, 10, 2);

        final e1 = InteractionEvent(
          slotId: 'slot_a',
          itemId: 'coffee',
          type: InteractionType.impression,
          timestamp: t1,
        );
        final e2 = InteractionEvent(
          slotId: 'slot_a',
          itemId: 'coffee',
          type: InteractionType.tap,
          timestamp: t2,
          timeToTapMs: 450,
          reward: 1.0,
          contextVector: const [1.0, 0.5],
        );
        final eOtherSlot = InteractionEvent(
          slotId: 'slot_b',
          itemId: 'offers',
          type: InteractionType.ignore,
          timestamp: t3,
          reward: -0.2,
        );

        await adapter.saveEvent(e1);
        await adapter.saveEvent(e2);
        await adapter.saveEvent(eOtherSlot);

        final allA = await adapter.getEvents('slot_a');
        expect(allA, equals([e2, e1]));

        final limitedA = await adapter.getEvents('slot_a', limit: 1);
        expect(limitedA, equals([e2]));

        final allB = await adapter.getEvents('slot_b');
        expect(allB, equals([eOtherSlot]));

        expect(await adapter.getEvents('unknown_slot'), isEmpty);
      },
    );

    test('evicts oldest events when maxEventsPerSlot is exceeded', () async {
      for (var i = 1; i <= 5; i++) {
        await adapter.saveEvent(
          InteractionEvent(
            slotId: 'slot_cap',
            itemId: 'item_$i',
            type: InteractionType.tap,
            timestamp: DateTime(2026, 12, 15, 10, i),
          ),
        );
      }

      final stored = await adapter.getEvents('slot_cap');
      expect(stored.length, 3);
      expect(
        stored.map((e) => e.itemId).toList(),
        equals(['item_5', 'item_4', 'item_3']),
      );
    });

    test('saves, upserts, and batch-loads ArmModelState per slot', () async {
      final now = DateTime(2026, 12, 15, 11);
      final coffee = ArmModelState.initial(
        slotId: 'home',
        itemId: 'coffee',
        dimension: 2,
        updatedAt: now,
      );
      final offers = ArmModelState.initial(
        slotId: 'home',
        itemId: 'offers',
        dimension: 2,
        updatedAt: now,
      );

      await adapter.saveArmState(coffee);
      await adapter.saveArmState(offers);

      expect(await adapter.getArmState('home', 'coffee'), equals(coffee));
      expect(await adapter.getArmState('home', 'missing'), isNull);

      final updatedCoffee = coffee.copyWith(
        aInverse: const [0.75, 0.0, 0.0, 1.0],
        bVector: const [1.0, 0.25],
        pullCount: 1,
        updatedAt: now.add(const Duration(minutes: 1)),
      );
      await adapter.saveArmState(updatedCoffee);

      final batch = await adapter.getSlotArmStates('home');
      expect(batch.length, 2);
      expect(batch['coffee'], equals(updatedCoffee));
      expect(batch['offers'], equals(offers));
    });

    test('tracks and increments session counts per slot', () async {
      expect(await adapter.getSessionCount('home'), 0);
      expect(await adapter.incrementSessionCount('home'), 1);
      expect(await adapter.incrementSessionCount('home'), 2);
      expect(await adapter.getSessionCount('home'), 2);
      expect(await adapter.getSessionCount('wallet'), 0);
    });

    test('clearSlot and clearAll remove persisted data cleanly', () async {
      final now = DateTime(2026, 12, 15, 12);
      await adapter.saveEvent(
        InteractionEvent(
          slotId: 'home',
          itemId: 'coffee',
          type: InteractionType.tap,
          timestamp: now,
        ),
      );
      await adapter.saveArmState(
        ArmModelState.initial(
          slotId: 'home',
          itemId: 'coffee',
          dimension: 2,
          updatedAt: now,
        ),
      );
      await adapter.incrementSessionCount('home');
      await adapter.incrementSessionCount('wallet');

      await adapter.clearSlot('home');
      expect(await adapter.getEvents('home'), isEmpty);
      expect(await adapter.getSlotArmStates('home'), isEmpty);
      expect(await adapter.getSessionCount('home'), 0);
      // Other slots remain untouched
      expect(await adapter.getSessionCount('wallet'), 1);

      await adapter.clearAll();
      expect(await adapter.getSessionCount('wallet'), 0);
    });
  });
}

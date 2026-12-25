import 'dart:io';

import 'package:edgix/edgix_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EdgixEngine guardrails & A/B evaluation', () {
    test(
        'Shadow Warm-Up keeps static order for first N-1 sessions while silently learning',
        () async {
      final events = <EdgixTelemetryEvent>[];
      final now = DateTime(2026, 12, 18, 9);
      final engine = EdgixEngine(
        config: EdgixConfig(
          minSessionsBeforeReorder: 3,
          explorationRate: 0.0,
          linUcbAlpha: 0.2,
          onTelemetryEvent: events.add,
        ),
        clock: () => now,
      );
      await engine.initialize();

      final morningVec = UserContext.autoDetect(now: now).toFeatureVector();
      const candidates = ['expenses', 'offers', 'coffee'];

      // Session 1: stays static while learning strong reward for 'coffee'
      final order1 = await engine.rankSlot(
        slotId: 'home',
        contextVector: morningVec,
        candidateIds: candidates,
      );
      expect(order1, equals(candidates));
      await engine.recordFeedback(
        slotId: 'home',
        itemId: 'coffee',
        contextVector: morningVec,
        reward: 1.0,
        position: 2,
        emitClickTelemetry: true,
      );

      // Session 2: still in Shadow Warm-Up (sessionCount == 2 < 3)
      final order2 = await engine.rankSlot(
        slotId: 'home',
        contextVector: morningVec,
        candidateIds: candidates,
      );
      expect(order2, equals(candidates));
      await engine.recordFeedback(
        slotId: 'home',
        itemId: 'coffee',
        contextVector: morningVec,
        reward: 1.0,
      );

      // Session 3: Shadow Warm-Up complete -> 'coffee' moves to top!
      final order3 = await engine.rankSlot(
        slotId: 'home',
        contextVector: morningVec,
        candidateIds: candidates,
      );
      expect(order3.first, 'coffee');

      // Verify ranking_latency_ms and card_clicked telemetry were emitted
      final latencyEvents =
          events.where((e) => e.name == 'ranking_latency_ms').toList();
      final clickEvents =
          events.where((e) => e.name == 'card_clicked').toList();
      expect(latencyEvents.length, 3);
      expect(latencyEvents.every((e) => e.latencyMs! < 10.0), isTrue);
      expect(clickEvents.length, 1);
      expect(clickEvents.first.isTop3, isTrue);

      await engine.dispose();
    });

    test(
      'staticControl mode never reorders while emitting identical telemetry',
      () async {
        final events = <EdgixTelemetryEvent>[];
        final now = DateTime(2026, 12, 18, 9);
        final engine = EdgixEngine(
          config: EdgixConfig(
            mode: EdgixMode.staticControl,
            minSessionsBeforeReorder: 0,
            onTelemetryEvent: events.add,
          ),
          clock: () => now,
        );
        await engine.initialize();

        final vec = UserContext.autoDetect(now: now).toFeatureVector();
        const candidates = ['wallet', 'expenses', 'coffee'];

        for (var i = 0; i < 10; i++) {
          await engine.recordFeedback(
            slotId: 'home',
            itemId: 'coffee',
            contextVector: vec,
            reward: 1.0,
            position: 2,
            emitClickTelemetry: true,
          );
        }

        final order = await engine.rankSlot(
          slotId: 'home',
          contextVector: vec,
          candidateIds: candidates,
        );
        // Must remain completely untouched in staticControl
        expect(order, equals(candidates));
        expect(events.every((e) => e.variant == 'static'), isTrue);

        await engine.dispose();
      },
    );

    test('pinnedIds stay locked at their exact original indices', () async {
      final now = DateTime(2026, 12, 18, 9);
      final engine = EdgixEngine(
        config: const EdgixConfig(
          minSessionsBeforeReorder: 0,
          explorationRate: 0.0,
          linUcbAlpha: 0.2,
        ),
        clock: () => now,
      );
      await engine.initialize();

      final vec = UserContext.autoDetect(now: now).toFeatureVector();
      // 'wallet' is pinned at index 0, 'help' is pinned at index 3
      const candidates = ['wallet', 'expenses', 'coffee', 'help', 'offers'];
      const pinned = ['wallet', 'help'];

      for (var i = 0; i < 10; i++) {
        await engine.recordFeedback(
          slotId: 'home',
          itemId: 'offers',
          contextVector: vec,
          reward: 1.0,
        );
        await engine.recordFeedback(
          slotId: 'home',
          itemId: 'coffee',
          contextVector: vec,
          reward: 0.5,
        );
      }

      final ranked = await engine.rankSlot(
        slotId: 'home',
        contextVector: vec,
        candidateIds: candidates,
        pinnedIds: pinned,
      );

      expect(ranked[0], 'wallet'); // pinned at index 0
      expect(ranked[3], 'help'); // pinned at index 3
      expect(
        ranked[1],
        'offers',
      ); // highest non-pinned reward -> first free slot
      expect(
        ranked[2],
        'coffee',
      ); // second highest non-pinned -> next free slot
      expect(ranked[4], 'expenses');

      await engine.dispose();
    });

    test(
        'retains learned ranking across simulated app restart via LocalFileStorageAdapter',
        () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'adaptive_engine_restart_',
      );
      try {
        final storeFile = File('${tempDir.path}/engine_state.json');
        final now = DateTime(2026, 12, 18, 20);
        final eveningVec = UserContext.autoDetect(now: now).toFeatureVector();
        const candidates = ['expenses', 'coffee', 'offers'];

        // App Run 1: train 'offers' in evening and close
        final engine1 = EdgixEngine(
          config: const EdgixConfig(
            minSessionsBeforeReorder: 1,
            explorationRate: 0.0,
            linUcbAlpha: 0.2,
          ),
          storage: LocalFileStorageAdapter(file: storeFile),
          clock: () => now,
        );
        await engine1.initialize();
        for (var i = 0; i < 8; i++) {
          await engine1.recordFeedback(
            slotId: 'home',
            itemId: 'offers',
            contextVector: eveningVec,
            reward: 1.0,
          );
        }
        await engine1.dispose();

        // App Run 2 (cold restart): new EdgixEngine hydrates from disk
        final engine2 = EdgixEngine(
          config: const EdgixConfig(
            minSessionsBeforeReorder: 1,
            explorationRate: 0.0,
            linUcbAlpha: 0.2,
          ),
          storage: LocalFileStorageAdapter(file: storeFile),
          clock: () => now,
        );
        await engine2.initialize();

        final ranked = await engine2.rankSlot(
          slotId: 'home',
          contextVector: eveningVec,
          candidateIds: candidates,
        );
        expect(ranked.first, 'offers');

        final weights = await engine2.getArmWeights('home', 'offers');
        expect(weights, isNotNull);
        expect(weights!.length, 12);

        await engine2.dispose();
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('safely ignores late recordFeedback calls after dispose()', () async {
      final now = DateTime(2026, 12, 19, 9);
      final engine = EdgixEngine(clock: () => now);
      await engine.initialize();
      await engine.dispose();

      expect(engine.isDisposed, isTrue);

      // Should not throw StateError when a child widget disposes after parent
      await engine.recordIgnore(
        slotId: 'home',
        itemId: 'coffee',
        contextVector: UserContext.autoDetect(now: now).toFeatureVector(),
      );
    });
  });
}

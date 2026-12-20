import 'package:edgix/edgix.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EdgixSlot (T-09, T-10, T-11)', () {
    testWidgets(
      'orders candidates dynamically while locking pinnedIds in place',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 19, 9);
        final engine = EdgixEngine(
          config: const EdgixConfig(
            explorationRate: 0.0,
            minSessionsBeforeReorder: 0,
            linUcbAlpha: 0.1,
          ),
          clock: () => now,
        );
        await engine.initialize();

        final ctx = UserContext.autoDetect(now: now);
        final vec = engine.encoder.encode(ctx);
        for (var i = 0; i < 6; i++) {
          await engine.recordTap(
            slotId: 'home_quick_actions',
            itemId: 'coffee',
            contextVector: vec,
            timeToTapMs: 300,
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EdgixSlot(
                slotId: 'home_quick_actions',
                context: ctx,
                engine: engine,
                pinnedIds: const ['wallet'],
                candidates: const [
                  EdgixItem(id: 'wallet', widget: Text('Wallet')),
                  EdgixItem(id: 'expenses', widget: Text('Expenses')),
                  EdgixItem(id: 'offers', widget: Text('Offers')),
                  EdgixItem(id: 'coffee', widget: Text('Order Coffee')),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final walletY = tester.getTopLeft(find.text('Wallet')).dy;
        final coffeeY = tester.getTopLeft(find.text('Order Coffee')).dy;
        final expensesY = tester.getTopLeft(find.text('Expenses')).dy;
        final offersY = tester.getTopLeft(find.text('Offers')).dy;

        // Wallet stays pinned at top; coffee moves directly below wallet
        expect(walletY, lessThan(coffeeY));
        expect(coffeeY, lessThan(expensesY));
        expect(coffeeY, lessThan(offersY));

        await engine.dispose();
      },
    );

    testWidgets(
      'enforces No Mid-Session Layout Shift and reorders only on next session',
      (WidgetTester tester) async {
        var fakeNow = DateTime(2026, 12, 19, 9, 0, 0);
        final engine = EdgixEngine(
          config: const EdgixConfig(
            explorationRate: 0.0,
            minSessionsBeforeReorder: 1,
            linUcbAlpha: 0.1,
          ),
          clock: () => fakeNow,
        );
        await engine.initialize();

        Widget buildSlot(Key slotKey, UserContext ctx) {
          return MaterialApp(
            home: Scaffold(
              body: EdgixSlot(
                key: slotKey,
                slotId: 'home_slot',
                context: ctx,
                engine: engine,
                nowProvider: () => fakeNow,
                candidates: const [
                  EdgixItem(
                    id: 'expenses',
                    widget: SizedBox(height: 48, child: Text('Expenses')),
                  ),
                  EdgixItem(
                    id: 'offers',
                    widget: SizedBox(height: 48, child: Text('Offers')),
                  ),
                  EdgixItem(
                    id: 'coffee',
                    widget: SizedBox(height: 48, child: Text('Order Coffee')),
                  ),
                ],
              ),
            ),
          );
        }

        // Session 1: cold start -> static order (Expenses above Order Coffee)
        await tester.pumpWidget(
          buildSlot(const ValueKey('s1'), UserContext.autoDetect(now: fakeNow)),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.text('Expenses')).dy,
          lessThan(tester.getTopLeft(find.text('Order Coffee')).dy),
        );

        // User taps 'Order Coffee' multiple times AND parent rebuilds mid-session
        for (var i = 0; i < 5; i++) {
          fakeNow = fakeNow.add(const Duration(milliseconds: 300));
          await tester.tap(find.text('Order Coffee'));
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(
          buildSlot(const ValueKey('s1'), UserContext.autoDetect(now: fakeNow)),
        );
        await tester.pumpAndSettle();

        // STILL static order mid-session (No Mid-Session Layout Shift!)
        expect(
          tester.getTopLeft(find.text('Expenses')).dy,
          lessThan(tester.getTopLeft(find.text('Order Coffee')).dy),
        );

        // Session 2 (new mount / screen re-open): 'Order Coffee' now moves to top!
        await tester.pumpWidget(
          buildSlot(const ValueKey('s2'), UserContext.autoDetect(now: fakeNow)),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.text('Order Coffee')).dy,
          lessThan(tester.getTopLeft(find.text('Expenses')).dy),
        );

        await engine.dispose();
      },
    );

    testWidgets(
      'Auto-Telemetry tracks Time-to-Tap, child onPressed, card_clicked, and bypassed ignores',
      (WidgetTester tester) async {
        var fakeNow = DateTime(2026, 12, 19, 10, 0, 0);
        final telemetry = <EdgixTelemetryEvent>[];
        final manualCallbacks = <(String, int)>[];
        var childButtonPressed = false;

        final engine = EdgixEngine(
          config: EdgixConfig(
            explorationRate: 0.0,
            minSessionsBeforeReorder: 0,
            onTelemetryEvent: telemetry.add,
          ),
          clock: () => fakeNow,
        );
        await engine.initialize();

        final detector = QuickBackDetector();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EdgixSlot(
                slotId: 'auto_slot',
                context: UserContext.autoDetect(now: fakeNow),
                engine: engine,
                quickBackDetector: detector,
                pinnedIds: const ['wallet'],
                nowProvider: () => fakeNow,
                onInteraction: (id, ms) => manualCallbacks.add((id, ms)),
                candidates: [
                  const EdgixItem(
                    id: 'wallet',
                    widget: SizedBox(height: 48, child: Text('Wallet')),
                  ),
                  const EdgixItem(
                    id: 'expenses',
                    widget: SizedBox(height: 48, child: Text('Expenses')),
                  ),
                  EdgixItem(
                    id: 'coffee',
                    widget: ElevatedButton(
                      onPressed: () => childButtonPressed = true,
                      child: const Text('Order Coffee'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Advance clock 650ms and tap the ElevatedButton at index 2
        fakeNow = fakeNow.add(const Duration(milliseconds: 650));
        await tester.tap(find.text('Order Coffee'));
        await tester.pumpAndSettle();

        // Child button's own onPressed must work unobstructed
        expect(childButtonPressed, isTrue);
        // Manual callback receives exact Time-to-Tap
        expect(manualCallbacks, equals([('coffee', 650)]));
        // card_clicked telemetry emitted with position=2, isTop3=true
        final clickEvent = telemetry.firstWhere(
          (e) => e.name == 'card_clicked',
        );
        expect(clickEvent.cardId, 'coffee');
        expect(clickEvent.position, 2);
        expect(clickEvent.isTop3, isTrue);
        // QuickBackDetector armed automatically
        expect(detector.hasPendingTap, isTrue);

        // Unmount slot (user leaves screen) -> bypassed non-pinned item 'expenses'
        // gets an automatic ignore event, while pinned 'wallet' does NOT!
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pumpAndSettle();

        final storedEvents = await engine.storage.getEvents('auto_slot');
        final ignores = storedEvents
            .where((e) => e.type == InteractionType.ignore)
            .map((e) => e.itemId)
            .toList();
        expect(ignores, equals(['expenses']));

        await engine.dispose();
      },
    );

    testWidgets('supports custom layoutBuilder (horizontal Row)', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EdgixSlot(
              slotId: 'row_slot',
              context: UserContext.autoDetect(),
              layoutBuilder: (_, children) => Row(children: children),
              candidates: const [
                EdgixItem(id: 'a', widget: Text('Card A')),
                EdgixItem(id: 'b', widget: Text('Card B')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final aPos = tester.getTopLeft(find.text('Card A'));
      final bPos = tester.getTopLeft(find.text('Card B'));
      expect(aPos.dy, equals(bPos.dy));
      expect(aPos.dx, lessThan(bPos.dx));
    });

    testWidgets('omits AnimatedSwitcher when enableTransitions is false', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EdgixSlot(
              slotId: 'no_anim_slot',
              context: UserContext.autoDetect(),
              enableTransitions: false,
              candidates: const [
                EdgixItem(id: 'a', widget: Text('Card A')),
                EdgixItem(id: 'b', widget: Text('Card B')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AnimatedSwitcher), findsNothing);
      expect(find.text('Card A'), findsOneWidget);
      expect(find.text('Card B'), findsOneWidget);
    });

    testWidgets(
      'ranks once when async backend candidates arrive after empty mount',
      (WidgetTester tester) async {
        final now = DateTime(2026, 12, 19, 9);
        final engine = EdgixEngine(
          config: const EdgixConfig(
            explorationRate: 0.0,
            minSessionsBeforeReorder: 0,
            linUcbAlpha: 0.1,
          ),
          clock: () => now,
        );
        await engine.initialize();

        final ctx = UserContext.autoDetect(now: now);
        final vec = engine.encoder.encode(ctx);
        for (var i = 0; i < 6; i++) {
          await engine.recordTap(
            slotId: 'async_slot',
            itemId: 'coffee',
            contextVector: vec,
            timeToTapMs: 300,
          );
        }

        // Frame 1: backend still loading -> candidates is empty
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EdgixSlot(
                key: const ValueKey('async'),
                slotId: 'async_slot',
                context: ctx,
                engine: engine,
                candidates: const [],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Frame 2: backend responds with items -> ranks once and promotes 'coffee'
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EdgixSlot(
                key: const ValueKey('async'),
                slotId: 'async_slot',
                context: ctx,
                engine: engine,
                candidates: const [
                  EdgixItem(id: 'expenses', widget: Text('Expenses')),
                  EdgixItem(id: 'offers', widget: Text('Offers')),
                  EdgixItem(id: 'coffee', widget: Text('Order Coffee')),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.text('Order Coffee')).dy,
          lessThan(tester.getTopLeft(find.text('Expenses')).dy),
        );

        await engine.dispose();
      },
    );
  });
}

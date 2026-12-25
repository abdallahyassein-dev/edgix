import 'package:edgix/edgix.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EdgixMode & assignEdgixMode', () {
    test('assignEdgixMode is deterministic and balanced (~50/50)', () {
      var adaptiveCount = 0;
      const totalUsers = 1000;

      for (var i = 0; i < totalUsers; i++) {
        final userId = 'user_$i';
        final mode1 = assignEdgixMode(userId);
        final mode2 = assignEdgixMode(userId);
        expect(mode1, equals(mode2));
        if (mode1 == EdgixMode.adaptive) {
          adaptiveCount += 1;
        }
      }

      // Expect roughly 50/50 within a generous statistical band (45% - 55%)
      expect(adaptiveCount, inInclusiveRange(450, 550));
    });

    test('supports boundary ratios 0.0 and 1.0 and rejects invalid ratios', () {
      expect(
        assignEdgixMode('any_user', treatmentRatio: 0.0),
        EdgixMode.staticControl,
      );
      expect(
        assignEdgixMode('any_user', treatmentRatio: 1.0),
        EdgixMode.adaptive,
      );
      expect(
        () => assignEdgixMode('any_user', treatmentRatio: -0.1),
        throwsArgumentError,
      );
      expect(
        () => assignEdgixMode('any_user', treatmentRatio: 1.1),
        throwsArgumentError,
      );
      expect(
        () => assignEdgixMode('any_user', treatmentRatio: double.nan),
        throwsArgumentError,
      );
    });
  });

  group('EdgixTelemetryEvent', () {
    test('cardClicked computes isTop3 accurately and emits PII-free map', () {
      final now = DateTime(2026, 12, 17, 15);
      final topCard = EdgixTelemetryEvent.cardClicked(
        slotId: 'home_quick_actions',
        cardId: 'order_coffee',
        position: 2,
        mode: EdgixMode.adaptive,
        timestamp: now,
      );
      final lowerCard = EdgixTelemetryEvent.cardClicked(
        slotId: 'home_quick_actions',
        cardId: 'offers',
        position: 3,
        mode: EdgixMode.staticControl,
        timestamp: now,
      );

      expect(topCard.name, 'card_clicked');
      expect(topCard.isTop3, isTrue);
      expect(topCard.variant, 'adaptive');
      expect(
        topCard.toAnalyticsMap(),
        equals(<String, Object?>{
          'slot_id': 'home_quick_actions',
          'variant': 'adaptive',
          'timestamp': now.toIso8601String(),
          'card_id': 'order_coffee',
          'position': 2,
          'is_top3': true,
        }),
      );

      expect(lowerCard.isTop3, isFalse);
      expect(lowerCard.variant, 'static');
      expect(lowerCard.toAnalyticsMap().containsKey('user_id'), isFalse);
    });

    test('rankingLatency emits latency_ms and candidate_count cleanly', () {
      final now = DateTime(2026, 12, 17, 15, 5);
      final event = EdgixTelemetryEvent.rankingLatency(
        slotId: 'home_quick_actions',
        latencyMs: 0.42,
        candidateCount: 6,
        mode: EdgixMode.adaptive,
        timestamp: now,
      );

      expect(event.name, 'ranking_latency_ms');
      expect(
        event.toAnalyticsMap(),
        equals(<String, Object?>{
          'slot_id': 'home_quick_actions',
          'variant': 'adaptive',
          'timestamp': now.toIso8601String(),
          'latency_ms': 0.42,
          'candidate_count': 6,
        }),
      );
    });
  });

  group('QuickBackDetector & EdgixNavigationObserver', () {
    test(
      'emits quick_back when return occurs within threshold (<= 3000ms)',
      () {
        final telemetryLog = <EdgixTelemetryEvent>[];
        final rewardSignals = <EdgixTelemetryEvent>[];
        final detector = QuickBackDetector(onQuickBack: rewardSignals.add);

        final tapTime = DateTime(2026, 12, 17, 15, 0, 0);
        detector.recordCardTap(
          slotId: 'home_quick_actions',
          cardId: 'offers',
          position: 0,
          mode: EdgixMode.adaptive,
          timestamp: tapTime,
        );
        expect(detector.hasPendingTap, isTrue);

        final emitted = detector.handleReturn(
          thresholdMs: 3000,
          timestamp: tapTime.add(const Duration(milliseconds: 1800)),
          onTelemetryEvent: telemetryLog.add,
        );

        expect(emitted, isNotNull);
        expect(emitted!.name, 'quick_back');
        expect(emitted.cardId, 'offers');
        expect(emitted.position, 0);
        expect(emitted.dwellTimeMs, 1800);
        expect(emitted.variant, 'adaptive');
        expect(telemetryLog, equals([emitted]));
        expect(rewardSignals, equals([emitted]));
        expect(detector.hasPendingTap, isFalse);
      },
    );

    test(
      'ignores return after threshold (> 3000ms) and clears pending tap',
      () {
        final telemetryLog = <EdgixTelemetryEvent>[];
        final detector = QuickBackDetector();

        final tapTime = DateTime(2026, 12, 17, 15, 0, 0);
        detector.recordCardTap(
          slotId: 'home_quick_actions',
          cardId: 'order_coffee',
          position: 1,
          mode: EdgixMode.staticControl,
          timestamp: tapTime,
        );

        final emitted = detector.handleReturn(
          thresholdMs: 3000,
          timestamp: tapTime.add(const Duration(milliseconds: 4500)),
          onTelemetryEvent: telemetryLog.add,
        );

        expect(emitted, isNull);
        expect(telemetryLog, isEmpty);
        expect(detector.hasPendingTap, isFalse);
      },
    );

    testWidgets(
      'EdgixNavigationObserver automatically triggers quick_back on pop',
      (WidgetTester tester) async {
        final tracker = EdgixContextTracker();
        final detector = QuickBackDetector();
        final events = <EdgixTelemetryEvent>[];
        var fakeNow = DateTime(2026, 12, 17, 15, 10, 0);

        final observer = EdgixNavigationObserver(
          tracker: tracker,
          quickBackDetector: detector,
          quickBackThresholdMs: 3000,
          onTelemetryEvent: events.add,
          nowProvider: () => fakeNow,
        );

        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFFFFFFFF),
            navigatorObservers: [observer],
            initialRoute: '/home',
            pageRouteBuilder:
                <T>(RouteSettings settings, WidgetBuilder builder) {
              return PageRouteBuilder<T>(
                settings: settings,
                pageBuilder: (context, animation, secondaryAnimation) =>
                    builder(context),
              );
            },
            routes: {
              '/': (_) => const Text('Root'),
              '/home': (_) => const Text('Home'),
              '/offers': (_) => const Text('Offers'),
            },
          ),
        );

        // Simulate user tapping a card and pushing /offers
        detector.recordCardTap(
          slotId: 'home_quick_actions',
          cardId: 'offers',
          position: 0,
          mode: EdgixMode.adaptive,
          timestamp: fakeNow,
        );
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.pushNamed('/offers');
        await tester.pumpAndSettle();

        // User immediately pops back after 1.2s
        fakeNow = fakeNow.add(const Duration(milliseconds: 1200));
        navigator.pop();
        await tester.pumpAndSettle();

        expect(events.length, 1);
        expect(events.first.name, 'quick_back');
        expect(events.first.cardId, 'offers');
        expect(events.first.dwellTimeMs, 1200);
      },
    );
  });
}

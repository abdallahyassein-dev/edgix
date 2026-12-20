import 'package:edgix/edgix.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'EdgixDebugOverlay renders live metrics and arm weights without Material',
    (WidgetTester tester) async {
      final now = DateTime(2026, 12, 19, 9);
      final events = <EdgixTelemetryEvent>[];
      final engine = EdgixEngine(
        config: EdgixConfig(
          minSessionsBeforeReorder: 1,
          onTelemetryEvent: events.add,
        ),
        clock: () => now,
      );
      await engine.initialize();

      final vec = UserContext.autoDetect(now: now).toFeatureVector();
      await engine.rankSlot(
        slotId: 'home',
        contextVector: vec,
        candidateIds: const ['coffee', 'offers'],
      );
      await engine.recordTap(
        slotId: 'home',
        itemId: 'coffee',
        contextVector: vec,
        timeToTapMs: 350,
        position: 0,
        emitClickTelemetry: true,
      );

      // Notice: renders with pure Directionality — zero MaterialApp required!
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: EdgixDebugOverlay(
            engine: engine,
            slotId: 'home',
            candidateIds: const ['coffee', 'offers'],
            telemetryEvents: events,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('EDGIX • DEBUG OVERLAY'), findsOneWidget);
      expect(find.text('ADAPTIVE'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget); // Top-3 (Adaptive)
      expect(find.text('coffee'), findsOneWidget);
      expect(find.text('offers'), findsOneWidget);

      await engine.dispose();
    },
  );
}

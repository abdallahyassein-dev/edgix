import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EdgixConfig', () {
    test('uses expected MVP guardrail and exploration defaults', () {
      const config = EdgixConfig();

      expect(config.explorationRate, 0.10);
      expect(config.linUcbAlpha, 0.5);
      expect(config.linUcbLambda, 1.0);
      expect(config.discountGamma, 0.95);
      expect(config.minSessionsBeforeReorder, 3);
      expect(config.quickBackThresholdMs, 3000);
      expect(config.enableAutoTelemetry, isTrue);
    });

    test('validates bounds via assertions', () {
      expect(() => EdgixConfig(explorationRate: 1.5), throwsAssertionError);
      expect(() => EdgixConfig(linUcbAlpha: -0.1), throwsAssertionError);
      expect(() => EdgixConfig(linUcbLambda: 0.0), throwsAssertionError);
      expect(() => EdgixConfig(linUcbLambda: -1.0), throwsAssertionError);
      expect(() => EdgixConfig(discountGamma: 0.0), throwsAssertionError);
      expect(() => EdgixConfig(discountGamma: 1.01), throwsAssertionError);
      expect(
        () => EdgixConfig(minSessionsBeforeReorder: -1),
        throwsAssertionError,
      );
    });
  });

  group('InteractionEvent', () {
    test('stores telemetry payload immutably', () {
      final now = DateTime(2026, 12, 13, 19);
      final event = InteractionEvent(
        slotId: 'home_quick_actions',
        itemId: 'order_coffee',
        type: InteractionType.tap,
        timestamp: now,
        timeToTapMs: 420,
        reward: 1.0,
        contextVector: const [0.5, 1.0],
      );

      expect(event.slotId, 'home_quick_actions');
      expect(event.itemId, 'order_coffee');
      expect(event.type, InteractionType.tap);
      expect(event.timestamp, now);
      expect(event.timeToTapMs, 420);
      expect(event.reward, 1.0);
      expect(event.contextVector, const [0.5, 1.0]);
    });
  });
}

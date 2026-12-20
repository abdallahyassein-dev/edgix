import 'dart:typed_data';

import 'package:edgix/edgix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ArmModelState', () {
    test('initial() constructs d x d identity matrix and zero bVector', () {
      final now = DateTime(2026, 12, 15, 13);
      final state = ArmModelState.initial(
        slotId: 'home_quick_actions',
        itemId: 'order_coffee',
        dimension: 3,
        updatedAt: now,
      );

      expect(state.dimension, 3);
      expect(state.pullCount, 0);
      expect(state.updatedAt, now);
      expect(
        state.aInverse,
        equals(const [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]),
      );
      expect(state.bVector, equals(const [0.0, 0.0, 0.0]));
    });

    test('initial() scales diagonal by 1/lambda, supports Warm Prior & Float64List', () {
      final now = DateTime(2026, 12, 17, 13);
      final regularized = ArmModelState.initial(
        slotId: 'home_quick_actions',
        itemId: 'order_coffee',
        dimension: 2,
        lambda: 2.0,
        initialBiasPrior: 0.25,
        updatedAt: now,
      );

      expect(regularized.aInverse, isA<Float64List>());
      expect(regularized.bVector, isA<Float64List>());
      expect(regularized.aInverse, equals(const [0.5, 0.0, 0.0, 0.5]));
      expect(regularized.bVector, equals(const [0.25, 0.0]));
      expect(() => regularized.bVector[0] = 9.0, throwsUnsupportedError);

      expect(
        () => ArmModelState.initial(slotId: 's', itemId: 'i', dimension: 0),
        throwsArgumentError,
      );
      expect(
        () => ArmModelState.initial(
          slotId: 's',
          itemId: 'i',
          dimension: 2,
          lambda: 0.0,
        ),
        throwsArgumentError,
      );
      expect(
        () => ArmModelState.initial(
          slotId: 's',
          itemId: 'i',
          dimension: 2,
          lambda: double.nan,
        ),
        throwsArgumentError,
      );
      expect(
        () => ArmModelState.initial(
          slotId: 's',
          itemId: 'i',
          dimension: 2,
          initialBiasPrior: double.infinity,
        ),
        throwsArgumentError,
      );
    });

    test('validates matrix dimensions and pullCount via assertions', () {
      final now = DateTime(2026, 12, 15, 13);

      expect(
        () => ArmModelState(
          slotId: 's',
          itemId: 'i',
          dimension: 2,
          aInverse: const [1.0, 0.0, 0.0], // should be 4
          bVector: const [0.0, 0.0],
          updatedAt: now,
        ),
        throwsAssertionError,
      );

      expect(
        () => ArmModelState(
          slotId: 's',
          itemId: 'i',
          dimension: 2,
          aInverse: const [1.0, 0.0, 0.0, 1.0],
          bVector: const [0.0], // should be 2
          updatedAt: now,
        ),
        throwsAssertionError,
      );

      expect(
        () => ArmModelState(
          slotId: 's',
          itemId: 'i',
          dimension: 2,
          aInverse: const [1.0, 0.0, 0.0, 1.0],
          bVector: const [0.0, 0.0],
          pullCount: -1,
          updatedAt: now,
        ),
        throwsAssertionError,
      );
    });

    test('round-trips cleanly through toJson and fromJson', () {
      final initial =
          ArmModelState.initial(
            slotId: 'home_quick_actions',
            itemId: 'offers',
            dimension: 2,
            updatedAt: DateTime(2026, 12, 15, 13, 30),
          ).copyWith(
            aInverse: const [0.8, -0.1, -0.1, 0.9],
            bVector: const [1.25, -0.5],
            pullCount: 7,
          );

      final restored = ArmModelState.fromJson(initial.toJson());
      expect(restored, equals(initial));
      expect(restored.hashCode, equals(initial.hashCode));
    });
  });

  group('InteractionEvent serialization', () {
    test('round-trips cleanly through toJson and fromJson', () {
      final event = InteractionEvent(
        slotId: 'home_quick_actions',
        itemId: 'order_coffee',
        type: InteractionType.tap,
        timestamp: DateTime(2026, 12, 15, 13, 45),
        timeToTapMs: 380,
        reward: 0.92,
        contextVector: const [1.0, 1.0, 0.0, 0.5],
      );

      final restored = InteractionEvent.fromJson(event.toJson());
      expect(restored, equals(event));
      expect(restored.hashCode, equals(event.hashCode));
    });
  });
}

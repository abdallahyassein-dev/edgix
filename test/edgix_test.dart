import 'package:edgix/edgix.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Edgix smoke tests', () {
    test('UserContext.autoDetect captures current timestamp', () {
      final context = UserContext.autoDetect();
      expect(context.timestamp, isA<DateTime>());
    });

    testWidgets('EdgixSlot renders all candidate widgets', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: EdgixSlot(
            slotId: 'home_quick_actions',
            context: UserContext.autoDetect(),
            candidates: const [
              EdgixItem(id: 'order_coffee', widget: Text('Order Coffee')),
              EdgixItem(id: 'track_expense', widget: Text('Track Expense')),
              EdgixItem(id: 'offers', widget: Text('Daily Offers')),
            ],
            pinnedIds: const ['wallet_balance'],
            onInteraction: EdgixEngine.recordReward,
          ),
        ),
      );

      expect(find.text('Order Coffee'), findsOneWidget);
      expect(find.text('Track Expense'), findsOneWidget);
      expect(find.text('Daily Offers'), findsOneWidget);
    });
  });
}

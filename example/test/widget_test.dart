import 'package:edgix_demo/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Delivery App opens by default, adapts Categories & Stores, and pins Sponsored store',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const EdgixDemoApp());
      await tester.pumpAndSettle();

      // Default landing screen: Realistic Delivery App
      expect(find.text('Maadi, Cairo'), findsOneWidget);
      expect(find.text('QuickMart Express'), findsOneWidget);
      expect(find.text('Roast & Co. Coffee'), findsOneWidget);

      // Tap 'Coffee' category twice
      await tester.tap(find.text('Coffee'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coffee'));
      await tester.pumpAndSettle();

      // Re-open app -> Coffee category moves to top-left (above Sweets/Flowers)
      await tester.tap(find.text('Re-Open App (Next Visit)'));
      await tester.pumpAndSettle();

      final coffeeCatPos = tester.getTopLeft(find.text('Coffee'));
      final flowersCatPos = tester.getTopLeft(find.text('Flowers'));
      expect(coffeeCatPos.dy, lessThan(flowersCatPos.dy));

      // Sponsored store stays pinned at top of Popular Near You
      final sponsoredY = tester.getTopLeft(find.text('QuickMart Express')).dy;
      final burgerY = tester.getTopLeft(find.text('Flame House Burgers')).dy;
      expect(sponsoredY, lessThan(burgerY));
    },
  );

  testWidgets(
    'Navigates to Quickstart Grid and Advanced Lab from Delivery App menu',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const EdgixDemoApp());
      await tester.pumpAndSettle();

      // Open More Demos menu -> Quickstart 2x2 Grid
      await tester.tap(find.byTooltip('More Demos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quickstart 2×2 Grid'));
      await tester.pumpAndSettle();

      expect(find.text('Edgix • Quickstart'), findsOneWidget);
      expect(find.text('Wallet'), findsOneWidget);
      expect(find.text('Coffee'), findsOneWidget);

      // Tap Coffee twice, then start Next Session -> Coffee promotes above Offers/Expenses
      await tester.tap(find.text('Coffee'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coffee'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next Session (Apply Learned Order)'));
      await tester.pumpAndSettle();

      final walletPos = tester.getTopLeft(find.text('Wallet'));
      final coffeePos = tester.getTopLeft(find.text('Coffee'));
      final expensesPos = tester.getTopLeft(find.text('Expenses'));

      expect(walletPos.dy, equals(coffeePos.dy));
      expect(coffeePos.dy, lessThan(expensesPos.dy));

      // Navigate to Advanced Lab
      await tester.tap(find.text('Advanced Lab'));
      await tester.pumpAndSettle();

      expect(find.text('Advanced Lab (A/B & Debug)'), findsOneWidget);
      expect(find.text('EDGIX • DEBUG OVERLAY'), findsOneWidget);

      await tester.tap(find.text('Train +5 Sessions'));
      await tester.pumpAndSettle();

      final advWalletY = tester.getTopLeft(find.text('Wallet Balance')).dy;
      final advCoffeeY = tester.getTopLeft(find.text('Order Coffee')).dy;
      final advTransitY = tester.getTopLeft(find.text('Transit Pass')).dy;

      expect(advWalletY, lessThan(advCoffeeY));
      expect(advCoffeeY, lessThan(advTransitY));
    },
  );
}

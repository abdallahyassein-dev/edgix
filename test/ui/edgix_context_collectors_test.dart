import 'package:edgix/edgix.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EdgixNavigationObserver', () {
    testWidgets(
      'automatically updates previousScreen and sessionDepth on push/pop/replace',
      (WidgetTester tester) async {
        final tracker = EdgixContextTracker();
        final observer = EdgixNavigationObserver(tracker: tracker);

        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFFFFFFFF),
            navigatorObservers: [observer],
            initialRoute: '/home',
            onGenerateInitialRoutes: (initialRoute) => [
              PageRouteBuilder<void>(
                settings: RouteSettings(name: initialRoute),
                pageBuilder: (context, animation, secondaryAnimation) =>
                    Text(initialRoute),
              ),
            ],
            onGenerateRoute: (settings) {
              return PageRouteBuilder<void>(
                settings: settings,
                pageBuilder: (context, animation, secondaryAnimation) =>
                    Text(settings.name ?? ''),
              );
            },
          ),
        );

        expect(tracker.currentScreen, '/home');
        expect(tracker.previousScreen, isNull);
        expect(tracker.sessionDepth, 1);

        final navigator = tester.state<NavigatorState>(find.byType(Navigator));

        navigator.pushNamed('/wallet');
        await tester.pumpAndSettle();
        expect(tracker.currentScreen, '/wallet');
        expect(tracker.previousScreen, '/home');
        expect(tracker.sessionDepth, 2);

        navigator.pushReplacementNamed('/offers');
        await tester.pumpAndSettle();
        expect(tracker.currentScreen, '/offers');
        expect(tracker.previousScreen, '/wallet');
        expect(tracker.sessionDepth, 3);

        navigator.pop();
        await tester.pumpAndSettle();
        expect(tracker.currentScreen, '/home');
        expect(tracker.previousScreen, '/offers');
        expect(tracker.sessionDepth, 4);
      },
    );

    testWidgets(
      'strips query parameters and fragments from route names to prevent PII leakage',
      (WidgetTester tester) async {
        final tracker = EdgixContextTracker();
        final observer = EdgixNavigationObserver(tracker: tracker);

        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFFFFFFFF),
            navigatorObservers: [observer],
            initialRoute: '/home',
            onGenerateRoute: (settings) {
              return PageRouteBuilder<void>(
                settings: settings,
                pageBuilder: (context, animation, secondaryAnimation) =>
                    const Text('Route'),
              );
            },
          ),
        );

        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.pushNamed('/checkout?user_id=99&token=secret_abc#summary');
        await tester.pumpAndSettle();

        expect(tracker.currentScreen, '/checkout');
        expect(tracker.previousScreen, '/home');
      },
    );
  });

  group('EdgixScrollTracker', () {
    testWidgets(
      'measures scroll velocity passively without blocking scrolling',
      (WidgetTester tester) async {
        final tracker = EdgixContextTracker();
        var fakeNow = DateTime(2026, 12, 14, 17);

        DateTime nextClock() {
          fakeNow = fakeNow.add(const Duration(milliseconds: 50));
          return fakeNow;
        }

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: EdgixScrollTracker(
              tracker: tracker,
              nowProvider: nextClock,
              child: ListView.builder(
                itemCount: 50,
                itemBuilder: (_, index) =>
                    SizedBox(height: 80, child: Text('Item $index')),
              ),
            ),
          ),
        );

        expect(tracker.scrollSpeedPxPerSec, 0.0);

        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();

        expect(tracker.scrollSpeedPxPerSec, greaterThan(0.0));

        final ctx = UserContext.autoDetect(tracker: tracker);
        expect(ctx.scrollSpeedPxPerSec, equals(tracker.scrollSpeedPxPerSec));
      },
    );
  });
}

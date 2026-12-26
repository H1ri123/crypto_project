import 'package:cryptodits/main.dart';
import 'package:cryptodits/screens/heatmap_screen.dart';
import 'package:cryptodits/screens/home_screen.dart';
import 'package:cryptodits/screens/markets_screen.dart';
import 'package:cryptodits/screens/more_screen.dart';
import 'package:cryptodits/screens/secret_feature_screen.dart';
import 'package:cryptodits/screens/whales_screen.dart';
import 'package:cryptodits/widgets/async_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('HomeScreen shows all four tabs and switches between them', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const CryptoDitsApp(showSplash: false));

    final navBar = find.byType(BottomNavigationBar);
    expect(navBar, findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Markets')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Heatmap')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Whales')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('Secret')), findsOneWidget);
    expect(find.descendant(of: navBar, matching: find.text('More')), findsNothing);

    expect(find.text('No Market Data'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('Heatmap')));
    await tester.pumpAndSettle();
    expect(find.text('No Heatmap Data'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('Whales')));
    await tester.pumpAndSettle();
    expect(
      find.text('Waiting for whale trades over \$100,000...'),
      findsOneWidget,
    );

    await tester.tap(find.descendant(of: navBar, matching: find.text('Secret')));
    await tester.pumpAndSettle();
    expect(find.byType(SecretFeatureScreen), findsOneWidget);
  });

  testWidgets('All tab screens render loading, error with Retry, and empty states', (
    WidgetTester tester,
  ) async {
    final screenCases = <({
      String name,
      String emptyTitle,
      Widget Function(ViewStatus status, VoidCallback onRetry) builder,
    })>[
      (
        name: 'MarketsScreen',
        emptyTitle: 'No Market Data',
        builder: (status, onRetry) =>
            MarketsScreen(status: status, onRetry: onRetry),
      ),
      (
        name: 'HeatmapScreen',
        emptyTitle: 'No Heatmap Data',
        builder: (status, onRetry) =>
            HeatmapScreen(status: status, onRetry: onRetry),
      ),
      (
        name: 'WhalesScreen',
        emptyTitle: 'No Whale Alerts',
        builder: (status, onRetry) =>
            WhalesScreen(status: status, onRetry: onRetry),
      ),
      (
        name: 'MoreScreen',
        emptyTitle: 'Nothing Here Yet',
        builder: (status, onRetry) =>
            MoreScreen(status: status, onRetry: onRetry),
      ),
    ];

    for (final testCase in screenCases) {
      var retried = false;

      // Loading state (shimmer placeholders)
      await tester.pumpWidget(_wrap(testCase.builder(ViewStatus.loading, () {})));
      await tester.pump();
      expect(
        find.byType(ShimmerBox),
        findsWidgets,
        reason: '${testCase.name} should render shimmer boxes while loading',
      );

      // Error state with Retry button
      await tester.pumpWidget(
        _wrap(testCase.builder(ViewStatus.error, () => retried = true)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Retry'),
        findsOneWidget,
        reason: '${testCase.name} should display a Retry button on error',
      );
      await tester.tap(find.text('Retry'));
      expect(
        retried,
        isTrue,
        reason: '${testCase.name} Retry button should invoke callback',
      );

      // Empty state
      await tester.pumpWidget(_wrap(testCase.builder(ViewStatus.empty, () {})));
      await tester.pumpAndSettle();
      expect(
        find.text(testCase.emptyTitle),
        findsOneWidget,
        reason: '${testCase.name} should display empty state copy',
      );
    }
  });

  testWidgets('LoadingStateView supports CircularProgressIndicator mode', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const LoadingStateView(useSpinner: true, message: 'Syncing')),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Syncing'), findsOneWidget);
  });

  testWidgets('HomeScreen propagates retry callbacks to active tab', (
    WidgetTester tester,
  ) async {
    var marketsRetried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          marketsStatus: ViewStatus.error,
          onRetryMarkets: () => marketsRetried = true,
        ),
      ),
    );

    await tester.tap(find.text('Retry'));
    expect(marketsRetried, isTrue);
  });
}

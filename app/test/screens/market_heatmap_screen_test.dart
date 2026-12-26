import 'package:cryptodits/models/market_ticker.dart';
import 'package:cryptodits/screens/candlestick_screen.dart';
import 'package:cryptodits/screens/market_heatmap_screen.dart';
import 'package:cryptodits/widgets/async_state_view.dart';
import 'package:cryptodits/widgets/treemap_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(body: child),
  );
}

void main() {
  group('computeSquarifiedTreemap', () {
    test('allocates tile areas proportional to volume and fills bounds', () {
      const bounds = Rect.fromLTWH(0, 0, 400, 600);
      final layout = computeSquarifiedTreemap<String>(
        items: const [
          TreemapItem(data: 'BTC', weight: 600),
          TreemapItem(data: 'ETH', weight: 300),
          TreemapItem(data: 'SOL', weight: 100),
        ],
        bounds: bounds,
      );

      expect(layout.length, 3);
      final totalArea = layout.fold<double>(
        0,
        (sum, node) => sum + (node.rect.width * node.rect.height),
      );
      expect(totalArea, closeTo(bounds.width * bounds.height, 0.01));

      final bySymbol = {for (final node in layout) node.data: node.rect};
      final btcArea = bySymbol['BTC']!.width * bySymbol['BTC']!.height;
      final ethArea = bySymbol['ETH']!.width * bySymbol['ETH']!.height;
      final solArea = bySymbol['SOL']!.width * bySymbol['SOL']!.height;

      expect(btcArea / totalArea, closeTo(0.6, 0.001));
      expect(ethArea / totalArea, closeTo(0.3, 0.001));
      expect(solArea / totalArea, closeTo(0.1, 0.001));
    });

    test('handles zero or negative weights gracefully', () {
      const bounds = Rect.fromLTWH(0, 0, 300, 300);
      final layout = computeSquarifiedTreemap<String>(
        items: const [
          TreemapItem(data: 'A', weight: 0),
          TreemapItem(data: 'B', weight: -5),
        ],
        bounds: bounds,
      );

      expect(layout.length, 2);
      for (final node in layout) {
        expect(node.rect.width, greaterThan(0));
        expect(node.rect.height, greaterThan(0));
      }
    });
  });

  group('MarketHeatmapScreen', () {
    test('maps 24h percentage change into four color tiers', () {
      expect(
        MarketHeatmapScreen.tileColorForChange(8.5),
        MarketHeatmapScreen.strongGainColor,
      );
      expect(
        MarketHeatmapScreen.tileColorForChange(1.2),
        MarketHeatmapScreen.mildGainColor,
      );
      expect(
        MarketHeatmapScreen.tileColorForChange(-2.1),
        MarketHeatmapScreen.mildLossColor,
      );
      expect(
        MarketHeatmapScreen.tileColorForChange(-7.4),
        MarketHeatmapScreen.heavyLossColor,
      );
    });

    testWidgets(
      'renders up to 30 proportional tiles and navigates to CandlestickScreen on tap',
      (WidgetTester tester) async {
        final tickers = [
          const MarketTicker(
            symbol: 'BTC/USDT',
            price: 65000,
            changePercent24h: 6.5,
            quoteVolume24h: 5000,
          ),
          const MarketTicker(
            symbol: 'ETH/USDT',
            price: 3400,
            changePercent24h: 1.4,
            quoteVolume24h: 2500,
          ),
          const MarketTicker(
            symbol: 'SOL/USDT',
            price: 180,
            changePercent24h: -2.0,
            quoteVolume24h: 1500,
          ),
          const MarketTicker(
            symbol: 'DOGE/USDT',
            price: 0.14,
            changePercent24h: -8.2,
            quoteVolume24h: 1000,
          ),
          for (var i = 5; i <= 34; i++)
            MarketTicker(
              symbol: 'TKN$i/USDT',
              price: 10.0,
              changePercent24h: i.isEven ? 2.0 : -1.5,
              quoteVolume24h: 100.0 + i,
            ),
        ];

        await tester.pumpWidget(
          _wrap(
            MarketHeatmapScreen(
              status: ViewStatus.content,
              tickers: tickers,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('24h performance · 30 pairs'), findsOneWidget);
        expect(find.text('+6.50%'), findsOneWidget);
        expect(find.text('-8.20%'), findsOneWidget);

        final btcSize = tester.getSize(
          find.byKey(const ValueKey('heatmap_tile_BTC/USDT')),
        );
        final dogeSize = tester.getSize(
          find.byKey(const ValueKey('heatmap_tile_DOGE/USDT')),
        );
        expect(
          btcSize.width * btcSize.height,
          greaterThan(dogeSize.width * dogeSize.height),
        );

        await tester.tap(find.byKey(const ValueKey('heatmap_tile_BTC/USDT')));
        await tester.pumpAndSettle();

        expect(find.byType(CandlestickScreen), findsOneWidget);
        expect(find.text('BTC/USDT'), findsOneWidget);
      },
    );

    testWidgets('renders loading, error with Retry, and empty states', (
      WidgetTester tester,
    ) async {
      var retried = false;

      await tester.pumpWidget(
        _wrap(const MarketHeatmapScreen(status: ViewStatus.loading)),
      );
      await tester.pump();
      expect(find.byType(ShimmerBox), findsWidgets);

      await tester.pumpWidget(
        _wrap(
          MarketHeatmapScreen(
            status: ViewStatus.error,
            onRetry: () => retried = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);

      await tester.pumpWidget(
        _wrap(const MarketHeatmapScreen(status: ViewStatus.empty)),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Heatmap Data'), findsOneWidget);
    });
  });
}

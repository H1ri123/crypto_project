import 'package:cryptodits/models/market_ticker.dart';
import 'package:cryptodits/providers/market_provider.dart';
import 'package:cryptodits/screens/candlestick_screen.dart';
import 'package:cryptodits/screens/live_market_screen.dart';
import 'package:cryptodits/widgets/async_state_view.dart';
import 'package:cryptodits/widgets/market_ticker_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(body: child),
  );
}

Color? _animatedRowColor(WidgetTester tester) {
  final container = tester.widget<AnimatedContainer>(
    find.byType(AnimatedContainer),
  );
  final decoration = container.decoration! as BoxDecoration;
  return decoration.color;
}

void main() {
  group('MarketTicker', () {
    test('normalizes symbols and parses common backend schemas', () {
      final ticker = MarketTicker.tryFromJson({
        'symbol': 'btcusdt',
        'last_price': '64250.5',
        'change_24h': 3.1415,
        'quote_volume_24h': 125000000,
      });

      expect(ticker, isNotNull);
      expect(ticker!.symbol, 'BTC/USDT');
      expect(ticker.isUsdtPair, isTrue);
      expect(ticker.formattedPrice, '\$64,250.50');
      expect(ticker.formattedChangePercent, '+3.14%');
    });

    test('formats sub-dollar prices with higher precision', () {
      const ticker = MarketTicker(
        symbol: 'DOGE/USDT',
        price: 0.1425,
        changePercent24h: -2.5,
      );
      expect(ticker.formattedPrice, '\$0.1425');
      expect(ticker.formattedChangePercent, '-2.50%');
    });
  });

  group('MarketProvider', () {
    test('filters non-USDT pairs, sorts by volume, and caps at top 30', () {
      final provider = MarketProvider();
      addTearDown(provider.dispose);

      final batch = <Map<String, dynamic>>[
        {'symbol': 'ETHBTC', 'price': 0.05, 'change_24h': 1.0, 'volume': 9e9},
        for (var i = 1; i <= 35; i++)
          {
            'symbol': 'COIN${i}USDT',
            'price': i.toDouble(),
            'change_24h': i % 2 == 0 ? 1.5 : -0.8,
            'quote_volume_24h': i * 1000.0,
          },
      ];

      provider.handleEvent({'type': 'markets', 'data': batch});

      final tickers = provider.tickers;
      expect(tickers.length, 30);
      expect(tickers.first.symbol, 'COIN35/USDT');
      expect(tickers.last.symbol, 'COIN6/USDT');
      expect(tickers.every((t) => t.isUsdtPair), isTrue);
      expect(provider.status, ViewStatus.content);
    });

    test('tracks previousPrice on single ticker updates', () {
      final provider = MarketProvider();
      addTearDown(provider.dispose);

      provider.handleEvent({
        'symbol': 'BTCUSDT',
        'price': 60000.0,
        'change_24h': 1.2,
      });
      expect(provider.tickers.single.previousPrice, isNull);

      provider.handleEvent({
        'symbol': 'BTCUSDT',
        'price': 60500.0,
        'change_24h': 2.0,
      });
      expect(provider.tickers.single.price, 60500.0);
      expect(provider.tickers.single.previousPrice, 60000.0);
    });
  });

  group('MarketTickerTile', () {
    testWidgets('flashes subtle green on price increase and reverts after 400ms', (
      WidgetTester tester,
    ) async {
      const initial = MarketTicker(
        symbol: 'BTC/USDT',
        price: 65000.0,
        changePercent24h: 2.35,
      );
      await tester.pumpWidget(_wrap(const MarketTickerTile(ticker: initial)));

      expect(find.text('BTC/USDT'), findsOneWidget);
      expect(find.text('\$65,000.00'), findsOneWidget);
      expect(find.text('+2.35%'), findsOneWidget);
      expect(_animatedRowColor(tester), CryptoColors.surface);

      const increased = MarketTicker(
        symbol: 'BTC/USDT',
        price: 65120.0,
        changePercent24h: 2.55,
      );
      await tester.pumpWidget(_wrap(const MarketTickerTile(ticker: increased)));
      await tester.pump();

      expect(_animatedRowColor(tester), MarketTickerTile.flashUpColor);

      // Advance past 400ms flash timer + return animation.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_animatedRowColor(tester), CryptoColors.surface);
    });

    testWidgets('flashes subtle red on price decrease and reverts after 400ms', (
      WidgetTester tester,
    ) async {
      const initial = MarketTicker(
        symbol: 'ETH/USDT',
        price: 3400.0,
        changePercent24h: 0.5,
      );
      await tester.pumpWidget(_wrap(const MarketTickerTile(ticker: initial)));

      const decreased = MarketTicker(
        symbol: 'ETH/USDT',
        price: 3380.0,
        changePercent24h: -0.25,
      );
      await tester.pumpWidget(_wrap(const MarketTickerTile(ticker: decreased)));
      await tester.pump();

      expect(_animatedRowColor(tester), MarketTickerTile.flashDownColor);

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_animatedRowColor(tester), CryptoColors.surface);
    });
  });

  group('LiveMarketScreen', () {
    testWidgets('caps displayed list at 30 rows and navigates to CandlestickScreen', (
      WidgetTester tester,
    ) async {
      final tickers = [
        for (var i = 1; i <= 35; i++)
          MarketTicker(
            symbol: 'TKN$i/USDT',
            price: 10.0 + i,
            changePercent24h: i.isEven ? 1.25 : -0.75,
          ),
      ];

      await tester.pumpWidget(
        _wrap(
          LiveMarketScreen(
            status: ViewStatus.content,
            tickers: tickers,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Top 30 markets'), findsOneWidget);
      expect(find.text('TKN1/USDT'), findsOneWidget);

      await tester.tap(find.text('TKN1/USDT'));
      await tester.pumpAndSettle();

      expect(find.byType(CandlestickScreen), findsOneWidget);
      expect(find.text('TKN1/USDT'), findsOneWidget);
    });

    testWidgets('renders loading, error with Retry, and empty states', (
      WidgetTester tester,
    ) async {
      var retried = false;

      await tester.pumpWidget(
        _wrap(const LiveMarketScreen(status: ViewStatus.loading)),
      );
      await tester.pump();
      expect(find.byType(ShimmerBox), findsWidgets);

      await tester.pumpWidget(
        _wrap(
          LiveMarketScreen(
            status: ViewStatus.error,
            onRetry: () => retried = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);

      await tester.pumpWidget(
        _wrap(const LiveMarketScreen(status: ViewStatus.empty)),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Market Data'), findsOneWidget);
    });
  });
}

import 'dart:convert';

import 'package:cryptodits/models/candle.dart';
import 'package:cryptodits/models/whale_trade.dart';
import 'package:cryptodits/providers/market_provider.dart';
import 'package:cryptodits/providers/whale_trades_provider.dart';
import 'package:cryptodits/screens/compare_screen.dart';
import 'package:cryptodits/services/compare_api_service.dart';
import 'package:cryptodits/services/ticker_api_service.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('TickerApiService parses /api/tickers exact backend schema', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/tickers');
      return http.Response(
        jsonEncode({
          'count': 1,
          'updatedAt': 1798223509.12,
          'tickers': [
            {
              'symbol': 'BTCUSDT',
              'price': 49470.41,
              'openPrice': 48902.66,
              'highPrice': 50704.68,
              'lowPrice': 48201.01,
              'priceChange': 567.75,
              'priceChangePercent': 1.161,
              'volume': 27155.42,
              'quoteVolume': 1344981739.39,
              'eventTime': 1798223509017,
            },
          ],
        }),
        200,
      );
    });

    final api = TickerApiService(baseUrl: 'http://127.0.0.1:8000', client: client);
    final tickers = await api.fetchTickers();
    expect(tickers.length, 1);
    expect(tickers.first.symbol, 'BTC/USDT');
    expect(tickers.first.price, 49470.41);
    expect(tickers.first.changePercent24h, 1.161);
    expect(tickers.first.quoteVolume24h, 1344981739.39);
    expect(tickers.first.openPrice, 48902.66);
    expect(tickers.first.highPrice, 50704.68);
    expect(tickers.first.lowPrice, 48201.01);
  });

  test('MarketProvider handles ticker_snapshot, ticker_update, and ignores whale_trade', () async {
    final provider = MarketProvider();
    addTearDown(provider.dispose);

    provider.handleEvent({
      'type': 'ticker_snapshot',
      'data': [
        {
          'symbol': 'BTCUSDT',
          'price': 49470.41,
          'priceChangePercent': 1.161,
          'quoteVolume': 1344981739.39,
        },
      ],
    });
    expect(provider.tickers.length, 1);
    expect(provider.tickers.first.price, 49470.41);

    provider.handleEvent({
      'type': 'whale_trade',
      'data': {
        'symbol': 'BTCUSDT',
        'tradeId': 123456789,
        'price': 49500.0,
        'quantity': 3.5,
        'usdValue': 173250.0,
        'side': 'BUY',
        'tradeTime': 1798223509123,
      },
    });
    expect(provider.tickers.first.price, 49470.41);

    provider.handleEvent({
      'type': 'ticker_update',
      'data': [
        {
          'symbol': 'BTCUSDT',
          'price': 49520.0,
          'priceChangePercent': 1.25,
          'quoteVolume': 1345000000.0,
        },
      ],
    });
    expect(provider.tickers.first.price, 49520.0);
    expect(provider.tickers.first.previousPrice, 49470.41);
  });

  test('WhaleTrade parses exact backend camelCase schema and provider deduplicates tradeId', () {
    final provider = WhaleTradesProvider();
    addTearDown(provider.dispose);

    final event = {
      'type': 'whale_trade',
      'data': {
        'symbol': 'BTCUSDT',
        'tradeId': 123456789,
        'price': 49500.0,
        'quantity': 3.5,
        'usdValue': 173250.0,
        'side': 'BUY',
        'tradeTime': 1798223509123,
      },
    };

    provider.handleEvent(event);
    provider.handleEvent(event);

    expect(provider.trades.length, 1);
    final trade = provider.trades.first;
    expect(trade.id, '123456789');
    expect(trade.symbol, 'BTC/USDT');
    expect(trade.formattedUsdValue, '\$173,250');
    expect(trade.side, TradeSide.buy);
  });

  testWidgets('CompareScreen calls /api/compare, plots both series, and shows finalPercent under the chart', (
    WidgetTester tester,
  ) async {
    String? requestedUrl;
    final api = CompareApiService(
      baseUrl: 'http://127.0.0.1:8000',
      client: MockClient((request) async {
        requestedUrl = request.url.toString();
        return http.Response(
          jsonEncode({
            'interval': '1h',
            'limit': 168,
            'cached': true,
            'coin1': {
              'symbol': 'BTCUSDT',
              'startPrice': 46925.65,
              'finalPrice': 49602.28,
              'finalPercent': 5.704,
              'points': [
                {'time': 1797706800000, 'price': 46925.65, 'percentChange': 0.0},
                {'time': 1798308000000, 'price': 49602.28, 'percentChange': 5.704},
              ],
            },
            'coin2': {
              'symbol': 'ETHUSDT',
              'startPrice': 1578.64,
              'finalPrice': 1585.0,
              'finalPercent': 2.6568,
              'points': [
                {'time': 1797706800000, 'price': 1578.64, 'percentChange': 0.0},
                {'time': 1798308000000, 'price': 1585.0, 'percentChange': 2.6568},
              ],
            },
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: CompareScreen(
          initialTimeframe: CandleTimeframe.h1,
          compareApiService: api,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      requestedUrl,
      'http://127.0.0.1:8000/api/compare?symbol1=BTCUSDT&symbol2=ETHUSDT&interval=1h&limit=168',
    );
    expect(find.byType(LineChart), findsOneWidget);
    expect(find.text('Hourly trend'), findsOneWidget);
    expect(find.text('Ahead'), findsOneWidget);
    expect(find.text('+5.70%'), findsOneWidget);
    expect(find.text('+2.66%'), findsOneWidget);

    final chartBottom = tester.getBottomLeft(find.byType(LineChart)).dy;
    final btcFinalY = tester.getTopLeft(find.text('+5.70%')).dy;
    final ethFinalY = tester.getTopLeft(find.text('+2.66%')).dy;
    expect(btcFinalY, greaterThan(chartBottom));
    expect(ethFinalY, greaterThan(chartBottom));
  });
}

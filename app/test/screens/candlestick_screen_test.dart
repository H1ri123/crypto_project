import 'dart:async';
import 'dart:convert';

import 'package:cryptodits/models/candle.dart';
import 'package:cryptodits/screens/candlestick_screen.dart';
import 'package:cryptodits/services/backend_stream_service.dart';
import 'package:cryptodits/services/candle_api_service.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeSink implements WebSocketSink {
  final Completer<void> _done = Completer<void>();

  @override
  void add(dynamic data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) => stream.drain<void>();

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;
}

class _FakeChannel implements WebSocketChannel {
  final StreamController<dynamic> incoming =
      StreamController<dynamic>.broadcast();
  final _FakeSink _sink = _FakeSink();

  void emitJson(Map<String, dynamic> payload) {
    incoming.add(jsonEncode(payload));
  }

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Map<String, dynamic>> _sampleCandles() {
  final base = DateTime.utc(2026, 12, 25, 10, 0);
  return [
    {
      'open_time': base.millisecondsSinceEpoch,
      'open': 100.0,
      'high': 106.0,
      'low': 98.0,
      'close': 104.0,
    },
    {
      'open_time': base.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      'open': 104.0,
      'high': 108.0,
      'low': 102.0,
      'close': 105.0,
    },
  ];
}

void main() {
  group('Candle', () {
    test('parses object and array formats and updates live ticks', () {
      final fromMap = Candle.tryFromJson({
        'open_time': 1700000000,
        'open': '100',
        'high': '110',
        'low': '95',
        'close': '105',
      });
      expect(fromMap, isNotNull);
      expect(fromMap!.isBullish, isTrue);

      final updatedUp = fromMap.applyLiveTick(price: 115.0);
      expect(updatedUp.open, 100.0);
      expect(updatedUp.high, 115.0);
      expect(updatedUp.low, 95.0);
      expect(updatedUp.close, 115.0);

      final updatedDown = updatedUp.applyLiveTick(price: 90.0);
      expect(updatedDown.high, 115.0);
      expect(updatedDown.low, 90.0);
      expect(updatedDown.close, 90.0);
      expect(updatedDown.isBullish, isFalse);

      final fromList = Candle.tryFromJson([
        1700000000000,
        '200.5',
        '205.0',
        '199.0',
        '201.0',
        '1234',
      ]);
      expect(fromList, isNotNull);
      expect(fromList!.close, 201.0);
      expect(fromList.volume, 1234.0);
    });
  });

  group('CandleApiService', () {
    test('builds normalized endpoint URI with interval and limit query parameters', () {
      final api = CandleApiService(baseUrl: 'http://10.0.2.2:8000/');
      final uri = api.buildCandlesUri(
        symbol: 'BTC/USDT',
        timeframe: CandleTimeframe.m15,
      );
      expect(
        uri.toString(),
        'http://10.0.2.2:8000/api/candles/BTCUSDT?interval=15m&limit=100',
      );
    });

    test('parses candle responses and throws on non-200 status', () async {
      final mockClient = MockClient((request) async {
        if (request.url.queryParameters['interval'] == '1h') {
          return http.Response('Internal error', 500);
        }
        return http.Response(jsonEncode({'candles': _sampleCandles()}), 200);
      });
      final api = CandleApiService(client: mockClient);

      final candles = await api.fetchCandles(
        symbol: 'BTC/USDT',
        timeframe: CandleTimeframe.m1,
      );
      expect(candles.length, 2);
      expect(candles.last.close, 105.0);

      expect(
        () => api.fetchCandles(
          symbol: 'BTC/USDT',
          timeframe: CandleTimeframe.h1,
        ),
        throwsA(isA<CandleApiException>()),
      );
    });
  });

  group('CandlestickScreen', () {
    testWidgets(
      'renders timeframe chips, loads chart, switches timeframe, and updates rightmost candle live',
      (WidgetTester tester) async {
        final requestedIntervals = <String?>[];
        final api = CandleApiService(
          client: MockClient((request) async {
            requestedIntervals.add(request.url.queryParameters['interval']);
            return http.Response(jsonEncode(_sampleCandles()), 200);
          }),
        );

        final channel = _FakeChannel();
        final streamService = BackendStreamService(
          channelFactory: (_) => channel,
        );
        addTearDown(streamService.dispose);
        await streamService.connect();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: CandlestickScreen(
              symbol: 'BTC/USDT',
              candleApiService: api,
              streamService: streamService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(ChoiceChip, '1m'), findsOneWidget);
        expect(find.widgetWithText(ChoiceChip, '15m'), findsOneWidget);
        expect(find.widgetWithText(ChoiceChip, '1h'), findsOneWidget);
        expect(find.widgetWithText(ChoiceChip, '1d'), findsOneWidget);
        expect(requestedIntervals, ['1m']);
        expect(find.byType(CandlestickChart), findsOneWidget);

        // Live WebSocket tick pushes new high & close without refetching.
        channel.emitJson({'symbol': 'BTCUSDT', 'price': 112.5});
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();

        var chart = tester.widget<CandlestickChart>(
          find.byType(CandlestickChart),
        );
        expect(chart.data.candlestickSpots.last.close, 112.5);
        expect(chart.data.candlestickSpots.last.high, 112.5);
        expect(chart.data.candlestickSpots.last.low, 102.0);
        expect(chart.data.candlestickSpots.first.close, 104.0);
        expect(requestedIntervals, ['1m']);

        // Live WebSocket tick pushes new low.
        channel.emitJson({'symbol': 'BTC/USDT', 'price': 99.25});
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();

        chart = tester.widget<CandlestickChart>(find.byType(CandlestickChart));
        expect(chart.data.candlestickSpots.last.close, 99.25);
        expect(chart.data.candlestickSpots.last.high, 112.5);
        expect(chart.data.candlestickSpots.last.low, 99.25);
        expect(requestedIntervals, ['1m']);

        // Switching timeframe triggers a fresh historical fetch.
        await tester.tap(find.widgetWithText(ChoiceChip, '1h'));
        await tester.pumpAndSettle();
        expect(requestedIntervals, ['1m', '1h']);
      },
    );

    testWidgets('handles error with Retry and empty states cleanly', (
      WidgetTester tester,
    ) async {
      var callCount = 0;
      final api = CandleApiService(
        client: MockClient((request) async {
          callCount++;
          if (callCount == 1) {
            return http.Response('fail', 502);
          }
          return http.Response(jsonEncode([]), 200);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: CandlestickScreen(
            symbol: 'ETH/USDT',
            candleApiService: api,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chart Unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('No Candlestick Data'), findsOneWidget);
      expect(callCount, 2);
    });
  });
}

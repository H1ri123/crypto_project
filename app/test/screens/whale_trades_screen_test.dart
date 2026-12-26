import 'dart:async';
import 'dart:convert';

import 'package:cryptodits/models/whale_trade.dart';
import 'package:cryptodits/providers/whale_trades_provider.dart';
import 'package:cryptodits/screens/whale_trades_screen.dart';
import 'package:cryptodits/services/backend_stream_service.dart';
import 'package:cryptodits/widgets/async_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

  void emitEvent(Map<String, dynamic> event) {
    incoming.add(jsonEncode(event));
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

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(body: child),
  );
}

void main() {
  group('WhaleTrade', () {
    test('parses valid whale_trade event and formats USD value and local time', () {
      final ts = DateTime.utc(2026, 12, 25, 14, 30, 5);
      final trade = WhaleTrade.tryFromEvent({
        'type': 'whale_trade',
        'data': {
          'id': 't1',
          'symbol': 'btcusdt',
          'side': 'BUY',
          'usd_value': 245800.4,
          'timestamp': ts.millisecondsSinceEpoch,
        },
      });

      expect(trade, isNotNull);
      expect(trade!.symbol, 'BTC/USDT');
      expect(trade.isBuy, isTrue);
      expect(trade.formattedUsdValue, '\$245,800');
      expect(trade.formattedLocalTime, matches(RegExp(r'^\d{2}:\d{2}:\d{2}$')));
    });

    test('filters out non-whale events, <= \$100k trades, and untracked coins', () {
      // Wrong event type
      expect(
        WhaleTrade.tryFromEvent({
          'type': 'ticker',
          'symbol': 'BTCUSDT',
          'side': 'BUY',
          'usd_value': 500000,
        }),
        isNull,
      );

      // Exactly $100,000 is excluded (must be > $100,000)
      expect(
        WhaleTrade.tryFromEvent({
          'type': 'whale_trade',
          'symbol': 'ETHUSDT',
          'side': 'SELL',
          'usd_value': 100000,
        }),
        isNull,
      );

      // Untracked asset
      expect(
        WhaleTrade.tryFromEvent({
          'type': 'whale_trade',
          'symbol': 'DOGEUSDT',
          'side': 'BUY',
          'usd_value': 300000,
        }),
        isNull,
      );
    });

    test('infers side from is_buyer_maker and USD value from price * qty', () {
      final trade = WhaleTrade.tryFromEvent({
        'type': 'whale_trade',
        'symbol': 'SOL/USDT',
        'is_buyer_maker': true,
        'price': 200.0,
        'quantity': 750.0,
      });

      expect(trade, isNotNull);
      expect(trade!.isBuy, isFalse);
      expect(trade.formattedUsdValue, '\$150,000');
    });
  });

  group('WhaleTradesProvider', () {
    test('prepends newest whale_trade events from WebSocket stream', () async {
      final channel = _FakeChannel();
      final streamService = BackendStreamService(channelFactory: (_) => channel);
      final provider = WhaleTradesProvider(streamService: streamService);
      addTearDown(provider.dispose);
      addTearDown(streamService.dispose);

      provider.start();
      await pumpEventQueue();

      channel.emitEvent({
        'type': 'whale_trade',
        'symbol': 'ETHUSDT',
        'side': 'SELL',
        'usd_value': 125000,
        'id': 'first',
      });
      await pumpEventQueue();

      channel.emitEvent({
        'type': 'whale_trade',
        'symbol': 'BTCUSDT',
        'side': 'BUY',
        'usd_value': 245800,
        'id': 'second',
      });
      await pumpEventQueue();

      expect(provider.status, ViewStatus.content);
      expect(provider.trades.length, 2);
      expect(provider.trades.first.id, 'second');
      expect(provider.trades.last.id, 'first');
    });
  });

  group('WhaleTradesScreen', () {
    testWidgets('shows requested empty state message when no trades exist', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const WhaleTradesScreen(status: ViewStatus.empty)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Waiting for whale trades over \$100,000...'),
        findsOneWidget,
      );
    });

    testWidgets('displays newest trades first with BUY/SELL badges, USD value, and local time', (
      WidgetTester tester,
    ) async {
      final newest = WhaleTrade(
        id: '2',
        symbol: 'BTC/USDT',
        side: TradeSide.buy,
        usdValue: 245800,
        timestamp: DateTime(2026, 12, 25, 21, 50, 12),
      );
      final older = WhaleTrade(
        id: '1',
        symbol: 'SOL/USDT',
        side: TradeSide.sell,
        usdValue: 132450,
        timestamp: DateTime(2026, 12, 25, 21, 48, 5),
      );

      await tester.pumpWidget(
        _wrap(
          WhaleTradesScreen(
            status: ViewStatus.content,
            trades: [newest, older],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BTC/USDT'), findsOneWidget);
      expect(find.text('BUY'), findsOneWidget);
      expect(find.text('\$245,800'), findsOneWidget);
      expect(find.text('21:50:12'), findsOneWidget);

      expect(find.text('SOL/USDT'), findsOneWidget);
      expect(find.text('SELL'), findsOneWidget);
      expect(find.text('\$132,450'), findsOneWidget);
      expect(find.text('21:48:05'), findsOneWidget);

      final btcY = tester.getTopLeft(find.text('BTC/USDT')).dy;
      final solY = tester.getTopLeft(find.text('SOL/USDT')).dy;
      expect(btcY, lessThan(solY));
    });

    testWidgets('renders loading and error with Retry states', (
      WidgetTester tester,
    ) async {
      var retried = false;

      await tester.pumpWidget(
        _wrap(const WhaleTradesScreen(status: ViewStatus.loading)),
      );
      await tester.pump();
      expect(find.byType(ShimmerBox), findsWidgets);

      await tester.pumpWidget(
        _wrap(
          WhaleTradesScreen(
            status: ViewStatus.error,
            onRetry: () => retried = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });
  });
}

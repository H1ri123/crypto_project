import 'dart:async';
import 'dart:convert';

import 'package:cryptodits/services/backend_stream_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink implements WebSocketSink {
  final Completer<void> _doneCompleter = Completer<void>();
  bool isClosed = false;

  @override
  void add(dynamic data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) => stream.drain<void>();

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    isClosed = true;
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete();
    }
  }

  @override
  Future<void> get done => _doneCompleter.future;
}

class _FakeWebSocketChannel implements WebSocketChannel {
  _FakeWebSocketChannel({Completer<void>? readyCompleter})
    : _readyCompleter = readyCompleter ?? (Completer<void>()..complete());

  final StreamController<dynamic> incoming =
      StreamController<dynamic>.broadcast();
  final _FakeWebSocketSink fakeSink = _FakeWebSocketSink();
  final Completer<void> _readyCompleter;

  void emitMessage(dynamic message) {
    if (!incoming.isClosed) {
      incoming.add(message);
    }
  }

  void emitError(Object error) {
    if (!incoming.isClosed) {
      incoming.addError(error);
    }
  }

  Future<void> closeFromServer() async {
    if (!incoming.isClosed) {
      await incoming.close();
    }
  }

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  WebSocketSink get sink => fakeSink;

  @override
  Future<void> get ready => _readyCompleter.future;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('BackendStreamService', () {
    test('uses default platform WebSocket URL', () {
      final service = BackendStreamService();
      expect(service.uri.toString(), 'ws://10.71.14.228:8000/ws');
    });

    test('supports configurable base URL and path', () {
      final localhost = BackendStreamService(baseUrl: 'ws://localhost:8000/');
      expect(localhost.uri.toString(), 'ws://localhost:8000/ws');

      final device = BackendStreamService(
        baseUrl: 'ws://192.168.1.42:8000',
        path: 'stream',
      );
      expect(device.uri.toString(), 'ws://192.168.1.42:8000/stream');

      final secure = BackendStreamService(
        baseUrl: 'wss://example.com',
        path: '/ws/trades',
      );
      expect(secure.uri.toString(), 'wss://example.com/ws/trades');
    });

    test('rejects non-WebSocket schemes', () {
      expect(
        () => BackendStreamService(baseUrl: 'http://localhost:8000'),
        throwsArgumentError,
      );
    });

    test('parses JSON events and broadcasts to multiple listeners', () async {
      late _FakeWebSocketChannel channel;
      final service = BackendStreamService(
        channelFactory: (_) {
          channel = _FakeWebSocketChannel();
          return channel;
        },
      );
      addTearDown(service.dispose);

      final receivedA = <Map<String, dynamic>>[];
      final receivedB = <Map<String, dynamic>>[];
      final subA = service.events.listen(receivedA.add);
      final subB = service.events.listen(receivedB.add);
      addTearDown(subA.cancel);
      addTearDown(subB.cancel);

      await service.connect();
      expect(service.isConnected, isTrue);

      channel.emitMessage(jsonEncode({'type': 'price', 'symbol': 'BTC'}));
      channel.emitMessage(utf8.encode(jsonEncode({'type': 'ping', 'ok': true})));
      channel.emitMessage('not valid json');
      channel.emitMessage(jsonEncode([1, 2, 3]));
      await pumpEventQueue();

      expect(receivedA, [
        {'type': 'price', 'symbol': 'BTC'},
        {'type': 'ping', 'ok': true},
      ]);
      expect(receivedB, receivedA);
    });

    test('reconnects with exponential backoff on disconnect and resets on success', () async {
      final channels = <_FakeWebSocketChannel>[];
      final attemptTimes = <DateTime>[];

      final service = BackendStreamService(
        initialReconnectDelay: const Duration(milliseconds: 40),
        maxReconnectDelay: const Duration(milliseconds: 100),
        backoffMultiplier: 2.0,
        channelFactory: (_) {
          attemptTimes.add(DateTime.now());
          final attempt = channels.length;
          final readyCompleter = Completer<void>();
          if (attempt == 0) {
            readyCompleter.complete();
          } else if (attempt == 1 || attempt == 2) {
            // Fail handshake twice to verify backoff grows: 40ms -> 80ms -> 100ms (capped).
            readyCompleter.completeError(Exception('connection refused'));
          } else {
            readyCompleter.complete();
          }
          final channel = _FakeWebSocketChannel(readyCompleter: readyCompleter);
          channels.add(channel);
          return channel;
        },
      );
      addTearDown(service.dispose);

      final states = <BackendConnectionState>[];
      final stateSub = service.connectionStateStream.listen(states.add);
      addTearDown(stateSub.cancel);

      await service.connect();
      expect(service.isConnected, isTrue);
      expect(service.reconnectAttempt, 0);

      // Server closes first connection.
      await channels[0].closeFromServer();

      // Wait until the 4th channel (index 3) succeeds.
      await Future<void>.delayed(const Duration(milliseconds: 350));

      expect(channels.length, 4);
      expect(service.isConnected, isTrue);
      expect(service.reconnectAttempt, 0);
      expect(states, contains(BackendConnectionState.reconnecting));

      final gap1 = attemptTimes[1].difference(attemptTimes[0]).inMilliseconds;
      final gap2 = attemptTimes[2].difference(attemptTimes[1]).inMilliseconds;
      final gap3 = attemptTimes[3].difference(attemptTimes[2]).inMilliseconds;

      expect(gap1, greaterThanOrEqualTo(30));
      expect(gap2, greaterThanOrEqualTo(65));
      expect(gap3, greaterThanOrEqualTo(85));
    });

    test('reconnects after a stream error', () async {
      final channels = <_FakeWebSocketChannel>[];
      final service = BackendStreamService(
        initialReconnectDelay: const Duration(milliseconds: 25),
        channelFactory: (_) {
          final channel = _FakeWebSocketChannel();
          channels.add(channel);
          return channel;
        },
      );
      addTearDown(service.dispose);

      await service.connect();
      expect(channels.length, 1);

      channels[0].emitError(StateError('socket reset'));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(channels.length, 2);
      expect(service.isConnected, isTrue);
    });

    test('disconnect cancels pending reconnect timer', () async {
      final channels = <_FakeWebSocketChannel>[];
      final service = BackendStreamService(
        initialReconnectDelay: const Duration(milliseconds: 50),
        channelFactory: (_) {
          final channel = _FakeWebSocketChannel();
          channels.add(channel);
          return channel;
        },
      );
      addTearDown(service.dispose);

      await service.connect();
      await channels[0].closeFromServer();
      await pumpEventQueue();

      await service.disconnect();
      expect(service.connectionState, BackendConnectionState.disconnected);
      expect(service.reconnectAttempt, 0);

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(channels.length, 1);
    });

    test('connect throws StateError after dispose', () async {
      final service = BackendStreamService(
        channelFactory: (_) => _FakeWebSocketChannel(),
      );
      await service.dispose();

      expect(service.connect, throwsStateError);
    });
  });
}

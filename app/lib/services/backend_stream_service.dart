import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'api_config.dart';

typedef WebSocketChannelFactory = WebSocketChannel Function(Uri uri);

enum BackendConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

class BackendStreamService {
  static String get defaultBaseUrl => ApiConfig.wsBaseUrl;
  static const String defaultPath = ApiConfig.wsPath;
  BackendStreamService({
    String? baseUrl,
    String path = defaultPath,
    this.initialReconnectDelay = const Duration(seconds: 1),
    this.maxReconnectDelay = const Duration(seconds: 30),
    this.backoffMultiplier = 2.0,
    WebSocketChannelFactory? channelFactory,
  }) : assert(
         initialReconnectDelay > Duration.zero,
         'initialReconnectDelay must be greater than zero',
       ),
       assert(
         maxReconnectDelay >= initialReconnectDelay,
         'maxReconnectDelay must be >= initialReconnectDelay',
       ),
       assert(
         backoffMultiplier >= 1.0,
         'backoffMultiplier must be >= 1.0',
       ),
       uri = _buildUri(baseUrl ?? defaultBaseUrl, path),
       _channelFactory = channelFactory ?? WebSocketChannel.connect;

  final Uri uri;

  final Duration initialReconnectDelay;

  final Duration maxReconnectDelay;

  final double backoffMultiplier;

  final WebSocketChannelFactory _channelFactory;

  final StreamController<Map<String, dynamic>> _eventController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<BackendConnectionState> _stateController =
      StreamController<BackendConnectionState>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;

  BackendConnectionState _connectionState = BackendConnectionState.disconnected;
  int _reconnectAttempt = 0;
  int _connectionAttemptId = 0;
  bool _manuallyDisconnected = false;
  bool _disposed = false;
  Stream<Map<String, dynamic>> get events => _eventController.stream;
  Stream<BackendConnectionState> get connectionStateStream => _stateController.stream;  
  BackendConnectionState get connectionState => _connectionState;
  bool get isConnected => _connectionState == BackendConnectionState.connected;
  int get reconnectAttempt => _reconnectAttempt;

  Future<void> connect() async {
    _ensureNotDisposed();

    if (!_manuallyDisconnected &&
        (_connectionState == BackendConnectionState.connected ||
            _connectionState == BackendConnectionState.connecting)) {
      return;
    }

    _manuallyDisconnected = false;
    _cancelReconnectTimer();
    await _openConnection(isReconnect: false);
  }

  Future<void> disconnect() async {
    if (_disposed) return;

    _manuallyDisconnected = true;
    _connectionAttemptId++;
    _cancelReconnectTimer();
    _reconnectAttempt = 0;
    await _teardownChannel();
    _setState(BackendConnectionState.disconnected);
  }

  Future<void> dispose() async {
    if (_disposed) return;

    await disconnect();
    _disposed = true;
    await _eventController.close();
    await _stateController.close();
  }

  Future<void> _openConnection({required bool isReconnect}) async {
    final attemptId = ++_connectionAttemptId;
    await _teardownChannel();

    if (_disposed || _manuallyDisconnected || attemptId != _connectionAttemptId) {
      return;
    }

    _setState(
      isReconnect
          ? BackendConnectionState.reconnecting
          : BackendConnectionState.connecting,
    );

    final WebSocketChannel channel;
    try {
      channel = _channelFactory(uri);
    } catch (error) {
      debugPrint('BackendStreamService: failed to create WebSocket ($error)');
      _scheduleReconnect(attemptId);
      return;
    }

    _channel = channel;
    _subscription = channel.stream.listen(
      _handleMessage,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('BackendStreamService: stream error ($error)');
        _handleConnectionLost(attemptId);
      },
      onDone: () {
        debugPrint('BackendStreamService: connection closed');
        _handleConnectionLost(attemptId);
      },
      cancelOnError: true,
    );

    try {
      await channel.ready;
    } catch (error) {
      debugPrint('BackendStreamService: handshake failed ($error)');
      _handleConnectionLost(attemptId);
      return;
    }

    if (_disposed || _manuallyDisconnected || attemptId != _connectionAttemptId) {
      return;
    }

    _reconnectAttempt = 0;
    _setState(BackendConnectionState.connected);
  }

  void _handleMessage(dynamic message) {
    if (_disposed || _eventController.isClosed) return;

    final String rawJson;
    if (message is String) {
      rawJson = message;
    } else if (message is List<int>) {
      try {
        rawJson = utf8.decode(message);
      } on FormatException catch (error) {
        debugPrint('BackendStreamService: invalid UTF-8 payload ($error)');
        return;
      }
    } else {
      debugPrint(
        'BackendStreamService: ignoring unsupported payload type '
        '(${message.runtimeType})',
      );
      return;
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (error) {
      debugPrint('BackendStreamService: invalid JSON payload ($error)');
      return;
    }

    if (decoded is Map<String, dynamic>) {
      _eventController.add(decoded);
    } else if (decoded is Map) {
      _eventController.add(Map<String, dynamic>.from(decoded));
    } else {
      debugPrint(
        'BackendStreamService: ignoring non-object JSON payload '
        '(${decoded.runtimeType})',
      );
    }
  }

  void _handleConnectionLost(int attemptId) {
    if (_disposed || _manuallyDisconnected || attemptId != _connectionAttemptId) {
      return;
    }

    _connectionAttemptId++;
    unawaited(
      _teardownChannel().catchError((Object error, StackTrace stackTrace) {
        debugPrint(
          'BackendStreamService: teardown failed after disconnect ($error)',
        );
      }),
    );
    _scheduleReconnect(_connectionAttemptId);
  }

  void _scheduleReconnect(int attemptId) {
    if (_disposed || _manuallyDisconnected || attemptId != _connectionAttemptId) {
      return;
    }

    _cancelReconnectTimer();

    final delay = _nextReconnectDelay();
    _reconnectAttempt++;
    _setState(BackendConnectionState.reconnecting);
    debugPrint(
      'BackendStreamService: reconnecting in ${delay.inMilliseconds}ms '
      '(attempt $_reconnectAttempt)',
    );

    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      if (_disposed || _manuallyDisconnected || attemptId != _connectionAttemptId) {
        return;
      }
      unawaited(_openConnection(isReconnect: true));
    });
  }

  Duration _nextReconnectDelay() {
    final maxMs = maxReconnectDelay.inMilliseconds;
    final factor = math.pow(backoffMultiplier, _reconnectAttempt).toDouble();
    if (!factor.isFinite) {
      return maxReconnectDelay;
    }
    final delayMs = (initialReconnectDelay.inMilliseconds * factor).round();
    if (delayMs >= maxMs) {
      return maxReconnectDelay;
    }
    return Duration(milliseconds: delayMs);
  }

  Future<void> _teardownChannel() async {
    final subscription = _subscription;
    final channel = _channel;
    _subscription = null;
    _channel = null;

    await subscription?.cancel();
    if (channel != null) {
      try {
        await channel.sink.close();
      } catch (error, stackTrace) {
        debugPrint(
          'BackendStreamService: error closing WebSocket sink ($error)\n'
          '$stackTrace',
        );
        rethrow;
      }
    }
  }

  void _cancelReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _setState(BackendConnectionState nextState) {
    if (_disposed || _stateController.isClosed || _connectionState == nextState) {
      return;
    }
    _connectionState = nextState;
    _stateController.add(nextState);
  }

  void _ensureNotDisposed() {
    if (_disposed) {
      throw StateError('BackendStreamService has been disposed.');
    }
  }

  static Uri _buildUri(String baseUrl, String path) {
    final trimmedBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final trimmedPath = path.trim();
    final combined = trimmedPath.isEmpty
        ? trimmedBase
        : '$trimmedBase${trimmedPath.startsWith('/') ? trimmedPath : '/$trimmedPath'}';

    final parsed = Uri.parse(combined);
    if (parsed.scheme != 'ws' && parsed.scheme != 'wss') {
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'WebSocket URL scheme must be ws or wss.',
      );
    }
    return parsed;
  }
}

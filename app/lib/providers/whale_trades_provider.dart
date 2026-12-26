import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/whale_trade.dart';
import '../services/backend_stream_service.dart';
import '../widgets/async_state_view.dart';

class WhaleTradesProvider extends ChangeNotifier {
  WhaleTradesProvider({
    this._streamService,
    this.maxTrades = 100,
  });

  final int maxTrades;

  final BackendStreamService? _streamService;
  final List<WhaleTrade> _trades = [];
  final Set<String> _seenIds = {};

  StreamSubscription<Map<String, dynamic>>? _eventsSubscription;
  StreamSubscription<BackendConnectionState>? _stateSubscription;

  BackendConnectionState _connectionState = BackendConnectionState.disconnected;
  String? _errorMessage;
  bool _started = false;
  bool _disposed = false;

  List<WhaleTrade> get trades => List.unmodifiable(_trades);

  BackendConnectionState get connectionState => _connectionState;

  String? get errorMessage => _errorMessage;

  ViewStatus get status {
    if (_trades.isNotEmpty) {
      return ViewStatus.content;
    }
    return switch (_connectionState) {
      BackendConnectionState.connecting => ViewStatus.loading,
      BackendConnectionState.reconnecting => ViewStatus.error,
      BackendConnectionState.disconnected =>
        _errorMessage != null ? ViewStatus.error : ViewStatus.empty,
      BackendConnectionState.connected => ViewStatus.empty,
    };
  }

  void start() {
    final service = _streamService;
    if (_started || _disposed || service == null) return;
    _started = true;

    _connectionState = service.connectionState;
    _eventsSubscription = service.events.listen(
      handleEvent,
      onError: (Object error) {
        _errorMessage = 'Stream error: $error';
        _notifySafely();
      },
    );
    _stateSubscription = service.connectionStateStream.listen(
      _handleConnectionState,
    );

    unawaited(service.connect());
    _notifySafely();
  }

  Future<void> retry() async {
    final service = _streamService;
    if (_disposed || service == null) return;

    _errorMessage = null;
    if (!_started) {
      start();
      return;
    }

    await service.connect();
    _notifySafely();
  }

  void handleEvent(Map<String, dynamic> event) {
    if (_disposed) return;

    final trade = WhaleTrade.tryFromEvent(event);
    if (trade == null) return;
    if (!_seenIds.add(trade.id)) return;

    _trades.insert(0, trade);
    if (_trades.length > maxTrades) {
      final removed = _trades.removeLast();
      _seenIds.remove(removed.id);
    }
    _errorMessage = null;
    _notifySafely();
  }

  void _handleConnectionState(BackendConnectionState nextState) {
    if (_disposed) return;
    _connectionState = nextState;
    if (nextState == BackendConnectionState.connected) {
      _errorMessage = null;
    } else if (nextState == BackendConnectionState.reconnecting &&
        _trades.isEmpty) {
      _errorMessage = 'Lost connection to the backend WebSocket. Reconnecting...';
    }
    _notifySafely();
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_eventsSubscription?.cancel());
    unawaited(_stateSubscription?.cancel());
    super.dispose();
  }
}

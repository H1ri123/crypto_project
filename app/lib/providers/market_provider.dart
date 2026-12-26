import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/market_ticker.dart';
import '../services/backend_stream_service.dart';
import '../services/ticker_api_service.dart';
import '../widgets/async_state_view.dart';

class MarketProvider extends ChangeNotifier {
  MarketProvider({
    this._streamService,
    this._tickerApiService,
    this.maxPairs = 30,
  });

  final int maxPairs;

  final BackendStreamService? _streamService;
  final TickerApiService? _tickerApiService;
  final Map<String, MarketTicker> _tickersBySymbol = {};
  final List<String> _insertionOrder = [];

  StreamSubscription<Map<String, dynamic>>? _eventsSubscription;
  StreamSubscription<BackendConnectionState>? _stateSubscription;

  BackendConnectionState _connectionState = BackendConnectionState.disconnected;
  String? _errorMessage;
  bool _isLoadingRest = false;
  bool _started = false;
  bool _disposed = false;

  BackendConnectionState get connectionState => _connectionState;

  String? get errorMessage => _errorMessage;

  List<MarketTicker> get tickers {
    final items = _tickersBySymbol.values.toList(growable: false);
    final hasVolume = items.any((item) => item.quoteVolume24h != null);
    if (hasVolume) {
      items.sort((a, b) {
        final volCompare =
            (b.quoteVolume24h ?? -1).compareTo(a.quoteVolume24h ?? -1);
        if (volCompare != 0) return volCompare;
        return a.symbol.compareTo(b.symbol);
      });
    } else {
      final orderMap = {
        for (var i = 0; i < _insertionOrder.length; i++) _insertionOrder[i]: i,
      };
      items.sort(
        (a, b) => (orderMap[a.symbol] ?? 0).compareTo(orderMap[b.symbol] ?? 0),
      );
    }
    if (items.length <= maxPairs) {
      return items;
    }
    return items.sublist(0, maxPairs);
  }

  ViewStatus get status {
    if (_tickersBySymbol.isNotEmpty) {
      return ViewStatus.content;
    }
    if (_isLoadingRest) {
      return ViewStatus.loading;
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
    if (_started || _disposed) return;
    _started = true;

    final service = _streamService;
    if (service != null) {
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
    }

    if (_tickerApiService != null) {
      unawaited(_fetchInitialTickers());
    }

    _notifySafely();
  }

  Future<void> retry() async {
    if (_disposed) return;

    _errorMessage = null;
    if (!_started) {
      start();
      return;
    }

    final futures = <Future<void>>[];
    if (_tickerApiService != null) {
      futures.add(_fetchInitialTickers());
    }
    if (_streamService != null) {
      futures.add(_streamService.connect());
    }
    await Future.wait(futures);
    _notifySafely();
  }

  Future<void> _fetchInitialTickers() async {
    final api = _tickerApiService;
    if (api == null || _disposed) return;

    _isLoadingRest = true;
    _notifySafely();

    try {
      final fetched = await api.fetchTickers();
      if (_disposed) return;

      var changed = false;
      for (final ticker in fetched) {
        if (_upsertTicker(ticker)) {
          changed = true;
        }
      }
      if (changed) {
        _errorMessage = null;
      }
    } on TickerApiException catch (error) {
      if (_disposed) return;
      if (_tickersBySymbol.isEmpty) {
        _errorMessage = error.message;
      }
    } catch (error) {
      if (_disposed) return;
      if (_tickersBySymbol.isEmpty) {
        _errorMessage = 'Failed to fetch markets: $error';
      }
    } finally {
      _isLoadingRest = false;
      _notifySafely();
    }
  }

  void handleEvent(Map<String, dynamic> event) {
    if (_disposed) return;

    final rawType = event['type'] ?? event['event'];
    if (rawType is String) {
      final eventType = rawType.trim().toLowerCase();
      if (eventType == 'whale_trade') {
        return;
      }
    }

    final batch =
        event['data'] ?? event['tickers'] ?? event['markets'] ?? event['pairs'];
    var changed = false;

    if (batch is List) {
      for (final item in batch) {
        if (item is Map) {
          final map = item is Map<String, dynamic>
              ? item
              : Map<String, dynamic>.from(item);
          if (_upsertTickerFromJson(map)) {
            changed = true;
          }
        }
      }
    } else if (batch is Map) {
      final map = batch is Map<String, dynamic>
          ? batch
          : Map<String, dynamic>.from(batch);
      changed = _upsertTickerFromJson(map);
    } else {
      changed = _upsertTickerFromJson(event);
    }

    if (changed) {
      _errorMessage = null;
      _notifySafely();
    }
  }

  bool _upsertTickerFromJson(Map<String, dynamic> json) {
    final parsed = MarketTicker.tryFromJson(json);
    if (parsed == null) return false;
    return _upsertTicker(parsed);
  }

  bool _upsertTicker(MarketTicker parsed) {
    if (!parsed.isUsdtPair) {
      return false;
    }

    final existing = _tickersBySymbol[parsed.symbol];
    if (existing == null) {
      _insertionOrder.add(parsed.symbol);
      _tickersBySymbol[parsed.symbol] = parsed;
    } else {
      _tickersBySymbol[parsed.symbol] = parsed.copyWith(
        previousPrice: existing.price != parsed.price
            ? existing.price
            : existing.previousPrice,
        quoteVolume24h: parsed.quoteVolume24h ?? existing.quoteVolume24h,
        openPrice: parsed.openPrice ?? existing.openPrice,
        highPrice: parsed.highPrice ?? existing.highPrice,
        lowPrice: parsed.lowPrice ?? existing.lowPrice,
        priceChange: parsed.priceChange ?? existing.priceChange,
        baseVolume: parsed.baseVolume ?? existing.baseVolume,
        eventTime: parsed.eventTime ?? existing.eventTime,
      );
    }
    return true;
  }

  void _handleConnectionState(BackendConnectionState nextState) {
    if (_disposed) return;
    _connectionState = nextState;
    if (nextState == BackendConnectionState.connected) {
      _errorMessage = null;
    } else if (nextState == BackendConnectionState.reconnecting &&
        _tickersBySymbol.isEmpty) {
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

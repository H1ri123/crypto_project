import 'market_ticker.dart';

enum TradeSide { buy, sell }

class WhaleTrade {
  const WhaleTrade({
    required this.id,
    required this.symbol,
    required this.side,
    required this.usdValue,
    required this.timestamp,
    this.price,
    this.quantity,
  });

  static const double minUsdValue = 100000.0;

  static const Set<String> trackedBaseAssets = {'BTC', 'ETH', 'SOL'};

  final String id;

  final String symbol;
  final TradeSide side;

  final double usdValue;
  final DateTime timestamp;
  final double? price;
  final double? quantity;

  bool get isBuy => side == TradeSide.buy;

  String get baseAsset => symbol.contains('/') ? symbol.split('/').first : symbol;

  String get formattedUsdValue {
    final rounded = usdValue.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < rounded.length; i++) {
      final remaining = rounded.length - i;
      buffer.write(rounded[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(',');
      }
    }
    return '\$$buffer';
  }

  String get formattedLocalTime {
    final local = timestamp.toLocal();
    return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}:${_twoDigits(local.second)}';
  }

  static WhaleTrade? tryFromEvent(Map<String, dynamic> event) {
    final eventType = event['type'] ?? event['event'];
    if (eventType is! String ||
        eventType.trim().toLowerCase() != 'whale_trade') {
      return null;
    }

    final nested = event['data'];
    final payload = nested is Map
        ? (nested is Map<String, dynamic>
              ? nested
              : Map<String, dynamic>.from(nested))
        : event;

    final rawSymbol = payload['symbol'] ?? payload['pair'] ?? payload['s'];
    if (rawSymbol is! String || rawSymbol.trim().isEmpty) {
      return null;
    }
    final symbol = MarketTicker.normalizeSymbol(rawSymbol);
    final baseAsset = symbol.contains('/') ? symbol.split('/').first : symbol;
    if (!trackedBaseAssets.contains(baseAsset)) {
      return null;
    }

    final price = _parseDouble(payload['price'] ?? payload['p']);
    final quantity = _parseDouble(
      payload['quantity'] ?? payload['qty'] ?? payload['amount'] ?? payload['q'],
    );
    var usdValue = _parseDouble(
      payload['usdValue'] ??
          payload['usd_value'] ??
          payload['value_usd'] ??
          payload['value'] ??
          payload['notional'] ??
          payload['quote_qty'],
    );
    if (usdValue == null && price != null && quantity != null) {
      usdValue = price * quantity;
    }
    if (usdValue == null || !usdValue.isFinite || usdValue <= minUsdValue) {
      return null;
    }

    final side = _parseSide(payload);
    if (side == null) {
      return null;
    }

    final timestamp =
        _parseTimestamp(
          payload['tradeTime'] ??
              payload['trade_time'] ??
              payload['timestamp'] ??
              payload['time'] ??
              payload['ts'] ??
              payload['T'],
        ) ??
        DateTime.now();

    final rawId = payload['tradeId'] ?? payload['trade_id'] ?? payload['id'] ?? payload['t'];
    final id = rawId != null
        ? rawId.toString()
        : '${symbol}_${timestamp.microsecondsSinceEpoch}_${usdValue.round()}';

    return WhaleTrade(
      id: id,
      symbol: symbol,
      side: side,
      usdValue: usdValue,
      timestamp: timestamp,
      price: price,
      quantity: quantity,
    );
  }

  static TradeSide? _parseSide(Map<String, dynamic> payload) {
    final rawSide = payload['side'] ?? payload['direction'];
    if (rawSide is String) {
      switch (rawSide.trim().toUpperCase()) {
        case 'BUY':
          return TradeSide.buy;
        case 'SELL':
          return TradeSide.sell;
      }
    }

    final isBuyerMaker = payload['is_buyer_maker'] ?? payload['m'];
    if (isBuyerMaker is bool) {
      // Maker is buyer => taker aggressively sold.
      return isBuyerMaker ? TradeSide.sell : TradeSide.buy;
    }

    return null;
  }

  static double? _parseDouble(dynamic value) {
    if (value is num) {
      final parsed = value.toDouble();
      return parsed.isFinite ? parsed : null;
    }
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      return (parsed != null && parsed.isFinite) ? parsed : null;
    }
    return null;
  }

  static DateTime? _parseTimestamp(dynamic value) {
    if (value is num) {
      final raw = value.toInt();
      final ms = raw.abs() < 100000000000 ? raw * 1000 : raw;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    if (value is String) {
      final numeric = int.tryParse(value.trim());
      if (numeric != null) {
        final ms = numeric.abs() < 100000000000 ? numeric * 1000 : numeric;
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      }
      return DateTime.tryParse(value.trim());
    }
    return null;
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

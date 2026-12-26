class MarketTicker {
  const MarketTicker({
    required this.symbol,
    required this.price,
    required this.changePercent24h,
    this.openPrice,
    this.highPrice,
    this.lowPrice,
    this.priceChange,
    this.baseVolume,
    this.quoteVolume24h,
    this.eventTime,
    this.previousPrice,
  });

  final String symbol;

  final double price;

  final double changePercent24h;

  final double? openPrice;
  final double? highPrice;
  final double? lowPrice;
  final double? priceChange;
  final double? baseVolume;

  final double? quoteVolume24h;

  final DateTime? eventTime;

  final double? previousPrice;

  String get baseAsset => symbol.contains('/') ? symbol.split('/').first : symbol;

  String get quoteAsset => symbol.contains('/') ? symbol.split('/').last : '';

  bool get isUsdtPair => quoteAsset == 'USDT';

  String get formattedPrice {
    if (price >= 1000) {
      return '\$${_addThousandsSeparators(price.toStringAsFixed(2))}';
    }
    if (price >= 1) {
      return '\$${price.toStringAsFixed(2)}';
    }
    if (price >= 0.01) {
      return '\$${price.toStringAsFixed(4)}';
    }
    return '\$${price.toStringAsFixed(6)}';
  }

  String get formattedChangePercent {
    final sign = changePercent24h > 0 ? '+' : '';
    return '$sign${changePercent24h.toStringAsFixed(2)}%';
  }

  MarketTicker copyWith({
    String? symbol,
    double? price,
    double? changePercent24h,
    double? openPrice,
    double? highPrice,
    double? lowPrice,
    double? priceChange,
    double? baseVolume,
    double? quoteVolume24h,
    DateTime? eventTime,
    double? previousPrice,
  }) {
    return MarketTicker(
      symbol: symbol ?? this.symbol,
      price: price ?? this.price,
      changePercent24h: changePercent24h ?? this.changePercent24h,
      openPrice: openPrice ?? this.openPrice,
      highPrice: highPrice ?? this.highPrice,
      lowPrice: lowPrice ?? this.lowPrice,
      priceChange: priceChange ?? this.priceChange,
      baseVolume: baseVolume ?? this.baseVolume,
      quoteVolume24h: quoteVolume24h ?? this.quoteVolume24h,
      eventTime: eventTime ?? this.eventTime,
      previousPrice: previousPrice ?? this.previousPrice,
    );
  }

  static MarketTicker? tryFromJson(Map<String, dynamic> json) {
    final rawSymbol = json['symbol'] ?? json['pair'] ?? json['s'];
    if (rawSymbol is! String || rawSymbol.trim().isEmpty) {
      return null;
    }

    final price = _parseDouble(
      json['price'] ?? json['last_price'] ?? json['close'] ?? json['c'] ?? json['p'],
    );
    if (price == null || !price.isFinite || price < 0) {
      return null;
    }

    final changePercent =
        _parseDouble(
          json['priceChangePercent'] ??
              json['price_change_percent'] ??
              json['change_24h'] ??
              json['change_percent_24h'] ??
              json['changePercent24h'] ??
              json['P'],
        ) ??
        0.0;

    final quoteVolume = _parseDouble(
      json['quoteVolume'] ??
          json['quote_volume_24h'] ??
          json['quote_volume'] ??
          json['volume_24h'] ??
          json['q'],
    );

    final baseVolume = _parseDouble(json['volume'] ?? json['v']);
    final openPrice = _parseDouble(json['openPrice'] ?? json['open_price']);
    final highPrice = _parseDouble(json['highPrice'] ?? json['high_price']);
    final lowPrice = _parseDouble(json['lowPrice'] ?? json['low_price']);
    final priceChange = _parseDouble(json['priceChange'] ?? json['price_change']);
    final eventTime = _parseTimestamp(json['eventTime'] ?? json['event_time']);

    return MarketTicker(
      symbol: normalizeSymbol(rawSymbol),
      price: price,
      changePercent24h: changePercent.isFinite ? changePercent : 0.0,
      openPrice: openPrice,
      highPrice: highPrice,
      lowPrice: lowPrice,
      priceChange: priceChange,
      baseVolume: baseVolume,
      quoteVolume24h: (quoteVolume != null && quoteVolume.isFinite)
          ? quoteVolume
          : baseVolume,
      eventTime: eventTime,
    );
  }

  static String normalizeSymbol(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll('-', '/').replaceAll('_', '/');
    if (cleaned.contains('/')) {
      return cleaned;
    }
    if (cleaned.endsWith('USDT') && cleaned.length > 4) {
      return '${cleaned.substring(0, cleaned.length - 4)}/USDT';
    }
    return cleaned;
  }

  static String toApiSymbol(String raw) {
    return raw
        .trim()
        .toUpperCase()
        .replaceAll('/', '')
        .replaceAll('-', '')
        .replaceAll('_', '');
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

  static String _addThousandsSeparators(String fixed) {
    final parts = fixed.split('.');
    final whole = parts.first;
    final decimals = parts.length > 1 ? '.${parts[1]}' : '';
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      final remaining = whole.length - i;
      buffer.write(whole[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(',');
      }
    }
    return '$buffer$decimals';
  }
}

import 'dart:math' as math;

enum CandleTimeframe {
  m1('1m'),
  m15('15m'),
  h1('1h'),
  d1('1d');

  const CandleTimeframe(this.interval);
  final String interval;
}

class Candle {
  const Candle({
    required this.openTime,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    this.volume,
    this.closeTime,
    this.quoteVolume,
    this.trades,
  });

  final DateTime openTime;
  final double open;
  final double high;
  final double low;
  final double close;
  final double? volume;
  final DateTime? closeTime;
  final double? quoteVolume;
  final int? trades;

  bool get isBullish => close >= open;

  Candle applyLiveTick({
    required double price,
    double? tickHigh,
    double? tickLow,
  }) {
    final nextHigh = math.max(high, math.max(price, tickHigh ?? price));
    final nextLow = math.min(low, math.min(price, tickLow ?? price));
    return Candle(
      openTime: openTime,
      open: open,
      high: nextHigh,
      low: nextLow,
      close: price,
      volume: volume,
      closeTime: closeTime,
      quoteVolume: quoteVolume,
      trades: trades,
    );
  }

  static Candle? tryFromJson(dynamic json) {
    if (json is List && json.length >= 5) {
      final openTime = _parseTimestamp(json[0]);
      final open = _parseDouble(json[1]);
      final high = _parseDouble(json[2]);
      final low = _parseDouble(json[3]);
      final close = _parseDouble(json[4]);
      final volume = json.length >= 6 ? _parseDouble(json[5]) : null;
      if (openTime == null ||
          open == null ||
          high == null ||
          low == null ||
          close == null) {
        return null;
      }
      return Candle(
        openTime: openTime,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: volume,
      );
    }

    if (json is Map) {
      final map = json is Map<String, dynamic>
          ? json
          : Map<String, dynamic>.from(json);
      final openTime = _parseTimestamp(
        map['openTime'] ?? map['open_time'] ?? map['timestamp'] ?? map['time'] ?? map['t'],
      );
      final open = _parseDouble(map['open'] ?? map['o']);
      final high = _parseDouble(map['high'] ?? map['h']);
      final low = _parseDouble(map['low'] ?? map['l']);
      final close = _parseDouble(map['close'] ?? map['c']);
      final volume = _parseDouble(map['volume'] ?? map['v']);
      final closeTime = _parseTimestamp(map['closeTime'] ?? map['close_time']);
      final quoteVolume = _parseDouble(map['quoteVolume'] ?? map['quote_volume']);
      final trades = _parseInt(map['trades']);
      if (openTime == null ||
          open == null ||
          high == null ||
          low == null ||
          close == null) {
        return null;
      }
      return Candle(
        openTime: openTime,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: volume,
        closeTime: closeTime,
        quoteVolume: quoteVolume,
        trades: trades,
      );
    }

    return null;
  }

  static String formatPrice(double value) {
    if (value >= 1000) return value.toStringAsFixed(2);
    if (value >= 1) return value.toStringAsFixed(2);
    if (value >= 0.01) return value.toStringAsFixed(4);
    return value.toStringAsFixed(6);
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

  static int? _parseInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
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
}

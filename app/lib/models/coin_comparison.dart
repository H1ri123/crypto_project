import 'market_ticker.dart';

class ComparisonPoint {
  const ComparisonPoint({
    required this.time,
    required this.price,
    required this.percentChange,
  });

  final DateTime time;
  final double price;
  final double percentChange;

  static ComparisonPoint? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final map = json is Map<String, dynamic>
        ? json
        : Map<String, dynamic>.from(json);
    final time = _parseTimestamp(map['time']);
    final price = _parseDouble(map['price']);
    final percentChange = _parseDouble(map['percentChange']);
    if (time == null || price == null || percentChange == null) {
      return null;
    }
    return ComparisonPoint(
      time: time,
      price: price,
      percentChange: percentChange,
    );
  }
}

class CoinComparisonSeries {
  const CoinComparisonSeries({
    required this.symbol,
    required this.startPrice,
    required this.finalPrice,
    required this.finalPercent,
    required this.points,
  });

  final String symbol;
  final double startPrice;
  final double finalPrice;
  final double finalPercent;
  final List<ComparisonPoint> points;

  static CoinComparisonSeries? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final map = json is Map<String, dynamic>
        ? json
        : Map<String, dynamic>.from(json);
    final rawSymbol = map['symbol'];
    if (rawSymbol is! String || rawSymbol.trim().isEmpty) {
      return null;
    }

    final rawPoints = map['points'];
    final points = <ComparisonPoint>[];
    if (rawPoints is List) {
      for (final item in rawPoints) {
        final parsed = ComparisonPoint.tryFromJson(item);
        if (parsed != null) {
          points.add(parsed);
        }
      }
    }

    final startPrice =
        _parseDouble(map['startPrice']) ??
        (points.isNotEmpty ? points.first.price : 0.0);
    final finalPrice =
        _parseDouble(map['finalPrice']) ??
        (points.isNotEmpty ? points.last.price : 0.0);
    final finalPercent =
        _parseDouble(map['finalPercent']) ??
        (points.isNotEmpty ? points.last.percentChange : 0.0);

    return CoinComparisonSeries(
      symbol: MarketTicker.normalizeSymbol(rawSymbol),
      startPrice: startPrice,
      finalPrice: finalPrice,
      finalPercent: finalPercent,
      points: points,
    );
  }
}

class CoinComparisonResult {
  const CoinComparisonResult({
    required this.interval,
    required this.limit,
    required this.cached,
    required this.coin1,
    required this.coin2,
  });

  final String interval;
  final int limit;
  final bool cached;
  final CoinComparisonSeries coin1;
  final CoinComparisonSeries coin2;

  bool get isEmpty => coin1.points.isEmpty && coin2.points.isEmpty;

  static CoinComparisonResult? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final map = json is Map<String, dynamic>
        ? json
        : Map<String, dynamic>.from(json);
    final coin1 = CoinComparisonSeries.tryFromJson(map['coin1']);
    final coin2 = CoinComparisonSeries.tryFromJson(map['coin2']);
    if (coin1 == null || coin2 == null) {
      return null;
    }

    final rawInterval = map['interval'];
    final rawLimit = map['limit'];
    return CoinComparisonResult(
      interval: rawInterval is String ? rawInterval : '1h',
      limit: rawLimit is num ? rawLimit.toInt() : 168,
      cached: map['cached'] == true,
      coin1: coin1,
      coin2: coin2,
    );
  }
}

double? _parseDouble(dynamic value) {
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

DateTime? _parseTimestamp(dynamic value) {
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

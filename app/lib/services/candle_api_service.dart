import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/candle.dart';
import '../models/market_ticker.dart';
import 'api_config.dart';

class CandleApiException implements Exception {
  const CandleApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CandleApiService {
  CandleApiService({
    String? baseUrl,
    this.candlesPath = defaultCandlesPath,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : baseUrl = (baseUrl ?? ApiConfig.httpBaseUrl)
           .trim()
           .replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const String defaultCandlesPath = String.fromEnvironment(
    'BACKEND_CANDLES_PATH',
    defaultValue: ApiConfig.candlesPath,
  );

  final String baseUrl;
  final String candlesPath;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  Uri buildCandlesUri({
    required String symbol,
    required CandleTimeframe timeframe,
    int limit = ApiConfig.defaultCandleLimit,
  }) {
    final normalizedSymbol = MarketTicker.toApiSymbol(symbol);
    final clampedLimit = limit.clamp(1, 1000);
    final prefix = candlesPath.trim().replaceAll(RegExp(r'/+$'), '');
    final normalizedPrefix = prefix.isEmpty
        ? ''
        : (prefix.startsWith('/') ? prefix : '/$prefix');

    return Uri.parse(
      '$baseUrl$normalizedPrefix/${Uri.encodeComponent(normalizedSymbol)}',
    ).replace(
      queryParameters: {
        'interval': timeframe.interval,
        'limit': clampedLimit.toString(),
      },
    );
  }

  Future<List<Candle>> fetchCandles({
    required String symbol,
    required CandleTimeframe timeframe,
    int limit = ApiConfig.defaultCandleLimit,
  }) async {
    final uri = buildCandlesUri(
      symbol: symbol,
      timeframe: timeframe,
      limit: limit,
    );
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } on TimeoutException {
      throw const CandleApiException('Request timed out while loading candles.');
    } catch (error) {
      throw CandleApiException('Unable to reach backend: $error');
    }

    if (response.statusCode != 200) {
      throw CandleApiException(
        'Backend returned HTTP ${response.statusCode} for $symbol (${timeframe.interval}).',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const CandleApiException(
        'Received invalid JSON from the candles endpoint.',
      );
    }

    final rawList = _extractCandleList(decoded);
    if (rawList == null) {
      throw const CandleApiException(
        'Unexpected candle payload format from backend.',
      );
    }

    final candles = <Candle>[];
    for (final item in rawList) {
      final parsed = Candle.tryFromJson(item);
      if (parsed != null) {
        candles.add(parsed);
      }
    }

    candles.sort((a, b) => a.openTime.compareTo(b.openTime));
    return candles;
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  static List<dynamic>? _extractCandleList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final list = decoded['candles'] ?? decoded['klines'] ?? decoded['data'];
      if (list is List) return list;
    }
    return null;
  }
}

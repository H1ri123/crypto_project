import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/candle.dart';
import '../models/coin_comparison.dart';
import '../models/market_ticker.dart';
import 'api_config.dart';

class CompareApiException implements Exception {
  const CompareApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CompareApiService {
  CompareApiService({
    String? baseUrl,
    this.comparePath = ApiConfig.comparePath,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : baseUrl = (baseUrl ?? ApiConfig.httpBaseUrl)
           .trim()
           .replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  final String baseUrl;
  final String comparePath;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  Uri buildCompareUri({
    required String symbol1,
    required String symbol2,
    CandleTimeframe timeframe = CandleTimeframe.h1,
    int limit = ApiConfig.defaultCompareLimit,
  }) {
    final trimmed = comparePath.trim().replaceAll(RegExp(r'/+$'), '');
    final normalizedPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return Uri.parse('$baseUrl$normalizedPath').replace(
      queryParameters: {
        'symbol1': MarketTicker.toApiSymbol(symbol1),
        'symbol2': MarketTicker.toApiSymbol(symbol2),
        'interval': timeframe.interval,
        'limit': limit.clamp(1, 1000).toString(),
      },
    );
  }

  Future<CoinComparisonResult> fetchComparison({
    required String symbol1,
    required String symbol2,
    CandleTimeframe timeframe = CandleTimeframe.h1,
    int limit = ApiConfig.defaultCompareLimit,
  }) async {
    final uri = buildCompareUri(
      symbol1: symbol1,
      symbol2: symbol2,
      timeframe: timeframe,
      limit: limit,
    );

    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } on TimeoutException {
      throw const CompareApiException(
        'Request timed out while comparing pairs.',
      );
    } catch (error) {
      throw CompareApiException('Unable to reach backend: $error');
    }

    if (response.statusCode != 200) {
      throw CompareApiException(
        'Backend returned HTTP ${response.statusCode} for ${uri.path}.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const CompareApiException(
        'Received invalid JSON from the compare endpoint.',
      );
    }

    final result = CoinComparisonResult.tryFromJson(decoded);
    if (result == null) {
      throw const CompareApiException(
        'Unexpected compare payload format from backend.',
      );
    }
    return result;
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

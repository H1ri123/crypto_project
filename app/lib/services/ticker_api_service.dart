import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/market_ticker.dart';
import 'api_config.dart';

class TickerApiException implements Exception {
  const TickerApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TickerApiService {
  TickerApiService({
    String? baseUrl,
    this.tickersPath = ApiConfig.tickersPath,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : baseUrl = (baseUrl ?? ApiConfig.httpBaseUrl)
           .trim()
           .replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  final String baseUrl;
  final String tickersPath;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  Uri buildTickersUri() {
    final trimmed = tickersPath.trim();
    final normalizedPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return Uri.parse('$baseUrl$normalizedPath');
  }

  Future<List<MarketTicker>> fetchTickers() async {
    final uri = buildTickersUri();
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } on TimeoutException {
      throw const TickerApiException('Request timed out while loading markets.');
    } catch (error) {
      throw TickerApiException('Unable to reach backend: $error');
    }

    if (response.statusCode != 200) {
      throw TickerApiException(
        'Backend returned HTTP ${response.statusCode} for ${uri.path}.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const TickerApiException(
        'Received invalid JSON from the tickers endpoint.',
      );
    }

    final rawList = decoded is List
        ? decoded
        : (decoded is Map ? decoded['tickers'] ?? decoded['data'] : null);
    if (rawList is! List) {
      throw const TickerApiException(
        'Unexpected tickers payload format from backend.',
      );
    }

    final tickers = <MarketTicker>[];
    for (final item in rawList) {
      if (item is Map) {
        final map = item is Map<String, dynamic>
            ? item
            : Map<String, dynamic>.from(item);
        final parsed = MarketTicker.tryFromJson(map);
        if (parsed != null && parsed.isUsdtPair) {
          tickers.add(parsed);
        }
      }
    }
    return tickers;
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

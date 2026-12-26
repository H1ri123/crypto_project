import 'package:flutter/foundation.dart';

abstract final class ApiConfig {
  static const String _httpOverride = String.fromEnvironment(
    'BACKEND_HTTP_BASE_URL',
  );
  static const String _wsOverride = String.fromEnvironment(
    'BACKEND_WS_BASE_URL',
  );

  static const String defaultDeviceHost = '10.71.14.228:8000';

  static bool get _usesLanHost =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String get httpBaseUrl {
    if (_httpOverride.trim().isNotEmpty) {
      return _trimTrailingSlashes(_httpOverride);
    }
    return _usesLanHost
        ? 'http://$defaultDeviceHost'
        : 'http://127.0.0.1:8000';
  }
  static String get wsBaseUrl {
    if (_wsOverride.trim().isNotEmpty) {
      return _trimTrailingSlashes(_wsOverride);
    }
    return _usesLanHost
        ? 'ws://$defaultDeviceHost'
        : 'ws://127.0.0.1:8000';
  }

  static const String healthPath = '/';
  static const String secretPath = '/secret';
  static const String tickersPath = '/api/tickers';
  static const String candlesPath = '/api/candles';
  static const String comparePath = '/api/compare';
  static const String wsPath = '/ws';
  static const int defaultCandleLimit = 100;
  static const int defaultCompareLimit = 168;

  static String _trimTrailingSlashes(String value) =>
      value.trim().replaceAll(RegExp(r'/+$'), '');
}

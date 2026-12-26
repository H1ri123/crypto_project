import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/backend_health.dart';
import 'api_config.dart';

class SecretApiException implements Exception {
  const SecretApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SecretApiService {
  SecretApiService({
    String? baseUrl,
    this.secretPath = defaultSecretPath,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : baseUrl = (baseUrl ?? ApiConfig.httpBaseUrl)
           .trim()
           .replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  static const String defaultSecretPath = String.fromEnvironment(
    'BACKEND_SECRET_PATH',
    defaultValue: ApiConfig.secretPath,
  );

  final String baseUrl;
  final String secretPath;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  Uri buildSecretUri() {
    final trimmed = secretPath.trim();
    if (trimmed.isEmpty || trimmed == '/') {
      return Uri.parse('$baseUrl/');
    }
    final normalizedPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return Uri.parse('$baseUrl$normalizedPath');
  }

  Future<dynamic> fetchSecretData() async {
    final uri = buildSecretUri();
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } on TimeoutException {
      throw const SecretApiException('Request timed out while loading backend status.');
    } catch (error) {
      throw SecretApiException('Unable to reach backend: $error');
    }

    if (response.statusCode != 200) {
      throw SecretApiException(
        'Backend returned HTTP ${response.statusCode} for ${uri.path.isEmpty ? '/' : uri.path}.',
      );
    }

    if (response.body.trim().isEmpty) {
      return null;
    }

    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const SecretApiException(
        'Received invalid JSON from the backend endpoint.',
      );
    }
  }

  Future<BackendHealth?> fetchHealth() async {
    final decoded = await fetchSecretData();
    return BackendHealth.tryFromJson(decoded);
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

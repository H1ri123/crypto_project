import 'dart:async';
import 'dart:convert';

import 'package:cryptodits/screens/secret_feature_screen.dart';
import 'package:cryptodits/services/secret_api_service.dart';
import 'package:cryptodits/widgets/async_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(body: child),
  );
}

void main() {
  group('SecretApiService', () {
    test('builds default /secret endpoint URI', () {
      final api = SecretApiService(baseUrl: 'http://10.71.14.228:8000');
      expect(api.buildSecretUri().toString(), 'http://10.71.14.228:8000/secret');
    });

    test('decodes health check response via fetchHealth', () async {
      final okClient = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'status': 'ok',
            'cachedPairs': 30,
            'wsConnected': true,
            'connectedClients': 2,
          }),
          200,
        );
      });
      final health = await SecretApiService(client: okClient).fetchHealth();
      expect(health, isNotNull);
      expect(health!.isHealthy, isTrue);
      expect(health.cachedPairs, 30);
      expect(health.wsConnected, isTrue);
      expect(health.connectedClients, 2);
    });

    test('decodes JSON response, handles empty body, and throws on error', () async {
      final okClient = MockClient((_) async {
        return http.Response(jsonEncode({'status': 'ok', 'score': 74}), 200);
      });
      final data = await SecretApiService(client: okClient).fetchSecretData();
      expect(data, {'status': 'ok', 'score': 74});

      final emptyClient = MockClient((_) async => http.Response('   ', 200));
      expect(
        await SecretApiService(client: emptyClient).fetchSecretData(),
        isNull,
      );

      final failClient = MockClient((_) async => http.Response('nope', 500));
      expect(
        () => SecretApiService(client: failClient).fetchSecretData(),
        throwsA(isA<SecretApiException>()),
      );
    });
  });

  group('SecretFeatureScreen', () {
    testWidgets('shows loading shimmer then decoded JSON map fields', (
      WidgetTester tester,
    ) async {
      final completer = Completer<http.Response>();
      final api = SecretApiService(
        client: MockClient((_) => completer.future),
      );

      await tester.pumpWidget(
        _wrap(SecretFeatureScreen(secretApiService: api)),
      );
      await tester.pump();
      expect(find.byType(ShimmerBox), findsWidgets);

      completer.complete(
        http.Response(
          jsonEncode({
            'signal_name': 'Alpha Divergence',
            'active': true,
            'confidence': 87.5,
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Compare Coins'), findsOneWidget);
      expect(find.text('Open Compare'), findsOneWidget);
      expect(find.text('Feature Brief'), findsOneWidget);
      expect(find.text('Signal Name'), findsOneWidget);
      expect(find.text('Alpha Divergence'), findsOneWidget);
      expect(find.text('Yes'), findsOneWidget);
      expect(find.text('87.5'), findsOneWidget);
    });

    testWidgets('renders list responses cleanly', (WidgetTester tester) async {
      final api = SecretApiService(
        client: MockClient(
          (_) async => http.Response(jsonEncode(['BTC', 'ETH', 'SOL']), 200),
        ),
      );

      await tester.pumpWidget(
        _wrap(SecretFeatureScreen(secretApiService: api)),
      );
      await tester.pumpAndSettle();

      expect(find.text('BTC'), findsOneWidget);
      expect(find.text('ETH'), findsOneWidget);
      expect(find.text('SOL'), findsOneWidget);
    });

    testWidgets('shows error with Retry and transitions to empty state', (
      WidgetTester tester,
    ) async {
      var calls = 0;
      final api = SecretApiService(
        client: MockClient((_) async {
          calls++;
          if (calls == 1) {
            return http.Response('fail', 503);
          }
          return http.Response(jsonEncode({}), 200);
        }),
      );

      await tester.pumpWidget(
        _wrap(SecretFeatureScreen(secretApiService: api)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Secret Feature Unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('No Secret Data'), findsOneWidget);
      expect(calls, 2);
    });

    testWidgets('formats live feature instruction text as spaced bullet points', (
      WidgetTester tester,
    ) async {
      final api = SecretApiService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'feature':
                  'SECRET FEATURE: Add a Compare screen. The user picks two coins and sees both 7-day price moves on one chart. Use two colors and show the final percent for each coin under the chart.',
            }),
            200,
          ),
        ),
      );

      await tester.pumpWidget(
        _wrap(SecretFeatureScreen(secretApiService: api)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Compare Coins'), findsOneWidget);
      expect(find.text('Open Compare'), findsOneWidget);
      expect(find.text('Add a Compare screen.'), findsOneWidget);
      expect(
        find.text(
          'The user picks two coins and sees both 7-day price moves on one chart.',
        ),
        findsOneWidget,
      );
    });
  });
}

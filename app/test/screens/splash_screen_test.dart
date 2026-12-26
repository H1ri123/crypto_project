import 'package:cryptodits/main.dart';
import 'package:cryptodits/screens/home_screen.dart';
import 'package:cryptodits/screens/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'CryptoDitsApp launches on SplashScreen and enters HomeScreen on Get started',
    (WidgetTester tester) async {
      await tester.pumpWidget(const CryptoDitsApp());
      await tester.pumpAndSettle();

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('CRYPTODITS'), findsOneWidget);
      expect(find.text('Track, Analyze\n& Spot Whales'), findsOneWidget);
      expect(find.text('Get started'), findsOneWidget);

      final heroImage = tester.widget<Image>(find.byType(Image));
      expect(heroImage.image, isA<AssetImage>());
      expect(
        (heroImage.image as AssetImage).assetName,
        SplashScreen.heroAssetPath,
      );

      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
    },
  );
}

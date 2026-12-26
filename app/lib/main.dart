import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/market_provider.dart';
import 'providers/whale_trades_provider.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'services/backend_stream_service.dart';
import 'services/ticker_api_service.dart';
import 'widgets/async_state_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final streamService = BackendStreamService();
  final tickerApiService = TickerApiService();
  final marketProvider = MarketProvider(
    streamService: streamService,
    tickerApiService: tickerApiService,
  )..start();
  final whaleTradesProvider = WhaleTradesProvider(streamService: streamService)
    ..start();
  runApp(
    CryptoDitsApp(
      streamService: streamService,
      tickerApiService: tickerApiService,
      marketProvider: marketProvider,
      whaleTradesProvider: whaleTradesProvider,
    ),
  );
}

class CryptoDitsApp extends StatefulWidget {
  const CryptoDitsApp({
    super.key,
    this.streamService,
    this.tickerApiService,
    this.marketProvider,
    this.whaleTradesProvider,
    this.showSplash = true,
  });

  final BackendStreamService? streamService;

  final TickerApiService? tickerApiService;

  final MarketProvider? marketProvider;

  final WhaleTradesProvider? whaleTradesProvider;

  final bool showSplash;

  @override
  State<CryptoDitsApp> createState() => _CryptoDitsAppState();
}

class _CryptoDitsAppState extends State<CryptoDitsApp> {
  late bool _showingSplash = widget.showSplash;

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'CryptoDits',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: CryptoColors.background,
        colorScheme: const ColorScheme.dark(
          primary: CryptoColors.primary,
          secondary: CryptoColors.secondary,
          error: CryptoColors.error,
          surface: CryptoColors.surface,
          onPrimary: CryptoColors.background,
          onSurface: CryptoColors.textPrimary,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: CryptoColors.surfaceElevated,
          foregroundColor: CryptoColors.textPrimary,
          elevation: 0,
        ),
        dividerColor: CryptoColors.border,
      ),
      home: ColoredBox(
        color: CryptoColors.background,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.985, end: 1.0).animate(animation),
                child: child,
              ),
            );
          },
          child: _showingSplash
              ? SplashScreen(
                  key: const ValueKey('splash_screen'),
                  onGetStarted: () => setState(() => _showingSplash = false),
                )
              : Consumer2<MarketProvider, WhaleTradesProvider>(
                  key: const ValueKey('home_shell'),
                  builder: (context, markets, whales, _) {
                    return HomeScreen(
                      connectionState: markets.connectionState,
                      marketsTickers: markets.tickers,
                      marketsStatus: markets.status,
                      marketsErrorMessage: markets.errorMessage,
                      heatmapTickers: markets.tickers,
                      heatmapStatus: markets.status,
                      heatmapErrorMessage: markets.errorMessage,
                      whalesTrades: whales.trades,
                      whalesStatus: whales.status,
                      whalesErrorMessage: whales.errorMessage,
                      onRetryMarkets: markets.retry,
                      onRetryHeatmap: markets.retry,
                      onRetryWhales: whales.retry,
                    );
                  },
                ),
        ),
      ),
    );

    final externalMarkets = widget.marketProvider;
    final externalWhales = widget.whaleTradesProvider;
    return MultiProvider(
      providers: [
        Provider<BackendStreamService?>.value(value: widget.streamService),
        Provider<TickerApiService?>.value(value: widget.tickerApiService),
        if (externalMarkets != null)
          ChangeNotifierProvider<MarketProvider>.value(value: externalMarkets)
        else
          ChangeNotifierProvider<MarketProvider>(
            create: (_) => MarketProvider(),
          ),
        if (externalWhales != null)
          ChangeNotifierProvider<WhaleTradesProvider>.value(
            value: externalWhales,
          )
        else
          ChangeNotifierProvider<WhaleTradesProvider>(
            create: (_) => WhaleTradesProvider(),
          ),
      ],
      child: app,
    );
  }
}

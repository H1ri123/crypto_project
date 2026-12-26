import 'package:flutter/material.dart';

import '../models/market_ticker.dart';
import '../models/whale_trade.dart';
import '../services/backend_stream_service.dart';
import '../services/secret_api_service.dart';
import '../widgets/async_state_view.dart';
import 'live_market_screen.dart';
import 'market_heatmap_screen.dart';
import 'secret_feature_screen.dart';
import 'whale_trades_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.initialIndex = 0,
    this.connectionState = BackendConnectionState.disconnected,
    this.marketsTickers = const [],
    this.marketsStatus = ViewStatus.empty,
    this.marketsErrorMessage,
    this.heatmapTickers = const [],
    this.heatmapStatus = ViewStatus.empty,
    this.heatmapErrorMessage,
    this.whalesTrades = const [],
    this.whalesStatus = ViewStatus.empty,
    this.whalesErrorMessage,
    this.secretApiService,
    this.onRetryMarkets,
    this.onRetryHeatmap,
    this.onRetryWhales,
  }) : assert(initialIndex >= 0 && initialIndex < 4);

  final int initialIndex;
  final BackendConnectionState connectionState;

  final List<MarketTicker> marketsTickers;
  final ViewStatus marketsStatus;
  final String? marketsErrorMessage;
  final List<MarketTicker> heatmapTickers;
  final ViewStatus heatmapStatus;
  final String? heatmapErrorMessage;
  final List<WhaleTrade> whalesTrades;
  final ViewStatus whalesStatus;
  final String? whalesErrorMessage;
  final SecretApiService? secretApiService;

  final VoidCallback? onRetryMarkets;
  final VoidCallback? onRetryHeatmap;
  final VoidCallback? onRetryWhales;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const List<String> _tabTitles = [
    'Markets',
    'Heatmap',
    'Whales',
    'Secret',
  ];

  late int _currentIndex = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CryptoColors.background,
      appBar: AppBar(
        backgroundColor: CryptoColors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: CryptoColors.border),
        ),
        titleSpacing: 20,
        title: Text(
          _tabTitles[_currentIndex],
          style: const TextStyle(
            color: CryptoColors.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _ConnectionStatusPill(state: widget.connectionState),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          LiveMarketScreen(
            tickers: widget.marketsTickers,
            status: widget.marketsStatus,
            errorMessage: widget.marketsErrorMessage ??
                'Failed to load market data. Check your connection.',
            onRetry: widget.onRetryMarkets,
          ),
          MarketHeatmapScreen(
            tickers: widget.heatmapTickers,
            status: widget.heatmapStatus,
            errorMessage: widget.heatmapErrorMessage ??
                'Failed to load heatmap data. Check your connection.',
            onRetry: widget.onRetryHeatmap,
          ),
          WhaleTradesScreen(
            trades: widget.whalesTrades,
            status: widget.whalesStatus,
            errorMessage: widget.whalesErrorMessage ??
                'Failed to load whale alerts. Check your connection.',
            onRetry: widget.onRetryWhales,
          ),
          SecretFeatureScreen(
            secretApiService: widget.secretApiService,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: CryptoColors.surfaceElevated,
          border: Border(top: BorderSide(color: CryptoColors.border)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.transparent,
          elevation: 0,
          selectedItemColor: CryptoColors.primary,
          unselectedItemColor: CryptoColors.textSecondary,
          selectedLabelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.candlestick_chart_outlined),
              activeIcon: Icon(Icons.candlestick_chart_rounded),
              label: 'Markets',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.grid_view_outlined),
              activeIcon: Icon(Icons.grid_view_rounded),
              label: 'Heatmap',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.waves_outlined),
              activeIcon: Icon(Icons.waves_rounded),
              label: 'Whales',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.lock_outline_rounded),
              activeIcon: Icon(Icons.lock_rounded),
              label: 'Secret',
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionStatusPill extends StatelessWidget {
  const _ConnectionStatusPill({required this.state});

  final BackendConnectionState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      BackendConnectionState.connected => ('Live', CryptoColors.primary),
      BackendConnectionState.connecting => ('Syncing', CryptoColors.secondary),
      BackendConnectionState.reconnecting => ('Retrying', CryptoColors.warning),
      BackendConnectionState.disconnected => ('Offline', CryptoColors.textSecondary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

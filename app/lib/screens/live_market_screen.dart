import 'package:flutter/material.dart';

import '../models/market_ticker.dart';
import '../widgets/async_state_view.dart';
import '../widgets/market_ticker_tile.dart';
import 'candlestick_screen.dart';

class LiveMarketScreen extends StatelessWidget {
  const LiveMarketScreen({
    super.key,
    this.tickers = const [],
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load market data. Check your connection.',
    this.onRetry,
    this.onSymbolTap,
  });

  final List<MarketTicker> tickers;

  final ViewStatus status;

  final String errorMessage;

  final VoidCallback? onRetry;

  final ValueChanged<MarketTicker>? onSymbolTap;

  @override
  Widget build(BuildContext context) {
    final visibleTickers = tickers.length > 30
        ? tickers.sublist(0, 30)
        : tickers;
    final effectiveStatus =
        status == ViewStatus.content && visibleTickers.isEmpty
        ? ViewStatus.empty
        : status;

    return AsyncStateView(
      status: effectiveStatus,
      loadingView: const LoadingStateView(
        message: 'Loading markets',
        skeleton: _LiveMarketsSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Markets Unavailable',
        message: errorMessage,
        onRetry: onRetry,
      ),
      emptyView: EmptyStateView(
        icon: Icons.candlestick_chart_rounded,
        title: 'No Market Data',
        message: 'Waiting for live USDT pairs from the backend stream.',
        accentColor: CryptoColors.primary,
        actionLabel: onRetry != null ? 'Refresh' : null,
        onAction: onRetry,
      ),
      contentBuilder: (context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Text(
                  'Top ${visibleTickers.length} markets',
                  style: const TextStyle(
                    color: CryptoColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                const Text(
                  'Price / 24h',
                  style: TextStyle(
                    color: CryptoColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: visibleTickers.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final ticker = visibleTickers[index];
                return MarketTickerTile(
                  key: ValueKey(ticker.symbol),
                  ticker: ticker,
                  onTap: () => _handleTap(context, ticker),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _handleTap(BuildContext context, MarketTicker ticker) {
    final override = onSymbolTap;
    if (override != null) {
      override(ticker);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CandlestickScreen(
          symbol: ticker.symbol,
          initialTicker: ticker,
        ),
      ),
    );
  }
}

class _LiveMarketsSkeleton extends StatelessWidget {
  const _LiveMarketsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const ShimmerBox(height: 20, width: 150, borderRadius: 6),
        const SizedBox(height: 14),
        for (var i = 0; i < 6; i++) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CryptoColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: CryptoColors.border),
            ),
            child: const Row(
              children: [
                ShimmerBox(width: 42, height: 42, borderRadius: 21),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 96, height: 14, borderRadius: 6),
                      SizedBox(height: 8),
                      ShimmerBox(width: 72, height: 11, borderRadius: 6),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ShimmerBox(width: 82, height: 14, borderRadius: 6),
                    SizedBox(height: 8),
                    ShimmerBox(width: 54, height: 16, borderRadius: 8),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

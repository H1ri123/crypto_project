import 'package:flutter/material.dart';

import '../models/whale_trade.dart';
import '../widgets/async_state_view.dart';

class WhaleTradesScreen extends StatelessWidget {
  const WhaleTradesScreen({
    super.key,
    this.trades = const [],
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load whale alerts. Check your connection.',
    this.onRetry,
  });

  final List<WhaleTrade> trades;

  final ViewStatus status;

  final String errorMessage;

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final effectiveStatus =
        status == ViewStatus.content && trades.isEmpty
        ? ViewStatus.empty
        : status;

    return AsyncStateView(
      status: effectiveStatus,
      loadingView: const LoadingStateView(
        message: 'Listening for whale trades',
        skeleton: _WhaleTradesSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Whale Feed Unavailable',
        message: errorMessage,
        onRetry: onRetry,
      ),
      emptyView: EmptyStateView(
        icon: Icons.waves_rounded,
        title: 'No Whale Trades Yet',
        message: 'Waiting for whale trades over \$100,000...',
        accentColor: CryptoColors.warning,
        actionLabel: onRetry != null ? 'Refresh' : null,
        onAction: onRetry,
      ),
      contentBuilder: (context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                const Text(
                  'BTC, ETH, SOL over \$100K',
                  style: TextStyle(
                    color: CryptoColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Text(
                  '${trades.length} ${trades.length == 1 ? 'trade' : 'trades'}',
                  style: const TextStyle(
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
              itemCount: trades.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final trade = trades[index];
                return _WhaleTradeTile(
                  key: ValueKey(trade.id),
                  trade: trade,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WhaleTradeTile extends StatelessWidget {
  const _WhaleTradeTile({super.key, required this.trade});

  final WhaleTrade trade;

  @override
  Widget build(BuildContext context) {
    final sideColor = trade.isBuy ? CryptoColors.primary : CryptoColors.error;
    final sideLabel = trade.isBuy ? 'BUY' : 'SELL';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: sideColor.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: CryptoColors.warning.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(
                color: CryptoColors.warning.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              trade.baseAsset,
              style: const TextStyle(
                color: CryptoColors.warning,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        trade.symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: CryptoColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: sideColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: sideColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        sideLabel,
                        style: TextStyle(
                          color: sideColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: CryptoColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      trade.formattedLocalTime,
                      style: const TextStyle(
                        color: CryptoColors.textSecondary,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                trade.formattedUsdValue,
                style: TextStyle(
                  color: sideColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (trade.quantity != null) ...[
                const SizedBox(height: 3),
                Text(
                  '${trade.quantity!.toStringAsFixed(trade.quantity! >= 10 ? 1 : 2)} ${trade.baseAsset}',
                  style: const TextStyle(
                    color: CryptoColors.textSecondary,
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _WhaleTradesSkeleton extends StatelessWidget {
  const _WhaleTradesSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 5,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, _) => Container(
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
                  ShimmerBox(width: 128, height: 15, borderRadius: 6),
                  SizedBox(height: 8),
                  ShimmerBox(width: 72, height: 11, borderRadius: 6),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ShimmerBox(width: 84, height: 16, borderRadius: 6),
                SizedBox(height: 6),
                ShimmerBox(width: 54, height: 9, borderRadius: 4),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../widgets/async_state_view.dart';

class MarketsScreen extends StatelessWidget {
  const MarketsScreen({
    super.key,
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load market data. Check your connection.',
    this.onRetry,
    this.contentBuilder,
  });

  final ViewStatus status;
  final String errorMessage;
  final VoidCallback? onRetry;
  final WidgetBuilder? contentBuilder;

  @override
  Widget build(BuildContext context) {
    return AsyncStateView(
      status: status,
      loadingView: const LoadingStateView(
        message: 'Loading markets',
        skeleton: _MarketsSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Markets Unavailable',
        message: errorMessage,
        onRetry: onRetry,
      ),
      emptyView: EmptyStateView(
        icon: Icons.candlestick_chart_rounded,
        title: 'No Market Data',
        message: 'Waiting for live ticker updates from the backend stream.',
        accentColor: CryptoColors.primary,
        actionLabel: onRetry != null ? 'Refresh' : null,
        onAction: onRetry,
      ),
      contentBuilder: contentBuilder ??
          (_) => const SizedBox.shrink(),
    );
  }
}

class _MarketsSkeleton extends StatelessWidget {
  const _MarketsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const ShimmerBox(height: 44, borderRadius: 12),
        const SizedBox(height: 16),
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
                ShimmerBox(width: 40, height: 40, borderRadius: 20),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 96, height: 14, borderRadius: 6),
                      SizedBox(height: 8),
                      ShimmerBox(width: 60, height: 11, borderRadius: 6),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ShimmerBox(width: 82, height: 14, borderRadius: 6),
                    SizedBox(height: 8),
                    ShimmerBox(width: 54, height: 11, borderRadius: 6),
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

import 'package:flutter/material.dart';

import '../widgets/async_state_view.dart';

class WhalesScreen extends StatelessWidget {
  const WhalesScreen({
    super.key,
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load whale alerts. Check your connection.',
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
        message: 'Loading whale alerts',
        skeleton: _WhalesSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Whale Feed Unavailable',
        message: errorMessage,
        onRetry: onRetry,
      ),
      emptyView: EmptyStateView(
        icon: Icons.waves_rounded,
        title: 'No Whale Alerts',
        message: 'Large on-chain transfers and order sweeps will appear here.',
        accentColor: CryptoColors.warning,
        actionLabel: onRetry != null ? 'Refresh' : null,
        onAction: onRetry,
      ),
      contentBuilder: contentBuilder ??
          (_) => const SizedBox.shrink(),
    );
  }
}

class _WhalesSkeleton extends StatelessWidget {
  const _WhalesSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 5,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: CryptoColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CryptoColors.border),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ShimmerBox(width: 72, height: 22, borderRadius: 8),
                Spacer(),
                ShimmerBox(width: 64, height: 12, borderRadius: 6),
              ],
            ),
            SizedBox(height: 12),
            ShimmerBox(width: 180, height: 16, borderRadius: 6),
            SizedBox(height: 8),
            ShimmerBox(width: 240, height: 12, borderRadius: 6),
          ],
        ),
      ),
    );
  }
}

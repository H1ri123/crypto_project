import 'package:flutter/material.dart';

import '../widgets/async_state_view.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({
    super.key,
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load this module. Please try again.',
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
        message: 'Loading features',
        skeleton: _MoreSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Unable to Load Features',
        message: errorMessage,
        onRetry: onRetry,
      ),
      emptyView: EmptyStateView(
        icon: Icons.auto_awesome_rounded,
        title: 'Nothing Here Yet',
        message: 'Additional tools and the upcoming secret feature will live here.',
        accentColor: CryptoColors.primary,
        actionLabel: onRetry != null ? 'Refresh' : null,
        onAction: onRetry,
      ),
      contentBuilder: contentBuilder ??
          (_) => const SizedBox.shrink(),
    );
  }
}

class _MoreSkeleton extends StatelessWidget {
  const _MoreSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const ShimmerBox(height: 120, borderRadius: 20),
        const SizedBox(height: 16),
        for (var i = 0; i < 4; i++) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CryptoColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: CryptoColors.border),
            ),
            child: const Row(
              children: [
                ShimmerBox(width: 42, height: 42, borderRadius: 12),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 130, height: 14, borderRadius: 6),
                      SizedBox(height: 8),
                      ShimmerBox(width: 200, height: 11, borderRadius: 6),
                    ],
                  ),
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

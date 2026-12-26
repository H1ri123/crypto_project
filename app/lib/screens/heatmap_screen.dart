import 'package:flutter/material.dart';
import '../widgets/async_state_view.dart';

class HeatmapScreen extends StatelessWidget {
  const HeatmapScreen({
    super.key,
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load heatmap data. Check your connection.',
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
        message: 'Loading heatmap',
        skeleton: _HeatmapSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Heatmap Unavailable',
        message: errorMessage,
        onRetry: onRetry,
      ),
      emptyView: EmptyStateView(
        icon: Icons.grid_view_rounded,
        title: 'No Heatmap Data',
        message: 'Asset performance tiles will appear once market data arrives.',
        accentColor: CryptoColors.secondary,
        actionLabel: onRetry != null ? 'Refresh' : null,
        onAction: onRetry,
      ),
      contentBuilder: contentBuilder ??
          (_) => const SizedBox.shrink(),
    );
  }
}

class _HeatmapSkeleton extends StatelessWidget {
  const _HeatmapSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Row(
            children: [
              Expanded(child: ShimmerBox(height: 36, borderRadius: 10)),
              SizedBox(width: 8),
              Expanded(child: ShimmerBox(height: 36, borderRadius: 10)),
              SizedBox(width: 8),
              Expanded(child: ShimmerBox(height: 36, borderRadius: 10)),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                const Expanded(
                  flex: 3,
                  child: ShimmerBox(height: double.infinity, borderRadius: 16),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: const [
                      Expanded(
                        flex: 2,
                        child: ShimmerBox(
                          height: double.infinity,
                          borderRadius: 16,
                        ),
                      ),
                      SizedBox(height: 10),
                      Expanded(
                        flex: 3,
                        child: ShimmerBox(
                          height: double.infinity,
                          borderRadius: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const SizedBox(
            height: 120,
            child: Row(
              children: [
                Expanded(
                  child: ShimmerBox(height: double.infinity, borderRadius: 16),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: ShimmerBox(height: double.infinity, borderRadius: 16),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: ShimmerBox(height: double.infinity, borderRadius: 16),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

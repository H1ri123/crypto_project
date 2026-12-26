import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/market_ticker.dart';
import '../widgets/async_state_view.dart';
import '../widgets/treemap_layout.dart';
import 'candlestick_screen.dart';

class MarketHeatmapScreen extends StatelessWidget {
  const MarketHeatmapScreen({
    super.key,
    this.tickers = const [],
    this.status = ViewStatus.empty,
    this.errorMessage = 'Failed to load heatmap data. Check your connection.',
    this.onRetry,
    this.onSymbolTap,
  });

  final List<MarketTicker> tickers;

  final ViewStatus status;

  final String errorMessage;

  final VoidCallback? onRetry;

  final ValueChanged<MarketTicker>? onSymbolTap;

  static const Color strongGainColor = Color(0xFF00D67F);
  static const Color mildGainColor = Color(0xFF124E3B);
  static const Color mildLossColor = Color(0xFF631F2C);
  static const Color heavyLossColor = Color(0xFFE53953);

  static const Color _strongGainTextColor = Color(0xFF061610);
  static const Color _lightTextColor = Color(0xFFF6F8FC);

  static Color tileColorForChange(double changePercent) {
    if (changePercent >= 5.0) return strongGainColor;
    if (changePercent >= 0.0) return mildGainColor;
    if (changePercent > -5.0) return mildLossColor;
    return heavyLossColor;
  }

  static Color textColorForChange(double changePercent) {
    return changePercent >= 5.0 ? _strongGainTextColor : _lightTextColor;
  }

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
      contentBuilder: (context) => Column(
        children: [
          _HeatmapLegendHeader(pairCount: visibleTickers.length),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bounds = Rect.fromLTWH(
                    0,
                    0,
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final layout = computeSquarifiedTreemap<MarketTicker>(
                    items: [
                      for (final ticker in visibleTickers)
                        TreemapItem<MarketTicker>(
                          data: ticker,
                          weight: ticker.quoteVolume24h ?? 0,
                        ),
                    ],
                    bounds: bounds,
                  );

                  return Stack(
                    children: [
                      for (final node in layout)
                        Positioned(
                          key: ValueKey('heatmap_tile_${node.data.symbol}'),
                          left: node.rect.left + 1.5,
                          top: node.rect.top + 1.5,
                          width: math.max(0.0, node.rect.width - 3.0),
                          height: math.max(0.0, node.rect.height - 3.0),
                          child: _HeatmapTile(
                            ticker: node.data,
                            tileWidth: math.max(0.0, node.rect.width - 3.0),
                            tileHeight: math.max(0.0, node.rect.height - 3.0),
                            onTap: () => _handleTap(context, node.data),
                          ),
                        ),
                    ],
                  );
                },
              ),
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

class _HeatmapTile extends StatelessWidget {
  const _HeatmapTile({
    required this.ticker,
    required this.tileWidth,
    required this.tileHeight,
    required this.onTap,
  });

  final MarketTicker ticker;
  final double tileWidth;
  final double tileHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = MarketHeatmapScreen.tileColorForChange(
      ticker.changePercent24h,
    );
    final fgColor = MarketHeatmapScreen.textColorForChange(
      ticker.changePercent24h,
    );
    final minDim = math.min(tileWidth, tileHeight);
    final showFullSymbol = tileWidth >= 104 && tileHeight >= 54;
    final symbolLabel = showFullSymbol ? ticker.symbol : ticker.baseAsset;
    final symbolFontSize = (minDim * 0.24).clamp(10.0, 22.0);
    final changeFontSize = (minDim * 0.17).clamp(9.0, 15.0);
    final padding = (minDim * 0.08).clamp(2.0, 10.0);

    return Tooltip(
      message:
          '${ticker.symbol} · ${ticker.formattedPrice} · ${ticker.formattedChangePercent}',
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: Colors.white.withValues(alpha: 0.16),
          child: Padding(
            padding: EdgeInsets.all(padding),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      symbolLabel,
                      maxLines: 1,
                      style: TextStyle(
                        color: fgColor,
                        fontSize: symbolFontSize,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ticker.formattedChangePercent,
                      maxLines: 1,
                      style: TextStyle(
                        color: fgColor.withValues(alpha: 0.9),
                        fontSize: changeFontSize,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeatmapLegendHeader extends StatelessWidget {
  const _HeatmapLegendHeader({required this.pairCount});

  final int pairCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          Text(
            '24h performance · $pairCount pairs',
            style: const TextStyle(
              color: CryptoColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Wrap(
            spacing: 8,
            children: [
              _LegendChip(
                label: '≤-5%',
                color: MarketHeatmapScreen.heavyLossColor,
              ),
              _LegendChip(
                label: '<0%',
                color: MarketHeatmapScreen.mildLossColor,
              ),
              _LegendChip(
                label: '≥0%',
                color: MarketHeatmapScreen.mildGainColor,
              ),
              _LegendChip(
                label: '≥5%',
                color: MarketHeatmapScreen.strongGainColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: CryptoColors.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HeatmapSkeleton extends StatelessWidget {
  const _HeatmapSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(12),
      child: Column(
        children: [
          ShimmerBox(height: 20, borderRadius: 6),
          SizedBox(height: 12),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ShimmerBox(height: double.infinity, borderRadius: 12),
                ),
                SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Expanded(
                        flex: 2,
                        child: ShimmerBox(
                          height: double.infinity,
                          borderRadius: 12,
                        ),
                      ),
                      SizedBox(height: 6),
                      Expanded(
                        flex: 3,
                        child: ShimmerBox(
                          height: double.infinity,
                          borderRadius: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 6),
          SizedBox(
            height: 110,
            child: Row(
              children: [
                Expanded(
                  child: ShimmerBox(height: double.infinity, borderRadius: 12),
                ),
                SizedBox(width: 6),
                Expanded(
                  child: ShimmerBox(height: double.infinity, borderRadius: 12),
                ),
                SizedBox(width: 6),
                Expanded(
                  child: ShimmerBox(height: double.infinity, borderRadius: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

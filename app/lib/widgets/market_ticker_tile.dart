import 'dart:async';

import 'package:flutter/material.dart';

import '../models/market_ticker.dart';
import 'async_state_view.dart';

class MarketTickerTile extends StatefulWidget {
  const MarketTickerTile({
    super.key,
    required this.ticker,
    this.onTap,
    this.flashDuration = const Duration(milliseconds: 400),
  });

  final MarketTicker ticker;

  final VoidCallback? onTap;

  final Duration flashDuration;

  static final Color flashUpColor = Color.alphaBlend(
    CryptoColors.primary.withValues(alpha: 0.18),
    CryptoColors.surface,
  );

  static final Color flashDownColor = Color.alphaBlend(
    CryptoColors.error.withValues(alpha: 0.18),
    CryptoColors.surface,
  );

  @override
  State<MarketTickerTile> createState() => _MarketTickerTileState();
}

class _MarketTickerTileState extends State<MarketTickerTile> {
  Timer? _flashTimer;
  Color _rowColor = CryptoColors.surface;
  Color _borderColor = CryptoColors.border;

  @override
  void didUpdateWidget(covariant MarketTickerTile oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.ticker.symbol != widget.ticker.symbol) {
      _resetFlash();
      return;
    }

    final previousPrice = oldWidget.ticker.price;
    final newPrice = widget.ticker.price;
    if (newPrice > previousPrice) {
      _triggerFlash(isIncrease: true);
    } else if (newPrice < previousPrice) {
      _triggerFlash(isIncrease: false);
    }
  }

  void _triggerFlash({required bool isIncrease}) {
    _flashTimer?.cancel();
    setState(() {
      _rowColor = isIncrease
          ? MarketTickerTile.flashUpColor
          : MarketTickerTile.flashDownColor;
      _borderColor = (isIncrease ? CryptoColors.primary : CryptoColors.error)
          .withValues(alpha: 0.45);
    });

    _flashTimer = Timer(widget.flashDuration, () {
      if (!mounted) return;
      setState(() {
        _rowColor = CryptoColors.surface;
        _borderColor = CryptoColors.border;
      });
    });
  }

  void _resetFlash() {
    _flashTimer?.cancel();
    _flashTimer = null;
    _rowColor = CryptoColors.surface;
    _borderColor = CryptoColors.border;
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ticker = widget.ticker;
    final isPositive = ticker.changePercent24h >= 0;
    final badgeColor = isPositive ? CryptoColors.primary : CryptoColors.error;
    final monogram = ticker.baseAsset.length > 4
        ? ticker.baseAsset.substring(0, 4)
        : ticker.baseAsset;

    return AnimatedContainer(
      duration: widget.flashDuration,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: _rowColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: CryptoColors.primary.withValues(alpha: 0.08),
          highlightColor: CryptoColors.textPrimary.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    monogram,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: monogram.length >= 4 ? 10 : 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ticker.symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: CryptoColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _formatVolumeSubtitle(ticker.quoteVolume24h),
                        style: const TextStyle(
                          color: CryptoColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      ticker.formattedPrice,
                      style: const TextStyle(
                        color: CryptoColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        ticker.formattedChangePercent,
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _formatVolumeSubtitle(double? volume) {
    if (volume == null || volume <= 0) return 'USDT';
    if (volume >= 1e9) return 'Vol \$${(volume / 1e9).toStringAsFixed(2)}B';
    if (volume >= 1e6) return 'Vol \$${(volume / 1e6).toStringAsFixed(1)}M';
    if (volume >= 1e3) return 'Vol \$${(volume / 1e3).toStringAsFixed(0)}K';
    return 'Vol \$${volume.toStringAsFixed(0)}';
  }
}

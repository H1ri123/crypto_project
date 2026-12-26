import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/candle.dart';
import '../models/coin_comparison.dart';
import '../models/market_ticker.dart';
import '../services/api_config.dart';
import '../services/compare_api_service.dart';
import '../widgets/async_state_view.dart';

class CompareScreen extends StatefulWidget {
  const CompareScreen({
    super.key,
    this.availableSymbols = const ['BTC/USDT', 'ETH/USDT', 'SOL/USDT'],
    this.initialPrimarySymbol = 'BTC/USDT',
    this.initialSecondarySymbol = 'ETH/USDT',
    this.initialTimeframe = CandleTimeframe.h1,
    this.compareApiService,
  });

  final List<String> availableSymbols;
  final String initialPrimarySymbol;
  final String initialSecondarySymbol;
  final CandleTimeframe initialTimeframe;
  final CompareApiService? compareApiService;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  late final CompareApiService _apiService =
      widget.compareApiService ?? CompareApiService();
  late final bool _ownsApiService = widget.compareApiService == null;

  late final List<String> _symbols = _buildSymbolOptions();
  late String _primarySymbol = _symbols.contains(widget.initialPrimarySymbol)
      ? widget.initialPrimarySymbol
      : _symbols.first;
  late String _secondarySymbol =
      _symbols.contains(widget.initialSecondarySymbol)
      ? widget.initialSecondarySymbol
      : (_symbols.length > 1 ? _symbols[1] : _symbols.first);
  late CandleTimeframe _timeframe = widget.initialTimeframe;

  ViewStatus _status = ViewStatus.loading;
  String _errorMessage = 'Failed to load comparison data.';
  CoinComparisonResult? _result;
  int _requestId = 0;

  List<String> _buildSymbolOptions() {
    final unique = <String>{
      for (final symbol in widget.availableSymbols)
        MarketTicker.normalizeSymbol(symbol),
    };
    if (unique.isEmpty) {
      unique.addAll(const ['BTC/USDT', 'ETH/USDT', 'SOL/USDT']);
    }
    return unique.toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadComparison());
  }

  Future<void> _loadComparison() async {
    final requestId = ++_requestId;
    setState(() {
      _status = ViewStatus.loading;
      _errorMessage = 'Failed to load comparison data.';
    });

    try {
      final result = await _apiService.fetchComparison(
        symbol1: _primarySymbol,
        symbol2: _secondarySymbol,
        timeframe: _timeframe,
        limit: ApiConfig.defaultCompareLimit,
      );
      if (!mounted || requestId != _requestId) return;

      if (result.isEmpty) {
        setState(() {
          _result = null;
          _status = ViewStatus.empty;
        });
        return;
      }

      setState(() {
        _result = result;
        _status = ViewStatus.content;
      });
    } on CompareApiException catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _errorMessage = error.message;
        _status = ViewStatus.error;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _errorMessage = 'Unexpected error loading comparison: $error';
        _status = ViewStatus.error;
      });
    }
  }

  @override
  void dispose() {
    _requestId++;
    if (_ownsApiService) {
      _apiService.dispose();
    }
    super.dispose();
  }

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
        title: const Text(
          'Compare Pairs',
          style: TextStyle(
            color: CryptoColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: CryptoColors.surfaceElevated,
              border: Border(bottom: BorderSide(color: CryptoColors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SymbolDropdown(
                        value: _primarySymbol,
                        symbols: _symbols,
                        accentColor: CryptoColors.primary,
                        onChanged: (value) {
                          if (value == null || value == _primarySymbol) return;
                          _primarySymbol = value;
                          unawaited(_loadComparison());
                        },
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'vs',
                        style: TextStyle(
                          color: CryptoColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _SymbolDropdown(
                        value: _secondarySymbol,
                        symbols: _symbols,
                        accentColor: CryptoColors.secondary,
                        onChanged: (value) {
                          if (value == null || value == _secondarySymbol) return;
                          _secondarySymbol = value;
                          unawaited(_loadComparison());
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final timeframe in CandleTimeframe.values)
                      ChoiceChip(
                        label: Text(timeframe.interval),
                        selected: timeframe == _timeframe,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          if (timeframe == _timeframe &&
                              _status == ViewStatus.loading) {
                            return;
                          }
                          _timeframe = timeframe;
                          unawaited(_loadComparison());
                        },
                        labelStyle: TextStyle(
                          color: timeframe == _timeframe
                              ? CryptoColors.background
                              : CryptoColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: CryptoColors.surface,
                        selectedColor: CryptoColors.primary,
                        side: BorderSide(
                          color: timeframe == _timeframe
                              ? CryptoColors.primary
                              : CryptoColors.border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: AsyncStateView(
              status: _status,
              loadingView: const LoadingStateView(
                message: 'Comparing pairs...',
                useSpinner: true,
              ),
              errorView: ErrorStateView(
                title: 'Comparison Unavailable',
                message: _errorMessage,
                onRetry: _loadComparison,
              ),
              emptyView: EmptyStateView(
                icon: Icons.compare_arrows_rounded,
                title: 'No Comparison Data',
                message: 'No comparison points returned for the selected pairs.',
                accentColor: CryptoColors.secondary,
                actionLabel: 'Refresh',
                onAction: _loadComparison,
              ),
              contentBuilder: (_) => _ComparisonChartPanel(result: _result!),
            ),
          ),
        ],
      ),
    );
  }
}

class _SymbolDropdown extends StatelessWidget {
  const _SymbolDropdown({
    required this.value,
    required this.symbols,
    required this.accentColor,
    required this.onChanged,
  });

  final String value;
  final List<String> symbols;
  final Color accentColor;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: CryptoColors.surfaceElevated,
          iconEnabledColor: accentColor,
          style: const TextStyle(
            color: CryptoColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          items: [
            for (final symbol in symbols)
              DropdownMenuItem<String>(value: symbol, child: Text(symbol)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _ComparisonChartPanel extends StatelessWidget {
  const _ComparisonChartPanel({required this.result});

  final CoinComparisonResult result;

  List<FlSpot> _toSpots(List<ComparisonPoint> points) {
    return [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].percentChange),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final coin1 = result.coin1;
    final coin2 = result.coin2;
    final coin1Spots = _toSpots(coin1.points);
    final coin2Spots = _toSpots(coin2.points);
    final allSpots = [...coin1Spots, ...coin2Spots];

    var minY = 0.0;
    var maxY = 0.0;
    for (final spot in allSpots) {
      if (spot.y < minY) minY = spot.y;
      if (spot.y > maxY) maxY = spot.y;
    }
    final span = maxY - minY;
    final padding = span > 0 ? span * 0.12 : 1.0;
    final maxX = math.max(
      1.0,
      (math.max(coin1Spots.length, coin2Spots.length) - 1).toDouble(),
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                _subtitleForInterval(result.interval),
                style: const TextStyle(
                  color: CryptoColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              const Text(
                'Relative %',
                style: TextStyle(
                  color: CryptoColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
              decoration: BoxDecoration(
                color: CryptoColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: CryptoColors.border),
              ),
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: maxX,
                  minY: minY - padding,
                  maxY: maxY + padding,
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      HorizontalLine(
                        y: 0,
                        color: CryptoColors.textSecondary.withValues(alpha: 0.4),
                        strokeWidth: 1,
                        dashArray: const [4, 4],
                      ),
                    ],
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: CryptoColors.border,
                      strokeWidth: 1,
                      dashArray: [4, 4],
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: const Border(
                      left: BorderSide(color: CryptoColors.border),
                      bottom: BorderSide(color: CryptoColors.border),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    leftTitles: const AxisTitles(),
                    bottomTitles: const AxisTitles(),
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 54,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.min || value == meta.max) {
                            return const SizedBox.shrink();
                          }
                          final sign = value > 0 ? '+' : '';
                          return SideTitleWidget(
                            meta: meta,
                            space: 8,
                            child: Text(
                              '$sign${value.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: CryptoColors.textSecondary,
                                fontSize: 10,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => CryptoColors.surfaceElevated,
                      tooltipBorder: const BorderSide(
                        color: CryptoColors.border,
                      ),
                      tooltipBorderRadius: BorderRadius.circular(10),
                      getTooltipItems: (touchedSpots) {
                        return touchedSpots.map((spot) {
                          final isFirst = spot.barIndex == 0;
                          final label = isFirst
                              ? coin1.symbol.split('/').first
                              : coin2.symbol.split('/').first;
                          final color = isFirst
                              ? CryptoColors.primary
                              : CryptoColors.secondary;
                          final sign = spot.y > 0 ? '+' : '';
                          return LineTooltipItem(
                            '$label $sign${spot.y.toStringAsFixed(2)}%',
                            TextStyle(
                              color: color,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          );
                        }).toList();
                      },
                    ),
                  ),
                  lineBarsData: [
                    if (coin1Spots.isNotEmpty)
                      LineChartBarData(
                        spots: coin1Spots,
                        color: CryptoColors.primary,
                        barWidth: 2.3,
                        isCurved: true,
                        dotData: const FlDotData(show: false),
                      ),
                    if (coin2Spots.isNotEmpty)
                      LineChartBarData(
                        spots: coin2Spots,
                        color: CryptoColors.secondary,
                        barWidth: 2.3,
                        isCurved: true,
                        dotData: const FlDotData(show: false),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _FinalPercentCard(
                  series: coin1,
                  color: CryptoColors.primary,
                  isLeading: coin1.finalPercent > coin2.finalPercent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _FinalPercentCard(
                  series: coin2,
                  color: CryptoColors.secondary,
                  isLeading: coin2.finalPercent > coin1.finalPercent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _subtitleForInterval(String interval) {
    return switch (interval) {
      '1m' => '1-minute trend',
      '15m' => '15-minute trend',
      '1h' => 'Hourly trend',
      '1d' => 'Daily trend',
      _ => '$interval trend',
    };
  }
}

class _FinalPercentCard extends StatelessWidget {
  const _FinalPercentCard({
    required this.series,
    required this.color,
    required this.isLeading,
  });

  final CoinComparisonSeries series;
  final Color color;
  final bool isLeading;

  @override
  Widget build(BuildContext context) {
    final sign = series.finalPercent > 0 ? '+' : '';
    final formattedPercent = '$sign${series.finalPercent.toStringAsFixed(2)}%';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  series.symbol,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CryptoColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isLeading)
                Text(
                  'Ahead',
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            formattedPercent,
            style: TextStyle(
              color: color,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '\$${Candle.formatPrice(series.startPrice)} → \$${Candle.formatPrice(series.finalPrice)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: CryptoColors.textSecondary,
              fontSize: 11,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

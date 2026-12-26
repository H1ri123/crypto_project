import 'dart:async';
import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/candle.dart';
import '../models/market_ticker.dart';
import '../services/backend_stream_service.dart';
import '../services/candle_api_service.dart';
import '../widgets/async_state_view.dart';

class CandlestickScreen extends StatefulWidget {
  const CandlestickScreen({
    super.key,
    required this.symbol,
    this.initialTicker,
    this.initialTimeframe = CandleTimeframe.m1,
    this.candleApiService,
    this.streamService,
  });
  final String symbol;
  final MarketTicker? initialTicker;
  final CandleTimeframe initialTimeframe;
  final CandleApiService? candleApiService;
  final BackendStreamService? streamService;

  @override
  State<CandlestickScreen> createState() => _CandlestickScreenState();
}

class _CandlestickScreenState extends State<CandlestickScreen> {
  late final CandleApiService _apiService =
      widget.candleApiService ?? CandleApiService();
  late final bool _ownsApiService = widget.candleApiService == null;
  late final String _normalizedSymbol = MarketTicker.normalizeSymbol(
    widget.symbol,
  );

  late CandleTimeframe _selectedTimeframe = widget.initialTimeframe;
  final ValueNotifier<List<Candle>> _candlesNotifier =
      ValueNotifier<List<Candle>>(const []);
  final ValueNotifier<double?> _livePriceNotifier = ValueNotifier<double?>(
    null,
  );

  StreamSubscription<Map<String, dynamic>>? _streamSubscription;
  ViewStatus _status = ViewStatus.loading;
  String _errorMessage = 'Failed to load candlestick data. Please try again.';
  int _fetchRequestId = 0;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _livePriceNotifier.value = widget.initialTicker?.price;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    _subscribeToStream();
    unawaited(_loadCandles(_selectedTimeframe));
  }

  void _subscribeToStream() {
    final service = _resolveStreamService();
    if (service == null) return;

    _streamSubscription = service.events.listen(_handleStreamEvent);
  }

  BackendStreamService? _resolveStreamService() {
    if (widget.streamService != null) return widget.streamService;
    try {
      return Provider.of<BackendStreamService?>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _handleStreamEvent(Map<String, dynamic> event) {
    if (!mounted) return;

    final tick = _extractTickForSymbol(event);
    if (tick == null) return;

    _livePriceNotifier.value = tick.price;

    final current = _candlesNotifier.value;
    if (current.isEmpty || _status != ViewStatus.content) {
      return;
    }

    final updated = List<Candle>.of(current);
    updated[updated.length - 1] = updated.last.applyLiveTick(
      price: tick.price,
      tickHigh: tick.high,
      tickLow: tick.low,
    );
    _candlesNotifier.value = updated;
  }

  ({double price, double? high, double? low})? _extractTickForSymbol(
    Map<String, dynamic> event,
  ) {
    final rawType = event['type'] ?? event['event'];
    if (rawType is String &&
        rawType.trim().toLowerCase() == 'whale_trade') {
      return null;
    }

    final batch =
        event['data'] ?? event['tickers'] ?? event['markets'] ?? event['pairs'];
    if (batch is List) {
      for (final item in batch) {
        if (item is Map) {
          final map = item is Map<String, dynamic>
              ? item
              : Map<String, dynamic>.from(item);
          final tick = _parseMatchingTick(map);
          if (tick != null) return tick;
        }
      }
      return null;
    }

    if (batch is Map) {
      final map = batch is Map<String, dynamic>
          ? batch
          : Map<String, dynamic>.from(batch);
      final nested = _parseMatchingTick(map);
      if (nested != null) return nested;
    }

    return _parseMatchingTick(event);
  }

  ({double price, double? high, double? low})? _parseMatchingTick(
    Map<String, dynamic> json,
  ) {
    final rawSymbol = json['symbol'] ?? json['pair'] ?? json['s'];
    if (rawSymbol is! String) return null;
    if (MarketTicker.normalizeSymbol(rawSymbol) != _normalizedSymbol) {
      return null;
    }

    final nestedKline = json['k'];
    final source = nestedKline is Map
        ? (nestedKline is Map<String, dynamic>
              ? nestedKline
              : Map<String, dynamic>.from(nestedKline))
        : json;

    final price = _parseFiniteDouble(
      source['close'] ??
          source['c'] ??
          source['price'] ??
          source['last_price'] ??
          source['p'],
    );
    if (price == null || price < 0) return null;

    final high = _parseFiniteDouble(source['high'] ?? source['h']);
    final low = _parseFiniteDouble(source['low'] ?? source['l']);
    return (price: price, high: high, low: low);
  }

  Future<void> _loadCandles(CandleTimeframe timeframe) async {
    final requestId = ++_fetchRequestId;
    setState(() {
      _selectedTimeframe = timeframe;
      _status = ViewStatus.loading;
      _errorMessage = 'Failed to load candlestick data. Please try again.';
    });

    try {
      final candles = await _apiService.fetchCandles(
        symbol: _normalizedSymbol,
        timeframe: timeframe,
      );
      if (!mounted || requestId != _fetchRequestId) return;

      _candlesNotifier.value = candles;
      if (candles.isNotEmpty) {
        _livePriceNotifier.value = candles.last.close;
      }
      setState(() {
        _status = candles.isEmpty ? ViewStatus.empty : ViewStatus.content;
      });
    } on CandleApiException catch (error) {
      if (!mounted || requestId != _fetchRequestId) return;
      _candlesNotifier.value = const [];
      setState(() {
        _errorMessage = error.message;
        _status = ViewStatus.error;
      });
    } catch (error) {
      if (!mounted || requestId != _fetchRequestId) return;
      _candlesNotifier.value = const [];
      setState(() {
        _errorMessage = 'Unexpected error loading candles: $error';
        _status = ViewStatus.error;
      });
    }
  }

  void _onTimeframeSelected(CandleTimeframe timeframe) {
    if (timeframe == _selectedTimeframe && _status == ViewStatus.loading) {
      return;
    }
    unawaited(_loadCandles(timeframe));
  }

  @override
  void dispose() {
    _fetchRequestId++;
    unawaited(_streamSubscription?.cancel());
    _candlesNotifier.dispose();
    _livePriceNotifier.dispose();
    if (_ownsApiService) {
      _apiService.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final changePercent = widget.initialTicker?.changePercent24h;
    final isPositive = (changePercent ?? 0) >= 0;
    final badgeColor = isPositive ? CryptoColors.primary : CryptoColors.error;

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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _normalizedSymbol,
              style: const TextStyle(
                color: CryptoColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            ValueListenableBuilder<double?>(
              valueListenable: _livePriceNotifier,
              builder: (context, livePrice, _) {
                if (livePrice == null && changePercent == null) {
                  return const SizedBox.shrink();
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (livePrice != null)
                      Text(
                        '\$${Candle.formatPrice(livePrice)}',
                        style: const TextStyle(
                          color: CryptoColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    if (livePrice != null && changePercent != null)
                      const SizedBox(width: 8),
                    if (changePercent != null)
                      Text(
                        '${changePercent > 0 ? '+' : ''}${changePercent.toStringAsFixed(2)}%',
                        style: TextStyle(
                          color: badgeColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _TimeframeSelectorBar(
            selected: _selectedTimeframe,
            onSelected: _onTimeframeSelected,
          ),
          Expanded(
            child: AsyncStateView(
              status: _status,
              loadingView: LoadingStateView(
                message: 'Loading ${_selectedTimeframe.interval} candles...',
                useSpinner: true,
              ),
              errorView: ErrorStateView(
                title: 'Chart Unavailable',
                message: _errorMessage,
                onRetry: () => _loadCandles(_selectedTimeframe),
              ),
              emptyView: EmptyStateView(
                icon: Icons.candlestick_chart_rounded,
                title: 'No Candlestick Data',
                message:
                    'No ${_selectedTimeframe.interval} candles returned for $_normalizedSymbol.',
                accentColor: CryptoColors.primary,
                actionLabel: 'Refresh',
                onAction: () => _loadCandles(_selectedTimeframe),
              ),
              contentBuilder: (_) => ValueListenableBuilder<List<Candle>>(
                valueListenable: _candlesNotifier,
                builder: (context, candles, _) {
                  if (candles.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return _CandlestickChartPanel(
                    candles: candles,
                    timeframe: _selectedTimeframe,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  static double? _parseFiniteDouble(dynamic value) {
    if (value is num) {
      final parsed = value.toDouble();
      return parsed.isFinite ? parsed : null;
    }
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      return (parsed != null && parsed.isFinite) ? parsed : null;
    }
    return null;
  }
}

class _TimeframeSelectorBar extends StatelessWidget {
  const _TimeframeSelectorBar({
    required this.selected,
    required this.onSelected,
  });

  final CandleTimeframe selected;
  final ValueChanged<CandleTimeframe> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: const BoxDecoration(
        color: CryptoColors.surfaceElevated,
        border: Border(bottom: BorderSide(color: CryptoColors.border)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final timeframe in CandleTimeframe.values)
            ChoiceChip(
              label: Text(timeframe.interval),
              selected: timeframe == selected,
              onSelected: (_) => onSelected(timeframe),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              labelStyle: TextStyle(
                color: timeframe == selected
                    ? CryptoColors.background
                    : CryptoColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
              backgroundColor: CryptoColors.surface,
              selectedColor: CryptoColors.primary,
              side: BorderSide(
                color: timeframe == selected
                    ? CryptoColors.primary
                    : CryptoColors.border,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
        ],
      ),
    );
  }
}

class _CandlestickChartPanel extends StatelessWidget {
  const _CandlestickChartPanel({
    required this.candles,
    required this.timeframe,
  });

  final List<Candle> candles;
  final CandleTimeframe timeframe;

  @override
  Widget build(BuildContext context) {
    final latest = candles.last;
    final priceBounds = _computeYBounds(candles);
    final bodyWidth = (240.0 / math.max(candles.length, 1)).clamp(3.0, 12.0);
    final xLabelStep = math.max(1, (candles.length / 4).ceil());

    final spots = [
      for (var i = 0; i < candles.length; i++)
        CandlestickSpot(
          x: i.toDouble(),
          open: candles[i].open,
          high: candles[i].high,
          low: candles[i].low,
          close: candles[i].close,
        ),
    ];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _OhlcSummaryStrip(candle: latest),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
              decoration: BoxDecoration(
                color: CryptoColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: CryptoColors.border),
              ),
              child: CandlestickChart(
                duration: Duration.zero,
                CandlestickChartData(
                  candlestickSpots: spots,
                  minX: -0.6,
                  maxX: (candles.length - 1).toDouble() + 0.6,
                  minY: priceBounds.$1,
                  maxY: priceBounds.$2,
                  clipData: const FlClipData.all(),
                  borderData: FlBorderData(
                    show: true,
                    border: const Border(
                      left: BorderSide(color: CryptoColors.border),
                      bottom: BorderSide(color: CryptoColors.border),
                    ),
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
                  candlestickPainter: DefaultCandlestickPainter(
                    candlestickStyleProvider: (spot, _) {
                      final color = spot.isUp
                          ? CryptoColors.primary
                          : CryptoColors.error;
                      return CandlestickStyle(
                        lineColor: color,
                        lineWidth: 1.5,
                        bodyStrokeColor: color,
                        bodyStrokeWidth: 1,
                        bodyFillColor: color,
                        bodyWidth: bodyWidth,
                        bodyRadius: 1.5,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    leftTitles: const AxisTitles(),
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 64,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.min || value == meta.max) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            space: 8,
                            child: Text(
                              Candle.formatPrice(value),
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
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: xLabelStep.toDouble(),
                        getTitlesWidget: (value, meta) {
                          final index = value.round();
                          if (index < 0 || index >= candles.length) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            space: 8,
                            child: Text(
                              _formatAxisTime(candles[index].openTime),
                              style: const TextStyle(
                                color: CryptoColors.textSecondary,
                                fontSize: 10,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  candlestickTouchData: CandlestickTouchData(
                    enabled: true,
                    touchTooltipData: CandlestickTouchTooltipData(
                      getTooltipColor: (_) => CryptoColors.surfaceElevated,
                      tooltipBorder: const BorderSide(
                        color: CryptoColors.border,
                      ),
                      tooltipBorderRadius: BorderRadius.circular(10),
                      getTooltipItems: (painter, touchedSpot, spotIndex) {
                        final text =
                            'O: ${Candle.formatPrice(touchedSpot.open)}\n'
                            'H: ${Candle.formatPrice(touchedSpot.high)}\n'
                            'L: ${Candle.formatPrice(touchedSpot.low)}\n'
                            'C: ${Candle.formatPrice(touchedSpot.close)}';
                        return CandlestickTooltipItem(
                          text,
                          textStyle: const TextStyle(
                            color: CryptoColors.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                            height: 1.35,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  (double, double) _computeYBounds(List<Candle> items) {
    var lowest = items.first.low;
    var highest = items.first.high;
    for (final candle in items) {
      if (candle.low < lowest) lowest = candle.low;
      if (candle.high > highest) highest = candle.high;
    }

    final span = highest - lowest;
    final padding = span > 0 ? span * 0.08 : math.max(highest.abs() * 0.01, 1.0);
    return (lowest - padding, highest + padding);
  }

  String _formatAxisTime(DateTime time) {
    final local = time.toLocal();
    if (timeframe == CandleTimeframe.d1) {
      return '${_twoDigits(local.month)}/${_twoDigits(local.day)}';
    }
    return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}

class _OhlcSummaryStrip extends StatelessWidget {
  const _OhlcSummaryStrip({required this.candle});

  final Candle candle;

  @override
  Widget build(BuildContext context) {
    final accent = candle.isBullish ? CryptoColors.primary : CryptoColors.error;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CryptoColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _OhlcMetric(label: 'O', value: Candle.formatPrice(candle.open)),
          _OhlcMetric(
            label: 'H',
            value: Candle.formatPrice(candle.high),
            valueColor: CryptoColors.primary,
          ),
          _OhlcMetric(
            label: 'L',
            value: Candle.formatPrice(candle.low),
            valueColor: CryptoColors.error,
          ),
          _OhlcMetric(
            label: 'C',
            value: Candle.formatPrice(candle.close),
            valueColor: accent,
          ),
        ],
      ),
    );
  }
}

class _OhlcMetric extends StatelessWidget {
  const _OhlcMetric({
    required this.label,
    required this.value,
    this.valueColor = CryptoColors.textPrimary,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: const TextStyle(
            color: CryptoColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

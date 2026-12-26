import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/market_provider.dart';
import '../services/secret_api_service.dart';
import '../widgets/async_state_view.dart';
import 'compare_screen.dart';

class SecretFeatureScreen extends StatefulWidget {
  const SecretFeatureScreen({
    super.key,
    this.secretApiService,
  });

  final SecretApiService? secretApiService;

  @override
  State<SecretFeatureScreen> createState() => _SecretFeatureScreenState();
}

class _SecretFeatureScreenState extends State<SecretFeatureScreen> {
  late final SecretApiService _apiService =
      widget.secretApiService ?? SecretApiService();
  late final bool _ownsApiService = widget.secretApiService == null;

  ViewStatus _status = ViewStatus.loading;
  dynamic _data;
  String _errorMessage = 'Failed to load secret feature data. Please try again.';
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSecretData());
  }

  Future<void> _loadSecretData() async {
    final requestId = ++_requestId;
    setState(() {
      _status = ViewStatus.loading;
      _errorMessage = 'Failed to load secret feature data. Please try again.';
    });

    try {
      final decoded = await _apiService.fetchSecretData();
      if (!mounted || requestId != _requestId) return;

      if (_isEmptyPayload(decoded)) {
        setState(() {
          _data = null;
          _status = ViewStatus.empty;
        });
        return;
      }

      setState(() {
        _data = decoded;
        _status = ViewStatus.content;
      });
    } on SecretApiException catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _data = null;
        _errorMessage = error.message;
        _status = ViewStatus.error;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _data = null;
        _errorMessage = 'Unexpected error loading secret feature: $error';
        _status = ViewStatus.error;
      });
    }
  }

  static bool _isEmptyPayload(dynamic value) {
    if (value == null) return true;
    if (value is String) return value.trim().isEmpty;
    if (value is Map) return value.isEmpty;
    if (value is List) return value.isEmpty;
    return false;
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
    return AsyncStateView(
      status: _status,
      loadingView: const LoadingStateView(
        message: 'Loading secret feature',
        skeleton: _SecretSkeleton(),
      ),
      errorView: ErrorStateView(
        title: 'Secret Feature Unavailable',
        message: _errorMessage,
        onRetry: _loadSecretData,
      ),
      emptyView: EmptyStateView(
        icon: Icons.lock_open_rounded,
        title: 'No Secret Data',
        message: 'The backend returned an empty response for this feature.',
        accentColor: CryptoColors.secondary,
        actionLabel: 'Refresh',
        onAction: _loadSecretData,
      ),
      contentBuilder: (context) => _SecretResponseView(
        data: _data,
        onRefresh: _loadSecretData,
      ),
    );
  }
}

class _SecretResponseView extends StatelessWidget {
  const _SecretResponseView({
    required this.data,
    required this.onRefresh,
  });

  final dynamic data;
  final VoidCallback onRefresh;

  void _openCompare(BuildContext context) {
    List<String> symbols = const ['BTC/USDT', 'ETH/USDT', 'SOL/USDT'];
    try {
      final tickers = Provider.of<MarketProvider>(
        context,
        listen: false,
      ).tickers;
      if (tickers.isNotEmpty) {
        symbols = tickers.map((t) => t.symbol).toList(growable: false);
      }
    } on ProviderNotFoundException {
      // Fallback to default major pairs when mounted without a provider.
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompareScreen(availableSymbols: symbols),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
      children: [
        _CompareHeroCard(onTap: () => _openCompare(context)),
        const SizedBox(height: 28),
        Row(
          children: [
            const Text(
              'Feature Brief',
              style: TextStyle(
                color: CryptoColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            IconButton(
              onPressed: onRefresh,
              tooltip: 'Refresh',
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.refresh_rounded,
                size: 20,
                color: CryptoColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _DecodedValueCard(value: data),
      ],
    );
  }
}

class _CompareHeroCard extends StatelessWidget {
  const _CompareHeroCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: CryptoColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: CryptoColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.compare_arrows_rounded,
                  color: CryptoColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Compare Coins',
                      style: TextStyle(
                        color: CryptoColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      '7-day % move · two coins, one chart',
                      style: TextStyle(
                        color: CryptoColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                backgroundColor: CryptoColors.primary,
                foregroundColor: CryptoColors.background,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Open Compare'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DecodedValueCard extends StatelessWidget {
  const _DecodedValueCard({required this.value});

  final dynamic value;

  @override
  Widget build(BuildContext context) {
    if (value is Map) {
      final featureText = value['feature'];
      if (value.length == 1 && featureText is String) {
        return _FeatureInstructionCard(text: featureText);
      }

      final entries = value.entries.toList(growable: false);
      return Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            _KeyValueCard(
              label: _humanizeKey(entries[i].key.toString()),
              value: entries[i].value,
            ),
            if (i < entries.length - 1) const SizedBox(height: 12),
          ],
        ],
      );
    }

    if (value is List) {
      return Column(
        children: [
          for (var i = 0; i < value.length; i++) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: CryptoColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CryptoColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: CryptoColors.secondary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        color: CryptoColors.secondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _InlineDecodedValue(value: value[i])),
                ],
              ),
            ),
            if (i < value.length - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }

    if (value is String) {
      return _FeatureInstructionCard(text: value);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CryptoColors.border),
      ),
      child: _InlineDecodedValue(value: value),
    );
  }

  static String _humanizeKey(String raw) {
    final cleaned = raw.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    if (cleaned.isEmpty) return raw;
    return cleaned
        .split(RegExp(r'\s+'))
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }
}

class _FeatureInstructionCard extends StatelessWidget {
  const _FeatureInstructionCard({required this.text});

  final String text;

  List<String> _splitLines(String raw) {
    final cleaned = raw
        .trim()
        .replaceFirst(RegExp(r'^SECRET\s+FEATURE\s*:\s*', caseSensitive: false), '');
    final parts = cleaned
        .split(RegExp(r'(?<=\.)\s+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    return parts.isEmpty ? [cleaned] : parts;
  }

  @override
  Widget build(BuildContext context) {
    final lines = _splitLines(text);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CryptoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: CryptoColors.secondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    lines[i],
                    style: const TextStyle(
                      color: CryptoColors.textPrimary,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
            if (i < lines.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _KeyValueCard extends StatelessWidget {
  const _KeyValueCard({required this.label, required this.value});

  final String label;
  final dynamic value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CryptoColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CryptoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: CryptoColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          _InlineDecodedValue(value: value),
        ],
      ),
    );
  }
}

class _InlineDecodedValue extends StatelessWidget {
  const _InlineDecodedValue({required this.value});

  final dynamic value;

  @override
  Widget build(BuildContext context) {
    if (value == null) {
      return const Text(
        '—',
        style: TextStyle(color: CryptoColors.textSecondary, fontSize: 15),
      );
    }

    if (value is bool) {
      final color = value ? CryptoColors.primary : CryptoColors.error;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          value ? 'Yes' : 'No',
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    if (value is Map) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in value.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.key}: ',
                    style: const TextStyle(
                      color: CryptoColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${entry.value}',
                      style: const TextStyle(
                        color: CryptoColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    if (value is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in value)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• $item',
                style: const TextStyle(
                  color: CryptoColors.textPrimary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ),
        ],
      );
    }

    return SelectableText(
      value.toString(),
      style: const TextStyle(
        color: CryptoColors.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
    );
  }
}

class _SecretSkeleton extends StatelessWidget {
  const _SecretSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        ShimmerBox(height: 144, borderRadius: 20),
        SizedBox(height: 28),
        ShimmerBox(height: 18, width: 120, borderRadius: 6),
        SizedBox(height: 12),
        ShimmerBox(height: 150, borderRadius: 18),
      ],
    );
  }
}

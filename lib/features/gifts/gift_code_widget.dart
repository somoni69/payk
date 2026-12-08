import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/models/models.dart';

/// QR и 6 цифр подарка (сертификата или личного подарка) на 60 секунд:
/// - обновляется сам по истечении TTL, пока экран открыт и приложение на переднем плане;
/// - в фоне запросы не шлёт;
/// - на 409 (подарок использован/выдан/заменён/отменён/истёк) вызывает [onClosed].
class GiftCodeWidget extends ConsumerStatefulWidget {
  const GiftCodeWidget({
    super.key,
    required this.giftId,
    required this.onClosed,
    this.loader,
    this.nowProvider,
  });

  final int giftId;
  final VoidCallback onClosed;

  /// Загрузчик кода (для личного подарка); по умолчанию `POST /me/gifts/{id}/code`.
  final Future<CashierCode> Function()? loader;
  final DateTime Function()? nowProvider;

  @override
  ConsumerState<GiftCodeWidget> createState() => _GiftCodeWidgetState();
}

class _GiftCodeWidgetState extends ConsumerState<GiftCodeWidget>
    with WidgetsBindingObserver {
  Timer? _clock;
  CashierCode? _code;
  DateTime? _deadline;
  int _ttl = 60;
  String? _error;
  var _loading = false;
  var _inFlight = false;
  late var _foreground =
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
      AppLifecycleState.resumed;

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  Future<void> _setWakeLock(bool enabled) async {
    if (kIsWeb) return;
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_setWakeLock(true));
    _fetchCode();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      final deadline = _deadline;
      if (_foreground &&
          deadline != null &&
          _error == null &&
          !_loading &&
          _now().isAfter(deadline)) {
        _fetchCode();
      }
    });
  }

  @override
  void didUpdateWidget(covariant GiftCodeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.giftId != widget.giftId) {
      _code = null;
      _deadline = null;
      _error = null;
      _fetchCode();
    }
  }

  @override
  void dispose() {
    unawaited(_setWakeLock(false));
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    _foreground = active;
    unawaited(_setWakeLock(active));
    if (!active || !mounted) return;
    setState(() {});
    final deadline = _deadline;
    if (deadline != null &&
        _error == null &&
        !_loading &&
        _now().isAfter(deadline)) {
      _fetchCode();
    }
  }

  Future<void> _fetchCode() async {
    if (_inFlight) return;
    _inFlight = true;
    if (mounted) setState(() => _loading = true);
    try {
      final data = await (widget.loader != null
          ? widget.loader!()
          : ref.read(giftsApiProvider).code(widget.giftId));
      final received = _now();
      ServerClock.noteServerDateTime(data.issuedAt, receivedAt: received);
      if (!mounted) return;
      final ttl = data.ttl < 5 ? 5 : data.ttl;
      setState(() {
        _code = data;
        _ttl = ttl;
        _deadline = received.add(Duration(seconds: ttl));
        _error = null;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _code = null;
        _deadline = null;
        _error = errorText(err);
        _loading = false;
      });
      if (err is ApiException && err.status == 409) {
        widget.onClosed();
      }
    } finally {
      _inFlight = false;
      if (mounted && _loading) {
        setState(() => _loading = false);
      }
    }
  }

  String _formatDigits(String digits) {
    if (digits.length <= 4) return digits;
    final half = (digits.length / 2).ceil();
    return '${digits.substring(0, half)} ${digits.substring(half)}';
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);

    if (_error != null && _code == null) {
      return Container(
        key: const ValueKey('gift-code-error'),
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PaykColors.surfaceNested,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PaykColors.border),
        ),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: PaykColors.danger,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _fetchCode,
              child: Text(tr(locale, 'common.retry')),
            ),
          ],
        ),
      );
    }

    final now = _now();
    final leftMs = _deadline == null
        ? 0
        : _deadline!.difference(now).inMilliseconds;
    final leftSec = leftMs <= 0 ? 0 : (leftMs / 1000).ceil().clamp(0, _ttl);
    final progress = _ttl > 0 ? (leftSec / _ttl).clamp(0.0, 1.0) : 0.0;
    final stale = _loading || (_code != null && leftMs <= 0);
    final fadeDuration = PaykMotion.duration(context, PaykMotion.fast);

    return Padding(
      key: const ValueKey('gift-code-widget'),
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          Text(
            tr(locale, 'gifts.showCode'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: PaykColors.border),
            ),
            child: SizedBox(
              width: 210,
              height: 210,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_code != null)
                    AnimatedOpacity(
                      opacity: stale ? 0.35 : 1.0,
                      duration: fadeDuration,
                      child: RepaintBoundary(
                        child: QrImageView(
                          key: const ValueKey('gift-qr'),
                          data: _code!.qr,
                          size: 210,
                          backgroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: PaykColors.surfaceNested,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  if (stale || _code == null)
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: PaykColors.primary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedOpacity(
            opacity: stale ? 0.35 : 1.0,
            duration: fadeDuration,
            child: Text(
              _code != null ? _formatDigits(_code!.code) : '••• •••',
              key: const ValueKey('gift-digits'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: 2.2,
                color: PaykColors.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 38,
                height: 38,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 3.2,
                      strokeCap: StrokeCap.round,
                      backgroundColor: PaykColors.border,
                      color: PaykColors.primary,
                    ),
                    Text(
                      _loading ? '…' : '$leftSec',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PaykColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _code != null && !_loading
                    ? tr(locale, 'gifts.codeRenew', {'s': '$leftSec'})
                    : tr(locale, 'code.updating'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: PaykColors.textSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

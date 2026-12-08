import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/birth_date_fields.dart';
import '../../core/widgets/payk_page.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/providers.dart';
import 'gifts_screen.dart';

/// Собирает `ГГГГ-ММ-ДД` из полей или возвращает `null`, если дата не существует (31 февраля)
/// или находится в будущем.
String? buildValidPassportBirthIso({
  required String day,
  required int? month,
  required String year,
  DateTime? now,
}) {
  final d = int.tryParse(day.trim());
  final m = month;
  final y = int.tryParse(year.trim());
  if (d == null || m == null || y == null || y < 1900) return null;
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final dt = DateTime.utc(y, m, d);
  if (dt.year != y || dt.month != m || dt.day != d) return null;
  final ref = (now ?? DateTime.now()).toUtc();
  if (dt.isAfter(ref)) return null;
  return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

/// Экран «Исправить дату рождения» (`/birthday/date`) — открывается по кнопке `fix_date`
/// карточки У3 («Дата в паспорте не совпала с профилем»).
class FixBirthDateScreen extends ConsumerStatefulWidget {
  const FixBirthDateScreen({super.key, this.nowProvider});

  final DateTime Function()? nowProvider;

  @override
  ConsumerState<FixBirthDateScreen> createState() => _FixBirthDateScreenState();
}

class _FixBirthDateScreenState extends ConsumerState<FixBirthDateScreen> {
  final _dayCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  int? _month;
  var _filled = false;
  var _busy = false;
  String? _error;
  FixDateResult? _done;

  @override
  void initState() {
    super.initState();
    _dayCtrl.addListener(_onFieldChanged);
    _yearCtrl.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _dayCtrl.removeListener(_onFieldChanged);
    _yearCtrl.removeListener(_onFieldChanged);
    _dayCtrl.dispose();
    _yearCtrl.dispose();
    super.dispose();
  }

  void _prefillIfNeeded(String? birthDate) {
    if (_filled || birthDate == null || birthDate.isEmpty) return;
    final parts = birthDate.split('-');
    if (parts.length != 3) return;
    _filled = true;
    _yearCtrl.text = parts[0];
    _month = int.tryParse(parts[1]);
    final dayNum = int.tryParse(parts[2]);
    _dayCtrl.text = dayNum != null ? '$dayNum' : '';
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: PaykColors.sheet,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PaykColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PaykColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PaykColors.primary, width: 1.5),
      ),
    );
  }

  Future<void> _submit() async {
    final locale = ref.read(localeProvider);
    setState(() => _error = null);
    final iso = buildValidPassportBirthIso(
      day: _dayCtrl.text,
      month: _month,
      year: _yearCtrl.text,
      now: widget.nowProvider?.call(),
    );
    if (iso == null) {
      setState(() => _error = tr(locale, 'bdate.invalid'));
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    try {
      final result = await ref.read(birthdayApiProvider).fixDate(iso);
      if (!mounted) return;
      ref.invalidate(meProvider);
      setState(() {
        _done = result;
        _busy = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = errorText(err);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final me = ref.watch(meProvider).asData?.value;
    _prefillIfNeeded(me?.member.birthDate);

    final done = _done;
    if (done != null) {
      final issued = done.isIssued;
      return Scaffold(
        backgroundColor: PaykColors.canvas,
        appBar: buildPaykAppBar(
          context,
          title: tr(locale, 'bdate.title'),
          backTooltip: tr(locale, 'common.back'),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              key: ValueKey('bdate-done-${done.result}'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
              decoration: BoxDecoration(
                color: PaykColors.sheet,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: PaykColors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: PaykColors.brandSoft,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      issued
                          ? Icons.card_giftcard_rounded
                          : Icons.event_available_rounded,
                      size: 32,
                      color: PaykColors.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    issued
                        ? tr(locale, 'bdate.issued')
                        : tr(locale, 'bdate.fixed', {'date': done.date}),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                  if (issued) ...[
                    const SizedBox(height: 8),
                    Text(
                      tr(locale, 'bdate.issuedText'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        height: 1.4,
                        color: PaykColors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: ValueKey(issued ? 'bdate-to-gifts' : 'bdate-back'),
                      onPressed: () {
                        if (issued) {
                          final router = GoRouter.maybeOf(context);
                          if (router != null) {
                            router.push('/gifts');
                          } else {
                            PaykMotion.push<void>(
                              context,
                              '/gifts',
                              fallback: () => const GiftsScreen(),
                            );
                          }
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        tr(locale, issued ? 'bdate.toGifts' : 'bdate.done'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final canSubmit =
        !_busy &&
        _dayCtrl.text.trim().isNotEmpty &&
        _month != null &&
        _yearCtrl.text.trim().length == 4;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildPaykAppBar(
        context,
        title: tr(locale, 'bdate.title'),
        backTooltip: tr(locale, 'common.back'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Text(
              tr(locale, 'bdate.text'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                height: 1.45,
                color: PaykColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            BirthDateFields(
              day: _dayCtrl,
              month: _month,
              year: _yearCtrl,
              locale: locale,
              onMonth: (val) => setState(() => _month = val),
              dayLabel: tr(locale, 'bdate.day'),
              monthLabel: tr(locale, 'bdate.month'),
              yearLabel: tr(locale, 'bdate.year'),
              enabled: !_busy,
              decoration: _decoration,
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Container(
                key: const ValueKey('bdate-error'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PaykColors.expenseSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.danger,
                    height: 1.35,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('bdate-save'),
              onPressed: canSubmit ? _submit : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(tr(locale, 'bdate.save')),
            ),
          ],
        ),
      ),
    );
  }
}

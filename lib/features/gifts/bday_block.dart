import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../chats/store_chat_screen.dart';
import '../profile/profile_screen.dart';
import 'gifts_screen.dart';

/// Что происходит с подарком окна, которое идёт сейчас, — одной строкой.
String bdayBlockLine(String locale, GiftView cert) {
  String choose() =>
      tr(locale, 'bday.inWindow', {'date': formatGiftDate(cert.chooseUntil)});
  String inUse() =>
      tr(locale, 'gifts.inUse', {'date': formatGiftDate(cert.validTo)});
  return switch (cert.status) {
    'hidden' when cert.checking => tr(locale, 'gifts.checking'),
    'hidden' when cert.canOpen => choose(),
    'issued' when cert.chosen != null => inUse(),
    'issued' when cert.canChoose => choose(),
    'hidden' || 'issued' => tr(locale, 'gifts.chooseOver'),
    'in_use' => inUse(),
    'used' => tr(locale, 'gifts.used'),
    'auto' => tr(locale, 'gifts.auto', {
      'bonus': formatMoneyAuto(cert.autoBonus),
    }),
    'replaced' => tr(locale, 'gifts.replaced'),
    'cancelled' => tr(locale, 'gifts.cancelled'),
    _ => tr(locale, 'gifts.expired'),
  };
}

/// Блок «Подарок ко дню рождения» в разделе магазина — весь год: дата, сколько
/// до неё дней, варианты и «Подтвердить дату». В дни подарка ведёт в «Мои
/// подарки». Подарок выключен или ошибка — блока нет.
class BdayBlock extends ConsumerStatefulWidget {
  const BdayBlock({super.key, required this.locale});

  final String locale;

  @override
  ConsumerState<BdayBlock> createState() => _BdayBlockState();
}

class _BdayBlockState extends ConsumerState<BdayBlock> {
  BirthdayBlock? _data;
  var _asking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    BirthdayBlock? data;
    try {
      data = await ref.read(birthdayApiProvider).block();
    } catch (_) {}
    if (mounted) setState(() => _data = data);
  }

  Future<void> _verify() async {
    if (_asking) return;
    HapticFeedback.lightImpact();
    setState(() => _asking = true);
    try {
      final res = await ref.read(birthdayApiProvider).ask();
      if (!mounted) return;
      setState(() => _asking = false);
      await PaykMotion.push<void>(
        context,
        '/chats/${res.threadId}',
        fallback: () => StoreChatScreen(threadId: res.threadId),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _asking = false);
      showPaykMessage(context, errorText(err));
    }
    if (mounted) await _load();
  }

  Future<void> _open(String route, Widget Function() screen) async {
    HapticFeedback.lightImpact();
    await PaykMotion.push<void>(context, route, fallback: screen);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null || !data.enabled) return const SizedBox.shrink();
    final locale = widget.locale;
    final bday = data.bday;
    final cert = data.cert;

    const note = TextStyle(
      fontFamily: 'Inter',
      fontSize: 13,
      height: 1.4,
      color: PaykColors.textSecondary,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    final String line;
    if (bday == null) {
      line = tr(locale, 'bday.noDate');
    } else if (cert != null) {
      line = bdayBlockLine(locale, cert);
    } else if (data.daysLeft == 0) {
      line = tr(locale, 'bday.today');
    } else {
      line = tr(locale, 'bday.daysLeft', {
        'n': '${data.daysLeft < 0 ? 0 : data.daysLeft}',
      });
    }

    final VoidCallback? onTap = bday == null
        ? () => _open('/profile/details', () => const ProfileDetailsScreen())
        : cert != null
        ? () => _open('/gifts', () => const GiftsScreen())
        : null;

    final from = data.windowFrom;
    final until = data.windowTo;

    final card = Container(
      key: const ValueKey('bday-block'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.brandSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PaykColors.primary.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Gift3dIcon(size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        tr(locale, 'gifts.title'),
                        if (bday != null) formatGiftDate(bday),
                      ].join(' · '),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line,
                      key: const ValueKey('bday-block-line'),
                      style: note.copyWith(
                        fontSize: 14,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: PaykColors.primary,
                  size: 24,
                ),
            ],
          ),
          if (bday != null) ...[
            for (final option in data.options) ...[
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: giftOptionName(
                        nameTj: option.nameTj,
                        nameRu: option.nameRu,
                        locale: locale,
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                    TextSpan(text: ' — ${giftOptionTerms(locale, option)}'),
                  ],
                ),
                style: note.copyWith(fontSize: 14),
              ),
            ],
            if (cert == null && from != null && until != null) ...[
              const SizedBox(height: 10),
              Text(
                [
                  tr(locale, 'bday.window', {
                    'from': formatGiftDate(from),
                    'until': formatGiftDate(until),
                  }),
                  if (data.autoBonus > 0)
                    tr(locale, 'bday.autoHint', {
                      'bonus': formatMoneyAuto(data.autoBonus),
                    }),
                ].join(' · '),
                style: note,
              ),
            ],
            if (cert != null) ...[
              const SizedBox(height: 10),
              Text(
                tr(locale, 'home.giftOpen'),
                style: note.copyWith(
                  fontWeight: FontWeight.w700,
                  color: PaykColors.primary,
                ),
              ),
            ] else if (data.checking || data.verified) ...[
              const SizedBox(height: 10),
              Text(
                tr(locale, data.checking ? 'gifts.checking' : 'bday.verified'),
                style: note.copyWith(
                  fontWeight: FontWeight.w600,
                  color: data.checking
                      ? PaykColors.textSecondary
                      : PaykColors.success,
                ),
              ),
            ],
            if (cert == null && data.canVerify) ...[
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('bday-block-verify'),
                onPressed: _asking ? null : _verify,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(tr(locale, 'bday.verify')),
              ),
            ],
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: onTap == null
          ? card
          : PaykPressable(
              scaleDown: PaykMotion.scaleSubtle,
              onTap: onTap,
              child: card,
            ),
    );
  }
}

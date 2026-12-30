import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../data/providers.dart';
import '../chats/store_chat_screen.dart';
import 'cake_order_block.dart';
import 'gifts_screen.dart';

/// Карточка подарка ко дню рождения на главном экране (`account.gift != null`).
class HomeGiftCard extends ConsumerStatefulWidget {
  const HomeGiftCard({
    super.key,
    required this.gift,
    required this.locale,
  });

  final GiftView gift;
  final String locale;

  @override
  ConsumerState<HomeGiftCard> createState() => _HomeGiftCardState();
}

class _HomeGiftCardState extends ConsumerState<HomeGiftCard> {
  var _asking = false;

  void _openGifts() {
    HapticFeedback.lightImpact();
    PaykMotion.push<void>(
      context,
      '/gifts',
      fallback: () => const GiftsScreen(),
    );
  }

  void _openChat(int threadId) {
    HapticFeedback.lightImpact();
    PaykMotion.push<void>(
      context,
      '/chats/$threadId',
      fallback: () => StoreChatScreen(threadId: threadId),
    );
  }

  Future<void> _askPassport() async {
    if (_asking) return;
    HapticFeedback.lightImpact();
    setState(() => _asking = true);
    try {
      final res = await ref.read(birthdayApiProvider).ask();
      if (!mounted) return;
      setState(() => _asking = false);
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.push('/chats/${res.threadId}');
      } else {
        _openChat(res.threadId);
      }
    } catch (err) {
      if (!mounted) return;
      setState(() => _asking = false);
      showPaykMessage(context, errorText(err));
      if (err is ApiException &&
          (err.code == 'no_hidden_gift' || err.code == 'check_pending')) {
        ref.invalidate(meProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final gift = widget.gift;
    final locale = widget.locale;

    final chosen = gift.chosen;
    final String line;
    String? sub;
    if (gift.status == 'hidden') {
      line = tr(
        locale,
        gift.checking
            ? 'gifts.checking'
            : gift.canOpen
            ? 'gifts.hidden'
            : 'gifts.chooseOver',
      );
    } else if (gift.status == 'used') {
      line = tr(locale, 'gifts.used');
    } else if (gift.status == 'replaced') {
      line = tr(locale, 'gifts.replaced');
    } else if (gift.status == 'auto') {
      line = tr(locale, 'gifts.auto', {
        'bonus': formatMoneyAuto(gift.autoBonus),
      });
    } else if (chosen != null) {
      line = giftOptionName(
        nameTj: chosen.nameTj,
        nameRu: chosen.nameRu,
        locale: locale,
      );
      sub = gift.status == 'in_use'
          ? tr(locale, 'gifts.inUse', {'date': formatGiftDate(gift.validTo)})
          : tr(locale, 'gifts.until', {
              'date': formatGiftDate(gift.validTo),
              'left': giftLeftText(locale, gift),
            });
    } else {
      sub = gift.canChoose
          ? tr(locale, 'gifts.chooseHome', {
              'date': formatGiftDate(gift.chooseUntil),
            })
          : gift.autoBonus > 0
          ? tr(locale, 'gifts.autoSoon', {
              'date': formatGiftNextDay(gift.chooseUntil),
              'bonus': formatMoneyAuto(gift.autoBonus),
            })
          : tr(locale, 'gifts.chooseOver');
      final names = [
        for (final o in gift.options)
          giftOptionName(nameTj: o.nameTj, nameRu: o.nameRu, locale: locale),
      ].where((s) => s.isNotEmpty).toList();
      line = names.join(' ${tr(locale, 'gifts.or')} ');
    }

    final canOpenGift =
        gift.isChosenLive || (gift.status == 'issued' && gift.canChoose);
    final cakeOrder = gift.cakeOrder;
    final isHidden = gift.status == 'hidden';

    final headerRow = Row(
      children: [
        const Gift3dIcon(size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(locale, 'gifts.title'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: PaykColors.textPrimary,
                ),
              ),
              if (line.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  line,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                    color: PaykColors.textPrimary,
                  ),
                ),
              ],
              if (sub != null) ...[
                const SizedBox(height: 3),
                Text(
                  sub,
                  key: const ValueKey('home-gift-until'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (cakeOrder != null && cakeOrder.isLive) ...[
                const SizedBox(height: 3),
                Text(
                  tr(locale, 'cake.home', {
                    'date': cakeDay(cakeOrder.visitDate),
                    'time': cakeOrder.visitTime,
                  }),
                  key: const ValueKey('home-gift-cake'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.textPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 6),
        const Icon(
          Icons.chevron_right_rounded,
          color: PaykColors.primary,
          size: 24,
        ),
      ],
    );

    if (isHidden) {
      return Container(
        key: const ValueKey('home-gift-card'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PaykColors.brandSoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: PaykColors.primary.withValues(alpha: 0.22),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: _openGifts,
              borderRadius: BorderRadius.circular(12),
              child: headerRow,
            ),
            if (gift.checking) ...[
              if (gift.threadId != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const ValueKey('home-gift-to-chat'),
                  onPressed: () => _openChat(gift.threadId!),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: PaykColors.primary,
                    side: BorderSide(
                      color: PaykColors.primary.withValues(alpha: 0.35),
                    ),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: Text(tr(locale, 'gifts.toChat')),
                ),
              ],
            ] else if (gift.canOpen) ...[
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('home-gift-get'),
                onPressed: _asking ? null : _askPassport,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _asking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(tr(locale, 'gifts.get')),
              ),
            ],
          ],
        ),
      );
    }

    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      onTap: _openGifts,
      child: Container(
        key: const ValueKey('home-gift-card'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PaykColors.brandSoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: PaykColors.primary.withValues(alpha: 0.22),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            headerRow,
            if (canOpenGift) ...[
              const SizedBox(height: 10),
              Text(
                tr(locale, 'home.giftOpen'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

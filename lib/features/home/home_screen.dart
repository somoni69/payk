import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/birthday.dart';
import '../../core/format.dart';
import '../../core/formats.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/size_offers_logic.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/google_widgets.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_avatar.dart';
import '../../core/widgets/screen_skeletons.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_config.dart';
import '../../data/jobs/jobs_providers.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../code/client_code_screen.dart';
import '../gifts/home_gift_card.dart';
import '../jobs/jobs_home_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../raffles/raffles_screen.dart';
import '../sizes/size_offers_screen.dart';
import '../sizes/sizes_screen.dart';
import '../store/almosi_store_screen.dart';
import 'home_header.dart';
import 'loyalty_card.dart';
import 'status_growth_card.dart';

/// Главный экран мобильного приложения Payk в стиле UDC (Milestone 2):
/// - Фиолетовая шапка с градиентом #9F72E7 -> #8574E6 и скруглением 24 dp.
/// - Круглый аватар пользователя 48x48 dp с рамкой.
/// - Персонализированное приветствие «Привет, [Имя]!» и подзаголовок «С возвращением!».
/// - Полупрозрачные кнопки QR-сканера и уведомлений (колокольчик).
/// - Карточки быстрого доступа: «QR-код», «Мои компании», «Мои сертификаты».
/// - Корректная интеграция с Riverpod (`meProvider`, `messagesProvider`, баланс, сессия).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: ColoredBox(
        color: PaykColors.canvas,
        child: AsyncView(
          value: ref.watch(meProvider),
          onRetry: () => ref.invalidate(meProvider),
          loading: const HomeSkeleton(),
          data: (account) =>
              _HomeBody(account: account, locale: ref.watch(localeProvider)),
        ),
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody({required this.account, required this.locale});

  final Account account;
  final String locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = account.member;
    final wallet = account.wallet;

    return RefreshIndicator(
      color: PaykColors.violet,
      backgroundColor: Colors.white,
      edgeOffset: MediaQuery.paddingOf(context).top,
      displacement: 28,
      onRefresh: () async {
        ref.invalidate(meProvider);
        ref.invalidate(rafflesPreviewProvider);
        ref.invalidate(jobsStateProvider);
        try {
          await ref.read(meProvider.future);
        } catch (_) {}
      },
      child: ListView(
        padding: EdgeInsets.zero,
        scrollCacheExtent: const ScrollCacheExtent.pixels(420),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        children: [
          // 1. Фиолетовая шапка UDC с аватаром, кнопками и быстрыми действиями
          RepaintBoundary(
            child: HomeHeader(
              account: account,
              locale: locale,
              activePromoCodes:
                  ref.watch(rafflesPreviewProvider).asData?.value?.effectiveTickets,
              onProfileTap: () => PaykMotion.push<void>(
                context,
                '/profile/details',
                fallback: () => const ProfileDetailsScreen(),
              ),
              onScannerTap: () => PaykMotion.push<void>(
                context,
                '/code',
                fallback: () => const ClientCodeScreen(),
              ),
              onNotificationsTap: () => _openMessages(context, ref, locale),
              onCodeTap: () => PaykMotion.push<void>(
                context,
                '/code',
                fallback: () => const ClientCodeScreen(),
              ),
              onCompaniesTap: () => _openCompaniesModal(context, account, locale),
              onCertificatesTap: () => PaykMotion.push<void>(
                context,
                '/raffles',
                fallback: () => const RafflesScreen(),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Системные уведомления (приостановка программы, долг, подарок на ДР)
          if (!account.programEnabled)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _Notice(
                title: tr(locale, 'home.paused'),
                body: tr(locale, 'home.pausedText'),
              ),
            ),

          if (wallet.debt > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _Notice(
                title: tr(locale, 'home.debtTitle', {
                  'amount': formatMoney(-wallet.debt),
                }),
                body: tr(locale, 'home.debtText'),
              ),
            ),

          if (account.gift == null)
            if (_gift(member, wallet) case final gift?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _Notice(
                  title: tr(locale, 'home.giftTitle'),
                  body: tr(locale, 'home.giftBodyDynamic', {
                    'amount': formatMoney(
                      gift.amount.toDouble(),
                      decimals: false,
                    ),
                    'from': formatShortDate(gift.from),
                    'until': formatShortDate(gift.until),
                    'mins': [
                      for (final fmt in account.activeFormats)
                        '${tr(locale, 'format.$fmt')} — ${formatMoney(gift.minFor(fmt).toDouble(), decimals: false)}',
                    ].join(', '),
                  }),
                ),
              ),

          // 1. Карта статуса и магазина «Алмоси»: при нажатии открывает направления магазина
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LoyaltyCard(
              member: member,
              wallet: wallet,
              locale: locale,
              tiers: account.tierCount,
              formats: account.formats,
              onTap: () => _openAlmosi(context),
            ),
          ),

          if (account.staff) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _StaffTerms(
                account: account,
                locale: locale,
                onTap: () => _openAlmosi(context),
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Компактная подсказка по росту статуса до следующего уровня
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: StatusGrowthCard(
              wallet: wallet,
              locale: locale,
              tierCount: account.tierCount,
              compact: true,
              onTap: () => _openAlmosi(context),
            ),
          ),

          const SizedBox(height: 14),

          if (account.gift case final gift?) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: HomeGiftCard(gift: gift, locale: locale),
            ),
            const SizedBox(height: 14),
          ],

          if (account.coupon case final coupon?) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _BirthdayCouponCard(
                coupon: coupon,
                formats: account.formats,
                locale: locale,
              ),
            ),
            const SizedBox(height: 14),
          ],
          if ((member.birthDate == null || member.birthDate!.isEmpty) &&
              (member.dobBonus ?? 0) > 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _DobPromptCard(
                locale: locale,
                bonus: member.dobBonus!,
                onTap: () => showEditProfileSheet(context, ref, member),
              ),
            ),
            const SizedBox(height: 14),
          ],

          _HomeRaffleSection(locale: locale),

          _HomeOffersSection(locale: locale),

          if (isSizesEmpty(member))
            _SizesHintCard(member: member, locale: locale),

          // 2. Карточка «Дӯстонро даъват кунед» (реферальный код и шаринг)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: RepaintBoundary(
              child: _InviteFriendsCard(member: member, locale: locale),
            ),
          ),

          const SizedBox(height: 14),

          // 3. Плитка переключателя «Огоҳиномаҳо» (уведомления)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: RepaintBoundary(
              child: _NotificationToggleCard(
                initialValue: member.messages,
                locale: locale,
              ),
            ),
          ),

          // 4. Плитка раздела «Вакансии» (видна, только когда владелец сети включил раздел)
          if (ref.watch(jobsEnabledProvider)) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: RepaintBoundary(
                child: _HomeJobsTile(locale: locale),
              ),
            ),
          ],

          const SizedBox(height: 96),
        ],
      ),
    );
  }
}

/// Сотрудник сети: метка и его кэшбэк по отделам (ставки прислал сервер).
class _StaffTerms extends StatelessWidget {
  const _StaffTerms({
    required this.account,
    required this.locale,
    required this.onTap,
  });

  final Account account;
  final String locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rates = [
      for (final format in account.activeFormats)
        '${tr(locale, 'format.$format')}\u00A0${formatPercent(account.wallet.rates.byFormat(format).earn)}',
    ].join(' · ');
    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      onTap: onTap,
      child: Container(
        key: const ValueKey('home-staff-terms'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PaykColors.brandSoft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: PaykColors.primary.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(locale, 'home.staff', {
                      'store': account.store.isNotEmpty
                          ? account.store
                          : 'MSX Алмоси',
                    }),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: PaykColors.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr(locale, 'home.staffRates', {'rates': rates}),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      height: 1.35,
                      color: PaykColors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: PaykColors.primary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeJobsTile extends StatelessWidget {
  const _HomeJobsTile({required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context) {
    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      onTap: () {
        HapticFeedback.lightImpact();
        PaykMotion.push<void>(
          context,
          '/jobs',
          fallback: () => const JobsHomeScreen(),
        );
      },
      child: Container(
        key: const ValueKey('home-jobs-tile'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PaykColors.border),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1A1D29).withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: PaykColors.brandSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: const Person3dIcon(size: 40),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(locale, 'home.jobs'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr(locale, 'home.jobsText'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      color: PaykColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: PaykColors.textMuted,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}

/// Главная: карточка активного розыгрыша «У вас N билетов» (счётчик, не список)
/// или подсказка «Чек от N смн — промокод» со ссылкой на «Мои промокоды» (ТЗ 02.12.2026).
class _HomeRaffleSection extends ConsumerWidget {
  const _HomeRaffleSection({required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(rafflesPreviewProvider).asData?.value;
    final current = data?.current;
    if (data == null || current == null || !current.isActive) {
      return const SizedBox.shrink();
    }

    final tickets = data.effectiveTickets;
    final ticketUnit = locale == 'tj'
        ? 'билет'
        : plural(tickets, 'билет', 'билета', 'билетов');
    final title = tickets > 0
        ? tr(locale, 'raffle.ticketsCount', {
            'n': '$tickets',
            'unit': ticketUnit,
          })
        : tr(locale, 'raffle.homeTitle', {'title': current.title});
    final subtitle = tickets > 0
        ? current.title
        : tr(locale, 'raffle.homeHint', {
            'amount': formatMoneyAuto(current.minStep),
          });

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: RepaintBoundary(
        child: PaykPressable(
          scaleDown: PaykMotion.scaleSubtle,
          onTap: () {
            HapticFeedback.lightImpact();
            PaykMotion.push<void>(
              context,
              '/raffles',
              fallback: () => const RafflesScreen(),
            );
          },
          child: Container(
            key: const ValueKey('home-raffle'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PaykColors.brandSoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: PaykColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                const Ticket3dIcon(size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        key: tickets > 0
                            ? const ValueKey('home-raffle-tickets')
                            : null,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: PaykColors.textPrimary,
                          height: 1.25,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: PaykColors.textSecondary,
                          height: 1.3,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: PaykColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Активный купон ко дню рождения. Применяется в окне оплаты.
class _BirthdayCouponCard extends StatelessWidget {
  const _BirthdayCouponCard({
    required this.coupon,
    required this.locale,
    this.formats,
  });

  final BirthdayCoupon coupon;
  final List<String>? formats;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final until = DateTime.tryParse(coupon.validTo);
    final mins = [
      for (final fmt in usedFormats(formats))
        if (couponMinBill(coupon, fmt) case final value?) (fmt, value),
    ];
    return Container(
      key: const ValueKey('birthday-coupon-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F5FB),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEBE9F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(locale, 'home.couponTitle'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              formatMoney(coupon.amount),
              if (until != null)
                tr(locale, 'home.couponUntil', {
                  'date': formatShortDate(until),
                }),
            ].join(' · '),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaykColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          for (final (fmt, value) in mins)
            Text(
              tr(locale, 'home.couponMin', {
                'format': tr(locale, 'format.$fmt'),
                'amount': formatMoney(value),
              }),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: PaykColors.textSecondary,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            tr(locale, 'home.couponHint'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: PaykColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DobPromptCard extends StatelessWidget {
  const _DobPromptCard({
    required this.locale,
    required this.bonus,
    required this.onTap,
  });

  final String locale;
  final double bonus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PaykPressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F5FB),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFEBE9F2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(locale, 'home.dobPrompt', {'bonus': '+${formatMoney(bonus)}'}),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(locale, 'home.dobPromptText'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: PaykColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 2. Карточка «Дӯстонро даъват кунед»: приглашение друзей, реферальный код и шаринг
class _InviteFriendsCard extends StatelessWidget {
  const _InviteFriendsCard({required this.member, required this.locale});

  final Member member;
  final String locale;

  Future<void> _share(BuildContext context, String code) async {
    HapticFeedback.lightImpact();
    final text = ApiConfig.referralShareText(code: code);
    try {
      final res = await SharePlus.instance.share(ShareParams(text: text));
      if (res.status == ShareResultStatus.unavailable && context.mounted) {
        await Clipboard.setData(ClipboardData(text: code));
        if (context.mounted) {
          showPaykMessage(context, tr(locale, 'friends.copied'));
        }
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: code));
      if (context.mounted) {
        showPaykMessage(context, tr(locale, 'friends.copied'));
      }
    }
  }

  Future<void> _copyLink(BuildContext context, String link) async {
    HapticFeedback.lightImpact();
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) {
      showPaykMessage(context, tr(locale, 'friends.linkCopied'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawCode = member.referralCode.trim();
    final code = rawCode.isNotEmpty ? rawCode : 'SO-4654';
    final link = ApiConfig.referralLink(
      code: code,
      serverLink: member.referralLink,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F5FB),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEBE9F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(locale, 'home.inviteFriends'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: PaykColors.textPrimary,
              height: 1.3,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: PaykPressable(
                    scaleDown: PaykMotion.scaleSubtle,
                    child: Container(
                      key: const ValueKey('home-referral-link'),
                      constraints: const BoxConstraints(minHeight: 50),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: PaykColors.border),
                      ),
                      alignment: Alignment.centerLeft,
                      child: InviteLinkDisplay(
                        link: link,
                        semanticsLabel: tr(locale, 'home.inviteCopy'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        onCopy: () => _copyLink(context, link),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                PaykPressable(
                  scaleDown: PaykMotion.scaleIcon,
                  onTap: () => _share(context, code),
                  child: Container(
                    width: 50,
                    constraints: const BoxConstraints(minHeight: 50),
                    decoration: BoxDecoration(
                      color: PaykColors.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 3. Плитка переключателя «Огоҳиномаҳо»: включение/выключение уведомлений
class _NotificationToggleCard extends ConsumerStatefulWidget {
  const _NotificationToggleCard({
    required this.initialValue,
    required this.locale,
  });

  final bool initialValue;
  final String locale;

  @override
  ConsumerState<_NotificationToggleCard> createState() =>
      _NotificationToggleCardState();
}

class _NotificationToggleCardState
    extends ConsumerState<_NotificationToggleCard> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = widget.initialValue;
  }

  @override
  void didUpdateWidget(covariant _NotificationToggleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      _enabled = widget.initialValue;
    }
  }

  Future<void> _toggle(bool value) async {
    HapticFeedback.selectionClick();
    setState(() => _enabled = value);
    try {
      await ref.read(sessionProvider.notifier).setMessages(value);
      ref.invalidate(meProvider);
    } catch (_) {
      if (mounted) setState(() => _enabled = !value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F5FB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEBE9F2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr(widget.locale, 'home.notificationsPrompt'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.0,
                fontWeight: FontWeight.w600,
                color: PaykColors.textPrimary,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Transform.scale(
            scale: 0.9,
            child: Switch.adaptive(
              value: _enabled,
              activeThumbColor: Colors.white,
              activeTrackColor: PaykColors.primary,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: const Color(0xFFD1D1D6),
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
              onChanged: _toggle,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreRateCard extends StatelessWidget {
  const _StoreRateCard({
    required this.locale,
    required this.title,
    required this.assetImage,
    required this.iconBgColor,
    required this.cashbackPercent,
    required this.burnCapPercent,
    required this.onTap,
  });

  final String locale;
  final String title;
  final String assetImage;
  final Color iconBgColor;
  final String cashbackPercent;
  final String burnCapPercent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 82,
      child: PaykPressable(
        scaleDown: PaykMotion.scaleSubtle,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Ink(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFEBE9F0), width: 1.0),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x06000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: iconBgColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Image.asset(
                        assetImage,
                        width: 34,
                        height: 34,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14.0,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: tr(locale, 'home.cashbackLine', {
                                  'pct': cashbackPercent,
                                }),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w700,
                                  color: PaykColors.primary,
                                ),
                              ),
                              const TextSpan(
                                text: ' · ',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: PaykColors.textSecondary,
                                ),
                              ),
                              TextSpan(
                                text: tr(locale, 'home.burnLine', {
                                  'pct': burnCapPercent,
                                }),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w500,
                                  color: PaykColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Системное уведомление / баннер
class _Notice extends StatelessWidget {
  const _Notice({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaykColors.notice,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFE0B2), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: PaykColors.textPrimary,
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              body,
              style: const TextStyle(
                color: PaykColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Проверка подарка ко дню рождения
BirthdayGift? _gift(Member member, Wallet wallet) {
  final raw = member.birthDate;
  if (raw == null || raw.length < 10) return null;
  final birth = DateTime.tryParse(raw);
  if (birth == null) return null;
  return birthdayGift(birth, wallet.status, DateTime.now());
}

/// Модальный лист «Мои компании»: баланс и карточки магазинов.
void _openCompaniesModal(BuildContext context, Account account, String locale) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: PaykColors.canvas,
    sheetAnimationStyle: PaykMotion.sheetStyle(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      final wallet = account.wallet;
      final formats = account.activeFormats;
      double earnFor(String fmt) {
        final v = wallet.rates.byFormat(fmt).earn;
        if (v > 0) return v;
        return switch (fmt) {
          'CL' => 0.05,
          'RS' => 0.07,
          _ => 0.02,
        };
      }

      double burnFor(String fmt) {
        final v = wallet.rates.byFormat(fmt).burnCap;
        if (v > 0) return v;
        return switch (fmt) {
          'CL' => 0.10,
          'RS' => 0.10,
          _ => 0.01,
        };
      }

      String assetFor(String fmt) => switch (fmt) {
        'CL' => 'assets/3d/tshirt.webp',
        'RS' => 'assets/3d/plate.webp',
        _ => 'assets/3d/cart.webp',
      };

      Color bgFor(String fmt) => switch (fmt) {
        'CL' => const Color(0xFFEBF7EE),
        'RS' => const Color(0xFFFFF4E8),
        _ => const Color(0xFFF1F3F9),
      };

      final bottom = MediaQuery.paddingOf(sheetContext).bottom;

      return Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: PaykColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr(locale, 'home.companies'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: PaykColors.textSecondary,
                  ),
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFEBE9F0)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: PaykColors.activePill,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Image.asset(
                      'assets/3d/coin.webp',
                      width: 36,
                      height: 36,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(locale, 'home.bonusBalance'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: PaykColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatNumber(wallet.balance)} смн',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              tr(locale, 'home.stores'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: PaykColors.textPrimary,
              ),
            ),
            for (final fmt in formats)
              if (storeDirectionFromFormat(fmt) case final dir?) ...[
                const SizedBox(height: 10),
                _StoreRateCard(
                  locale: locale,
                  title: tr(locale, 'format.$fmt').toUpperCase(),
                  assetImage: assetFor(fmt),
                  iconBgColor: bgFor(fmt),
                  cashbackPercent: formatPercent(earnFor(fmt)),
                  burnCapPercent: formatPercent(burnFor(fmt)),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(sheetContext);
                    _openDirection(context, dir);
                  },
                ),
              ],
          ],
        ),
      );
    },
  );
}

void _openAlmosi(BuildContext context) {
  HapticFeedback.lightImpact();
  PaykMotion.push<void>(
    context,
    '/almosi',
    fallback: () => const AlmosiStoreScreen(),
  );
}

void _openDirection(BuildContext context, StoreDirection direction) {
  PaykMotion.push<void>(
    context,
    direction.routePath,
    fallback: () => AlmosiDirectionScreen(direction: direction),
  );
}

void _openMessages(BuildContext context, WidgetRef ref, String locale) {
  PaykMotion.push<void>(
    context,
    '/notifications',
    fallback: () => const NotificationsScreen(),
  ).then((_) {
    ref.invalidate(meProvider);
  });
}

class _HomeOffersSection extends ConsumerStatefulWidget {
  const _HomeOffersSection({required this.locale});

  final String locale;

  @override
  ConsumerState<_HomeOffersSection> createState() => _HomeOffersSectionState();
}

class _HomeOffersSectionState extends ConsumerState<_HomeOffersSection> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  void _syncTicker(bool needTicker) {
    if (needTicker && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    } else if (!needTicker && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _openAll(BuildContext context, {int? focusId}) {
    PaykMotion.push<void>(
      context,
      focusId != null ? '/size-offers?focus=$focusId' : '/size-offers',
      fallback: () => SizeOffersScreen(focusOfferId: focusId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(sizeOffersPreviewProvider);
    final response = async.asData?.value;
    final activeOffers = response == null
        ? const <SizeOffer>[]
        : response.items
            .where((offer) => showOfferOnHome(offer, liveOfferStatus(offer, _now)))
            .toList();
    final hasOffers = activeOffers.isNotEmpty;
    _syncTicker(hasOffers && activeOffers.any((o) => o.flash && o.expiresAt != null));

    final dur = PaykMotion.duration(context, PaykMotion.fast);
    final preview = hasOffers ? activeOffers.take(2).toList() : const <SizeOffer>[];
    final locale = widget.locale;

    return AnimatedSize(
      duration: dur,
      curve: PaykMotion.easeOut,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: AnimatedSwitcher(
        duration: dur,
        switchInCurve: PaykMotion.easeOut,
        switchOutCurve: PaykMotion.easeOut,
        layoutBuilder: PaykMotion.topAlignedLayoutBuilder,
        child: !hasOffers
            ? const SizedBox.shrink(key: ValueKey('home-offers-empty'))
            : Padding(
                key: const ValueKey('home-offers-list'),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr(locale, 'home.offers'),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: PaykColors.textPrimary,
                            ),
                          ),
                        ),
                        PaykPressable(
                          scaleDown: PaykMotion.scaleIcon,
                          onTap: () => _openAll(context),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${tr(locale, 'home.offersAll')} (${activeOffers.length})',
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: PaykColors.primary,
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: PaykColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < preview.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _HomeOfferTile(
                        offer: preview[i],
                        locale: locale,
                        now: _now,
                        onTap: () => _openAll(context, focusId: preview[i].id),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _HomeOfferTile extends StatelessWidget {
  const _HomeOfferTile({
    required this.offer,
    required this.locale,
    required this.now,
    required this.onTap,
  });

  final SizeOffer offer;
  final String locale;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photo = resolvePaykAvatarUrl(offer.imageUrl);
    final pct = discountPercent(offer.originalPrice, offer.discountPrice);
    final sizeLabel = offer.size.trim().isNotEmpty
        ? offer.size.trim()
        : tr(locale, 'sizes.cat.${offer.category}');
    final left = offer.remainingAt(now);
    final hasCode = offer.claimed && (offer.promoCode ?? '').isNotEmpty;

    return RepaintBoundary(
      child: PaykPressable(
        scaleDown: PaykMotion.scaleSubtle,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PaykColors.sheet,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PaykColors.border),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: photo != null
                      ? Image.network(
                          photo,
                          fit: BoxFit.cover,
                          cacheWidth:
                              (60 * MediaQuery.devicePixelRatioOf(context))
                                  .round()
                                  .clamp(120, 240),
                          errorBuilder: (_, _, _) => Container(
                            color: PaykColors.tile,
                            alignment: Alignment.center,
                            child: const SizeOffers3dIcon(size: 32),
                          ),
                        )
                      : Container(
                          color: PaykColors.tile,
                          alignment: Alignment.center,
                          child: const SizeOffers3dIcon(size: 32),
                        ),
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: PaykColors.activePill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          sizeLabel,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.primary,
                          ),
                        ),
                      ),
                      if (pct != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: PaykColors.danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '-$pct%',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: PaykColors.danger,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    offer.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (offer.discountPrice != null) ...[
                        Text(
                          formatMoney(offer.discountPrice!, decimals: false),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (hasCode)
                        Text(
                          '${tr(locale, 'offers.code')}: ${formatPromoCode(offer.promoCode!)}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.primary,
                          ),
                        )
                      else if (offer.flash && left > Duration.zero)
                        Text(
                          formatOfferCountdownWithDays(
                            left,
                            tr(locale, 'offers.dayShort'),
                          ),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.accentAmber,
                          ),
                        )
                      else
                        Text(
                          tr(locale, 'offers.claim'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PaykColors.primary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: PaykColors.textMuted,
              size: 20,
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _SizesHintCard extends StatefulWidget {
  const _SizesHintCard({required this.member, required this.locale});

  final Member member;
  final String locale;

  @override
  State<_SizesHintCard> createState() => _SizesHintCardState();
}

class _SizesHintCardState extends State<_SizesHintCard> {
  bool _loaded = false;
  bool _dismissed = false;

  String get _prefsKey {
    final id = widget.member.id?.toString() ?? widget.member.phone;
    return 'payk.sizes_hint.$id';
  }

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getBool(_prefsKey) ?? false;
      if (!mounted) return;
      setState(() {
        _dismissed = val;
        _loaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loaded = true);
    }
  }

  Future<void> _dismiss() async {
    setState(() => _dismissed = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsKey, true);
    } catch (_) {}
  }

  void _openSizes(BuildContext context) {
    PaykMotion.push<void>(
      context,
      '/sizes',
      fallback: () => const SizesScreen(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _loaded && !_dismissed;
    final dur = PaykMotion.duration(context, PaykMotion.fast);
    final locale = widget.locale;
    return AnimatedSize(
      duration: dur,
      curve: PaykMotion.easeOut,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: AnimatedSwitcher(
        duration: dur,
        switchInCurve: PaykMotion.easeOut,
        switchOutCurve: PaykMotion.easeOut,
        layoutBuilder: PaykMotion.topAlignedLayoutBuilder,
        child: !visible
            ? const SizedBox.shrink(key: ValueKey('sizes-hint-hidden'))
            : Padding(
                key: const ValueKey('sizes-hint-visible'),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: RepaintBoundary(
                  child: PaykPressable(
                    scaleDown: PaykMotion.scaleSubtle,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _openSizes(context);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: PaykColors.sheet,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: PaykColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.025),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: PaykColors.activePill,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                alignment: Alignment.center,
                                child: const Ruler3dIcon(size: 30),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr(locale, 'home.sizesHint'),
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        height: 1.28,
                                        letterSpacing: -0.2,
                                        color: PaykColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      tr(locale, 'home.sizesHintText'),
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        height: 1.35,
                                        color: PaykColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: tr(locale, 'home.sizesHintHide'),
                                child: Semantics(
                                  button: true,
                                  label: tr(locale, 'home.sizesHintHide'),
                                  child: Material(
                                    color: PaykColors.surfaceNested,
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _dismiss();
                                      },
                                      child: const SizedBox(
                                        width: 28,
                                        height: 28,
                                        child: Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                          color: PaykColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: PaykColors.brandSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tr(locale, 'offers.setSizes'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: PaykColors.primary,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: PaykColors.primary,
                                ),
                              ],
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

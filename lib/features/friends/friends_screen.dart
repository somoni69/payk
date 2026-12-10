import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/google_widgets.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/screen_skeletons.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_config.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

/// Экран раздела «Друзья» (Дӯстон) в фирменном стиле Payk Ecosystem.
/// 1. Hero-карточка: градиентный баннер с 3D-подарком (`assets/3d/gift.webp`),
///    пунктирный контейнер со ссылкой/кодом приглашения и кнопка «Даъват фиристодан».
/// 2. Сетка статистики 2x2: счётчики друзей (Дӯстони шумо, Дӯстони онҳо)
///    и суммы кэшбэка от друзей (Ҳамагӣ гирифтед, Дар ин моҳ).
/// 3. Секция «Даъватшудагон» с 3D-хлопушкой (`assets/3d/party.webp`) для пустого состояния
///    или списком приглашённых (аватар и ФИО). История начислений и чеков остаётся в экране «Чеки».
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final store = ref.watch(meProvider).asData?.value.store ?? '';
    final canPop = Navigator.of(context).canPop();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: PaykColors.canvas,
        body: AsyncView(
          value: ref.watch(friendsProvider),
          onRetry: () => ref.invalidate(friendsProvider),
          loading: FriendsSkeleton(locale: locale, canPop: canPop),
          data: (friends) => _FriendsBody(
            friends: friends,
            store: store,
            locale: locale,
            canPop: canPop,
            onRefresh: () async {
              ref.invalidate(friendsProvider);
              try {
                await ref.read(friendsProvider.future);
              } catch (_) {}
            },
          ),
        ),
      ),
    );
  }
}

class _FriendsBody extends StatelessWidget {
  const _FriendsBody({
    required this.friends,
    required this.store,
    required this.locale,
    required this.canPop,
    required this.onRefresh,
  });

  final FriendsInfo friends;
  final String store;
  final String locale;
  final bool canPop;
  final Future<void> Function() onRefresh;

  Future<void> _share(BuildContext context) async {
    final text = ApiConfig.referralShareText(
      code: friends.code,
      store: store,
    );

    final result = await SharePlus.instance.share(ShareParams(text: text));
    if (!context.mounted) return;
    if (result.status == ShareResultStatus.unavailable) {
      await Clipboard.setData(ClipboardData(text: text));
      if (!context.mounted) return;
      showPaykMessage(context, tr(locale, 'friends.copied'));
    }
  }

  Future<void> _copyCode(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: friends.code));
    if (!context.mounted) return;
    HapticFeedback.lightImpact();
    showPaykMessage(context, tr(locale, 'common.copied'));
  }

  Future<void> _copyLink(BuildContext context, String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) return;
    HapticFeedback.lightImpact();
    showPaykMessage(context, tr(locale, 'friends.linkCopied'));
  }

  @override
  Widget build(BuildContext context) {
    final inviteUrl = ApiConfig.referralLink(
      code: friends.code,
      serverLink: friends.link,
    );
    return RefreshIndicator(
      color: PaykColors.violet,
      backgroundColor: Colors.white,
      edgeOffset: MediaQuery.paddingOf(context).top,
      displacement: 28,
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 104),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        children: [
          // 1. Баннер приглашения на всю ширину, на месте заголовка
          Container(
            decoration: const BoxDecoration(
              color: PaykColors.sheet,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Градиентная верхняя часть с эластичным фоном для iOS BouncingScrollPhysics
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned(
                      top: -1000,
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: PaykColors.headerGradient,
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(PaykRadius.header),
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          canPop ? 4 : 20,
                          20,
                          24,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (canPop) ...[
                              PaykPressable(
                                scaleDown: PaykMotion.scaleIcon,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    Navigator.of(context).maybePop();
                                  },
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr(locale, 'friends.heroTitle'),
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 26,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                          height: 1.15,
                                          letterSpacing: -0.4,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        tr(locale, 'friends.explain', {
                                          'l1': formatPercent(friends.level1),
                                          'l2': formatPercent(friends.level2),
                                          'months': '${friends.months}',
                                        }),
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white.withValues(
                                            alpha: 0.90,
                                          ),
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Image.asset(
                                  'assets/3d/gift.webp',
                                  width: 92,
                                  height: 92,
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ],
                            ),
                            if (friends.firstBonus > 0) ...[
                              const SizedBox(height: 14),
                              Container(
                                key: const ValueKey('friends-first-bonus'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  friends.firstBonusMin > 0
                                      ? tr(locale, 'friends.firstBonusMin', {
                                          'bonus': formatMoneyAuto(
                                            friends.firstBonus,
                                          ),
                                          'min': formatMoneyAuto(
                                            friends.firstBonusMin,
                                          ),
                                        })
                                      : tr(locale, 'friends.firstBonus', {
                                          'bonus': formatMoneyAuto(
                                            friends.firstBonus,
                                          ),
                                        }),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

              // Белая нижняя часть со ссылкой-приглашением, запасным кодом и кнопкой
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(locale, 'friends.yourLink'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaykColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Пунктирный блок ссылки-приглашения
                    CustomPaint(
                      painter: _DashedBorderPainter(
                        color: PaykColors.primary.withValues(alpha: 0.35),
                        strokeWidth: 1.5,
                        dashWidth: 6.0,
                        dashSpace: 4.0,
                        radius: 14.0,
                      ),
                      child: Container(
                        key: const ValueKey('referral-link'),
                        constraints: const BoxConstraints(minHeight: 54),
                        decoration: BoxDecoration(
                          color: PaykColors.activePill,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.centerLeft,
                        child: InviteLinkDisplay(
                          link: inviteUrl,
                          semanticsLabel: tr(locale, 'friends.copyLink'),
                          textColor: PaykColors.primary,
                          iconColor: PaykColors.primary,
                          fontSize: 16,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          onCopy: () => _copyLink(context, inviteUrl),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Запасной путь: код приглашения для ручного ввода при регистрации
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          height: 1.6,
                          color: PaykColors.textSecondary,
                        ),
                        children: [
                          TextSpan(text: '${tr(locale, 'friends.codeLabel')} '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: InkWell(
                              key: const ValueKey('referral-code'),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _copyCode(context),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      friends.code,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                        color: PaykColors.textPrimary,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.copy_rounded,
                                      size: 13,
                                      color: PaykColors.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          TextSpan(
                            text: '\u00A0— ${tr(locale, 'friends.codeHint')}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                     // Кнопка «Даъват фиристодан»
                     PaykPressable(
                       child: SizedBox(
                         width: double.infinity,
                         height: 50,
                         child: FilledButton.icon(
                           style: FilledButton.styleFrom(
                             backgroundColor: PaykColors.primary,
                             foregroundColor: Colors.white,
                             elevation: 0,
                             shape: RoundedRectangleBorder(
                               borderRadius: BorderRadius.circular(14),
                             ),
                           ),
                           onPressed: () {
                             HapticFeedback.lightImpact();
                             _share(context);
                           },
                           icon: const Icon(Icons.share_outlined, size: 19),
                           label: Text(
                             tr(locale, 'friends.share'),
                             style: const TextStyle(
                               fontFamily: 'Inter',
                               fontSize: 16,
                               fontWeight: FontWeight.w700,
                             ),
                           ),
                         ),
                       ),
                     ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. Сетка 2x2: счётчики приглашённых друзей и полученные суммы
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      key: const ValueKey('count-l1'),
                      label: tr(locale, 'friends.l1'),
                      value: '${friends.countL1}',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      key: const ValueKey('count-l2'),
                      label: tr(locale, 'friends.l2'),
                      value: '${friends.countL2}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _MoneyStatCard(
                        key: const ValueKey('friends-total'),
                        label: tr(locale, 'friends.total'),
                        value: friends.total,
                        isIncome: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MoneyStatCard(
                        key: const ValueKey('friends-month'),
                        label: tr(locale, 'friends.month'),
                        value: friends.month,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // 3. Заголовок секции списка приглашённых
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
          tr(locale, 'friends.list'),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: PaykColors.textPrimary,
          ),
          ),
        ),
        const SizedBox(height: 10),

        // Карточка пустого состояния или списка
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
          decoration: BoxDecoration(
            color: PaykColors.sheet,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: PaykColors.border, width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: friends.invitees.isEmpty
              ? _EmptyFriends(locale: locale)
              : _InviteesList(invitees: friends.invitees),
          ),
        ),
      ],
      ),
    );
  }
}

/// Виджет одной карточки статистики
class _StatCard extends StatelessWidget {
  const _StatCard({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: PaykColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка денежной суммы в сетке 2x2: не обрезает сумму многоточием —
/// длинные суммы уменьшают кегль (20 → 17 → 15), «смн» переносится на следующую строку.
class _MoneyStatCard extends StatelessWidget {
  const _MoneyStatCard({
    super.key,
    required this.label,
    required this.value,
    this.isIncome = false,
  });

  final String label;
  final double value;
  final bool isIncome;

  @override
  Widget build(BuildContext context) {
    final text = formatMoney(value);
    final amount = formatNumber(value);
    final fontSize = amount.length <= 9
        ? 20.0
        : amount.length <= 11
        ? 17.0
        : 15.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: PaykColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            softWrap: true,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: fontSize,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: isIncome ? PaykColors.success : PaykColors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Виджет пустого состояния с 3D-хлопушкой
class _EmptyFriends extends StatelessWidget {
  const _EmptyFriends({required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: PaykColors.activePill,
            ),
            child: Center(
              child: Image.asset(
                'assets/3d/party.webp',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tr(locale, 'friends.empty'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(locale, 'friends.emptyText'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: PaykColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Список приглашённых пользователей (только аватар и ФИО).
class _InviteesList extends StatelessWidget {
  const _InviteesList({required this.invitees});

  final List<Invitee> invitees;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < invitees.length; i++) ...[
          if (i > 0)
            const Divider(
              height: 1,
              thickness: 1,
              color: PaykColors.border,
            ),
          _InviteeRow(invitee: invitees[i]),
        ],
      ],
    );
  }
}

class _InviteeRow extends StatelessWidget {
  const _InviteeRow({required this.invitee});

  final Invitee invitee;

  @override
  Widget build(BuildContext context) {
    final own = invitee.level <= 2;
    final name = invitee.displayName;
    final initial = name.isNotEmpty
        ? String.fromCharCode(name.runes.first).toUpperCase()
        : '?';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: own ? PaykColors.activePill : PaykColors.tile,
            ),
            child: Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: own ? PaykColors.primary : PaykColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name.isNotEmpty ? name : '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Рисовальщик пунктирной рамки со скруглёнными углами
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    this.strokeWidth = 1.5,
    this.dashWidth = 6.0,
    this.dashSpace = 4.0,
    this.radius = 14.0,
  });

  final Color color;
  final double strokeWidth;
  final double dashWidth;
  final double dashSpace;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );

    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();

    for (final metric in metrics) {
      var distance = 0.0;
      while (distance < metric.length) {
        final length = (distance + dashWidth < metric.length)
            ? dashWidth
            : metric.length - distance;
        final extract = metric.extractPath(distance, distance + length);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dashWidth != dashWidth ||
        oldDelegate.dashSpace != dashSpace ||
        oldDelegate.radius != radius;
  }
}

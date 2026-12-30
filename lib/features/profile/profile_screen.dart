import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/birth_date_fields.dart';
import '../../core/widgets/google_widgets.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_avatar.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/screen_skeletons.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/telephone_3d_icon.dart';
import '../../data/api/api_config.dart';
import '../../data/api/api_exception.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../chats/chats_list_screen.dart';
import '../friends/friends_screen.dart';
import '../gifts/gifts_screen.dart';
import '../history/history_screen.dart';
import '../legal/legal_screen.dart';
import '../raffles/raffles_screen.dart';
import '../rules/rules_screen.dart';
import '../sizes/size_offers_screen.dart';
import '../sizes/sizes_screen.dart';
import 'connect_screen.dart';
import 'relatives_screen.dart';
import 'phone_change_screen.dart';
import 'settings_screen.dart';

export 'settings_screen.dart';

String _sizesLine(Member member, String locale) {
  final parts = [
    member.shoeSize,
    member.pantsSize,
    member.topSize,
  ].whereType<String>().where((value) => value.trim().isNotEmpty).toList();
  if (parts.isEmpty) return tr(locale, 'sizes.missing');
  return parts.join(' · ');
}

// =============================================================================
// 1. ОСНОВНОЙ ЭКРАН ПРОФИЛЯ ПАЙК
// =============================================================================

/// Главный экран профиля ПАЙК (в соответствии с loyalty-app):
/// 1. Верхний виджет: карточка пользователя (Аватар + Имя + «Профиль/Профил» + «>»).
/// 2. Карточка «Тарзҳои воридшавӣ» / «Способы входа» (Дидан) с бейджами SMS и Telegram.
/// 3. Скроллящиеся баннеры-карусель под «Способами входа» («Статусҳои ПАЙК» / «Клуби дӯстон»).
/// 4. Список пунктов меню:
///    - Мағозаи ман (MSX Алмоси)
///    - Статусҳо ва қоидаҳо (/rules)
///    - Алоқа бо мағоза (WhatsApp)
///    - Дар бораи барнома (About dialog)
///    - Танзимот (ProfileDetailsScreen)
/// 5. Плитка переключателя «Кэшбэк ва статусро аз даст надиҳед — огоҳиномаҳоро фаъол кунед».
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      body: SafeArea(
        bottom: false,
        child: AsyncView(
          value: ref.watch(meProvider),
          onRetry: () => ref.invalidate(meProvider),
          loading: const ProfileSkeleton(),
          data: (account) {
            final member = account.member;

            return RefreshIndicator(
              color: PaykColors.violet,
              backgroundColor: Colors.white,
              onRefresh: () async {
                ref.invalidate(meProvider);
                try {
                  await ref.read(meProvider.future);
                } catch (_) {}
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                children: [
                  // 1. Верхний виджет: Карточка пользователя с аватаром, именем и переходом в ProfileDetailsScreen
                  RepaintBoundary(
                    child: _UserProfileHeaderCard(
                      member: member,
                      locale: locale,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        PaykMotion.push<void>(
                          context,
                          '/profile/details',
                          fallback: () => const ProfileDetailsScreen(),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2. Карточка «Тарзҳои воридшавӣ» / «Способы входа»
                  RepaintBoundary(
                    child: _LoginMethodsBanner(
                      locale: locale,
                      member: member,
                      showGoogle:
                          member.google != null ||
                          ref.watch(googleAuthServiceProvider).isAvailable,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        PaykMotion.push<void>(
                          context,
                          '/profile/connect',
                          fallback: () => const ConnectScreen(),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. Баннеры, которые скролятся внизу «Способы входа» (перенесены из loyalty-app)
                  RepaintBoundary(
                    child: _ProfileBannersCarousel(locale: locale),
                  ),
                  const SizedBox(height: 16),

                  // 4. Пункты меню без дублей покупок и сообщений
                  if (account.chatLive)
                    _ProfileMenuItem(
                      key: const ValueKey('profile-menu-chats'),
                      iconWidget: const Speech3dIcon(size: 28),
                      title: tr(locale, 'profile.chats'),
                      badge: account.chatsUnread,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        PaykMotion.push<void>(
                          context,
                          '/chats',
                          fallback: () => const ChatsListScreen(),
                        ).then((_) => ref.invalidate(meProvider));
                      },
                    ),
                  if (account.bdayLive)
                    _ProfileMenuItem(
                      key: const ValueKey('profile-menu-gifts'),
                      iconWidget: const Gift3dIcon(size: 28),
                      title: tr(locale, 'gifts.myTitle'),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        PaykMotion.push<void>(
                          context,
                          '/gifts',
                          fallback: () => const GiftsScreen(),
                        ).then((_) => ref.invalidate(meProvider));
                      },
                    ),
                  if (account.relativesLive)
                    _ProfileMenuItem(
                      key: const ValueKey('profile-menu-relatives'),
                      iconWidget: const Party3dIcon(size: 28),
                      title: tr(locale, 'relatives.title'),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        PaykMotion.push<void>(
                          context,
                          '/profile/relatives',
                          fallback: () => const RelativesScreen(),
                        );
                      },
                    ),
                  _ProfileMenuItem(
                    iconWidget: const Store3dIcon(size: 28),
                    title: tr(locale, 'profile.myStore'),
                    subtitle: account.store.isNotEmpty
                        ? account.store
                        : 'MSX Алмоси',
                    onTap: () => _showStoreDialog(context, account, locale),
                  ),
                  _ProfileMenuItem(
                    iconWidget: const MySizes3dIcon(size: 28),
                    title: tr(locale, 'sizes.title'),
                    subtitle: _sizesLine(member, locale),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      PaykMotion.push<void>(
                        context,
                        '/sizes',
                        fallback: () => const SizesScreen(),
                      );
                    },
                  ),
                  _ProfileMenuItem(
                    iconWidget: const MyReceipts3dIcon(size: 28),
                    title: tr(locale, 'profile.purchases'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      PaykMotion.push<void>(
                        context,
                        '/receipts',
                        fallback: () => const HistoryScreen(initialTab: HistoryTab.bills),
                      );
                    },
                  ),
                  _ProfileMenuItem(
                    iconWidget: const SizeOffers3dIcon(size: 28),
                    title: tr(locale, 'sizes.offers'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      PaykMotion.push<void>(
                        context,
                        '/size-offers',
                        fallback: () => const SizeOffersScreen(),
                      );
                    },
                  ),
                  _ProfileMenuItem(
                    iconWidget: const Ticket3dIcon(size: 28),
                    title: tr(locale, 'profile.raffles'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      PaykMotion.push<void>(
                        context,
                        '/raffles',
                        fallback: () => const RafflesScreen(),
                      );
                    },
                  ),
                  _ProfileMenuItem(
                    iconWidget: const StatusRules3dIcon(size: 28),
                    title: tr(locale, 'profile.statusesAndRules'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      PaykMotion.push<void>(
                        context,
                        '/rules',
                        fallback: () => const RulesScreen(),
                      );
                    },
                  ),
                  _ProfileMenuItem(
                    iconWidget: const StoreContact3dIcon(size: 28),
                    title: tr(locale, 'profile.contactStore'),
                    subtitle: 'WhatsApp',
                    onTap: () => _showStoreContactDialog(
                      context,
                      storeName: account.store.isNotEmpty
                          ? account.store
                          : 'MSX Алмоси',
                      locale: locale,
                    ),
                  ),
                  _ProfileMenuItem(
                    iconWidget: const AboutApp3dIcon(size: 28),
                    title: tr(locale, 'profile.aboutApp'),
                    onTap: () => _showAboutDialog(context, locale),
                  ),
                  _ProfileMenuItem(
                    iconWidget: const Gear3dIcon(size: 28),
                    title: tr(locale, 'profile.menuSettings'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      PaykMotion.push<void>(
                        context,
                        '/settings',
                        fallback: () => const SettingsScreen(),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  _ProfileNotificationToggleCard(
                    initialValue: member.messages,
                    locale: locale,
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// КОМПОНЕНТЫ ЭКРАНА ПРОФИЛЯ
// -----------------------------------------------------------------------------

/// 1. Карточка пользователя с аватаром, именем, статусом и кнопкой перехода
class _UserProfileHeaderCard extends StatelessWidget {
  const _UserProfileHeaderCard({
    required this.member,
    required this.locale,
    required this.onTap,
  });

  final Member member;
  final String locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rawName = '${member.firstName} ${member.lastName}'.trim();
    final fullName = rawName.isNotEmpty ? rawName : 'Фарзод Сомони';

    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      child: Container(
        decoration: BoxDecoration(
          color: PaykColors.sheet,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PaykColors.border, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  PaykAvatar(member: member, size: 54),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.textPrimary,
                            fontFamily: 'Inter',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(locale, 'profile.open'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: PaykColors.textSecondary,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: PaykColors.primary,
                    size: 28,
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

/// 2. Карточка «Тарзҳои воридшавӣ» с бейджами и кнопкой «Дидан»
class _LoginMethodsBanner extends StatelessWidget {
  const _LoginMethodsBanner({
    required this.locale,
    required this.member,
    required this.showGoogle,
    required this.onTap,
  });

  final String locale;
  final Member member;
  final bool showGoogle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr(locale, 'profile.loginMethods'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
              GestureDetector(
                onTap: onTap,
                child: Text(
                  tr(locale, 'profile.view'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.primary,
                    fontFamily: 'Inter',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                splashFactory: NoSplash.splashFactory,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                child: const _SocialCheckBadge(type: _SocialBadgeType.sms),
              ),
              if (showGoogle) ...[
                const SizedBox(width: 12),
                InkWell(
                  key: const ValueKey('method-google'),
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(12),
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: _SocialCheckBadge(
                    type: _SocialBadgeType.google,
                    isConnected: member.google != null,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                splashFactory: NoSplash.splashFactory,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                child: _SocialCheckBadge(
                  type: _SocialBadgeType.telegram,
                  isConnected: member.telegram,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _SocialBadgeType { sms, google, telegram }

class _SocialCheckBadge extends StatelessWidget {
  const _SocialCheckBadge({
    super.key,
    required this.type,
    this.isConnected = true,
  });

  final _SocialBadgeType type;
  final bool isConnected;

  @override
  Widget build(BuildContext context) {
    final isSms = type == _SocialBadgeType.sms;
    final isGoogle = type == _SocialBadgeType.google;

    return SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E5EB), width: 1.0),
            ),
            alignment: Alignment.center,
            child: isSms
                ? const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 22,
                    color: PaykColors.primary,
                  )
                : isGoogle
                ? const GoogleMark(size: 22)
                : const Icon(
                    Icons.send_rounded,
                    size: 22,
                    color: Color(0xFF29B6F6),
                  ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: (isSms || isConnected)
                    ? const Color(0xFF1B8A5A)
                    : const Color(0xFFD6D6DA),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                (isSms || isConnected)
                    ? Icons.check_rounded
                    : Icons.add_rounded,
                size: 11,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 3. Баннеры-карусель под «Способами входа» (перенесены из loyalty-app)
class _ProfileBannersCarousel extends StatefulWidget {
  const _ProfileBannersCarousel({required this.locale});

  final String locale;

  @override
  State<_ProfileBannersCarousel> createState() =>
      _ProfileBannersCarouselState();
}

class _ProfileBannersCarouselState extends State<_ProfileBannersCarousel> {
  final PageController _pageController = PageController();
  final ValueNotifier<int> _page = ValueNotifier<int>(0);

  @override
  void dispose() {
    _pageController.dispose();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = [
      _BannerSlideData(
        title: tr(widget.locale, 'profile.bannerStatusTitle'),
        text: tr(widget.locale, 'profile.bannerStatusText', {'pct': '20%'}),
        imageAsset: 'assets/3d/trophy.webp',
        gradientColors: const [
          PaykColors.headerGradientStart,
          PaykColors.headerGradientEnd,
        ],
        onTap: () {
          HapticFeedback.lightImpact();
          PaykMotion.push<void>(
            context,
            '/rules',
            fallback: () => const RulesScreen(),
          );
        },
      ),
      _BannerSlideData(
        title: tr(widget.locale, 'profile.bannerFriendsTitle'),
        text: tr(widget.locale, 'profile.bannerFriendsText', {'pct': '1%'}),
        imageAsset: 'assets/3d/gift.webp',
        gradientColors: const [
          PaykColors.headerGradientStart,
          PaykColors.headerGradientEnd,
        ],
        onTap: () {
          HapticFeedback.lightImpact();
          PaykMotion.push<void>(
            context,
            '/friends',
            fallback: () => const FriendsScreen(),
          );
        },
      ),
    ];

    return Column(
      children: [
        SizedBox(
          height: 96,
          child: PageView.builder(
            clipBehavior: Clip.hardEdge,
            controller: _pageController,
            onPageChanged: (idx) => _page.value = idx,
            itemCount: slides.length,
            itemBuilder: (context, index) =>
                _BannerSlideCard(data: slides[index]),
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<int>(
          valueListenable: _page,
          builder: (context, page, _) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(slides.length, (i) {
                final isActive = i == page;
                return AnimatedContainer(
                  duration: PaykMotion.duration(context, PaykMotion.fast),
                  curve: PaykMotion.easeOut,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: isActive ? 24 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isActive
                        ? const Color(0xFF4A4860)
                        : const Color(0xFFD4D2DE),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            );
          },
        ),
      ],
    );
  }
}

class _BannerSlideData {
  const _BannerSlideData({
    required this.title,
    required this.text,
    required this.imageAsset,
    required this.gradientColors,
    required this.onTap,
  });

  final String title;
  final String text;
  final String imageAsset;
  final List<Color> gradientColors;
  final VoidCallback onTap;
}

class _BannerSlideCard extends StatelessWidget {
  const _BannerSlideCard({required this.data});

  final _BannerSlideData data;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: PaykPressable(
        scaleDown: PaykMotion.scaleSubtle,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: data.onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: data.gradientColors,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            data.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontFamily: 'Inter',
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            data.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.92),
                              fontFamily: 'Inter',
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: Image.asset(
                        data.imageAsset,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.star_rounded,
                          size: 32,
                          color: Colors.white,
                        ),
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

/// 3. Строка меню профиля (8 пунктов как на макете)
class _ProfileMenuItem extends StatelessWidget {
  const _ProfileMenuItem({
    super.key,
    required this.iconWidget,
    required this.title,
    this.subtitle,
    this.badge = 0,
    required this.onTap,
  });

  final Widget iconWidget;
  final String title;
  final String? subtitle;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: Center(child: iconWidget),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.w700,
                        color: PaykColors.textPrimary,
                        fontFamily: 'Inter',
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: PaykColors.textSecondary,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (badge > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: PaykColors.primary,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 4. Плитка переключателя «Огоҳиномаҳо»: включение/выключение уведомлений
class _ProfileNotificationToggleCard extends ConsumerStatefulWidget {
  const _ProfileNotificationToggleCard({
    required this.initialValue,
    required this.locale,
  });

  final bool initialValue;
  final String locale;

  @override
  ConsumerState<_ProfileNotificationToggleCard> createState() =>
      _ProfileNotificationToggleCardState();
}

class _ProfileNotificationToggleCardState
    extends ConsumerState<_ProfileNotificationToggleCard> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = widget.initialValue;
  }

  @override
  void didUpdateWidget(covariant _ProfileNotificationToggleCard oldWidget) {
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
        color: PaykColors.surfaceNested,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border),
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

void _showStoreDialog(BuildContext context, Account account, String locale) {
  final storeName = account.store.isNotEmpty ? account.store : 'MSX Алмоси';
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: PaykColors.canvas,
    sheetAnimationStyle: PaykMotion.sheetStyle(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: PaykColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              storeName,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
                fontFamily: 'Inter',
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: PaykColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Gem3dIcon(size: 42),
            ),
            const SizedBox(height: 12),
            Text(
              tr(locale, 'profile.storeAbout'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: PaykColors.textSecondary,
                fontFamily: 'Inter',
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(
                backgroundColor: PaykColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(tr(locale, 'profile.gotIt')),
            ),
          ],
        ),
      ),
    ),
  );
}

void _showStoreContactDialog(
  BuildContext context, {
  String storeName = 'MSX Алмоси',
  String locale = 'tj',
}) {
  final waDigits = ApiConfig.supportWhatsApp.replaceAll(RegExp(r'\D'), '');
  final rawNumber = waDigits.isNotEmpty ? '+$waDigits' : '+992555518220';
  final formattedNumber = formatPhone(rawNumber);
  final isTj = locale == 'tj';

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: PaykColors.canvas,
    sheetAnimationStyle: PaykMotion.sheetStyle(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F7ED),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Center(
                      child: _WhatsAppLogo(size: 24),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isTj ? 'Алоқа бо мағоза' : 'Связь с магазином',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.textPrimary,
                            fontFamily: 'Inter',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'WhatsApp · $storeName',
                          style: const TextStyle(
                            fontSize: 13,
                            color: PaykColors.textSecondary,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: PaykColors.textPrimary,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _ContactActionTile(
                iconWidget: const _WhatsAppLogo(size: 21),
                iconColor: const Color(0xFF25D366),
                iconBg: const Color(0xFFE8F7ED),
                title: isTj ? 'WhatsApp-и мағоза' : 'WhatsApp магазина',
                subtitle: isTj
                    ? '$formattedNumber · Чат дар WhatsApp'
                    : '$formattedNumber · Чат в WhatsApp',
                onTap: () async {
                  HapticFeedback.lightImpact();
                  Navigator.pop(ctx);
                  final waTarget = waDigits.isNotEmpty
                      ? waDigits
                      : '992555518220';
                  var launched = false;
                  try {
                    launched = await launchUrl(
                      Uri.parse('https://wa.me/$waTarget'),
                      mode: LaunchMode.externalApplication,
                    );
                  } catch (_) {
                    launched = false;
                  }
                  if (!launched && context.mounted) {
                    await Clipboard.setData(ClipboardData(text: rawNumber));
                    if (context.mounted) {
                      showPaykMessage(
                        context,
                        isTj
                            ? 'Рақами WhatsApp нусха шуд: $formattedNumber'
                            : 'Номер WhatsApp скопирован: $formattedNumber',
                      );
                    }
                  }
                },
              ),
              const SizedBox(height: 10),
              _ContactActionTile(
                iconWidget: const Telephone3dIcon(size: 26),
                iconColor: PaykColors.primary,
                iconBg: PaykColors.surfaceNested,
                title: isTj ? 'Занг ба мағоза' : 'Звонок в магазин',
                subtitle: '$formattedNumber · Телефон',
                onTap: () async {
                  HapticFeedback.lightImpact();
                  Navigator.pop(ctx);
                  var launched = false;
                  try {
                    launched = await launchUrl(
                      Uri(scheme: 'tel', path: rawNumber),
                    );
                  } catch (_) {
                    launched = false;
                  }
                  if (!launched && context.mounted) {
                    await Clipboard.setData(ClipboardData(text: rawNumber));
                    if (context.mounted) {
                      showPaykMessage(
                        context,
                        isTj
                            ? 'Рақами телефон нусха шуд: $formattedNumber'
                            : 'Номер телефона скопирован: $formattedNumber',
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

// -----------------------------------------------------------------------------
// ДИАЛОГИ И МОДАЛКИ ДЛЯ ПУНКТОВ МЕНЮ
// -----------------------------------------------------------------------------

void _showAboutDialog(BuildContext context, String locale) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: PaykColors.canvas,
    sheetAnimationStyle: PaykMotion.sheetStyle(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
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
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: PaykColors.textPrimary,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: PaykColors.primary.withValues(alpha: 0.15),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/images/payk_icon.png',
                          fit: BoxFit.cover,
                          cacheWidth: 228,
                          errorBuilder: (_, _, _) => Container(
                            color: PaykColors.primary,
                            alignment: Alignment.center,
                            child: const Text(
                              'P',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Payk',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: PaykColors.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr(locale, 'profile.aboutLead'),
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: PaykColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: PaykColors.tile,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: PaykColors.border),
                      ),
                      child: const Text(
                        'Версия 1.0.15 (Build 17)',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: PaykColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: PaykColors.tile,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: PaykColors.border),
                ),
                child: Column(
                  children: [
                    _AboutInfoRow(
                      icon: Icons.verified_user_outlined,
                      title: tr(locale, 'profile.developer'),
                      value: tr(locale, 'profile.developerValue'),
                    ),
                    const Divider(
                      height: 1,
                      indent: 52,
                      color: PaykColors.border,
                    ),
                    _AboutInfoRow(
                      icon: Icons.language_rounded,
                      title: tr(locale, 'profile.site'),
                      value: ApiConfig.inviteLinkParts(
                        ApiConfig.loyaltyWebUrl,
                      ).host,
                      onTap: () {
                        final siteUrl = ApiConfig.loyaltyWebUrl.replaceAll(
                          RegExp(r'/+$'),
                          '',
                        );
                        Clipboard.setData(ClipboardData(text: siteUrl));
                        showPaykMessage(
                          context,
                          tr(locale, 'profile.linkCopied', {'url': siteUrl}),
                        );
                      },
                    ),
                    const Divider(
                      height: 1,
                      indent: 52,
                      color: PaykColors.border,
                    ),
                    _AboutInfoRow(
                      icon: Icons.description_outlined,
                      title: tr(locale, 'legal.pdTitle'),
                      value: tr(locale, 'profile.openLink'),
                      onTap: () {
                        Navigator.pop(ctx);
                        PaykMotion.push<void>(
                          context,
                          '/legal/pd',
                          fallback: () =>
                              const LegalScreen(kind: LegalDocKind.pd),
                        );
                      },
                    ),
                    const Divider(
                      height: 1,
                      indent: 52,
                      color: PaykColors.border,
                    ),
                    _AboutInfoRow(
                      icon: Icons.privacy_tip_outlined,
                      title: tr(locale, 'legal.messagesTitle'),
                      value: tr(locale, 'profile.openLink'),
                      onTap: () {
                        Navigator.pop(ctx);
                        PaykMotion.push<void>(
                          context,
                          '/legal/messages',
                          fallback: () =>
                              const LegalScreen(kind: LegalDocKind.messages),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                style: FilledButton.styleFrom(
                  backgroundColor: PaykColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  tr(locale, 'profile.gotIt'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _WhatsAppLogo extends StatelessWidget {
  const _WhatsAppLogo({this.size = 24});

  final double size;

  static const _svg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '<path fill="#25D366" d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413Z"/>'
      '</svg>';

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      _svg,
      width: size,
      height: size,
    );
  }
}

class _ContactActionTile extends StatelessWidget {
  const _ContactActionTile({
    this.icon,
    this.iconWidget,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  }) : assert(icon != null || iconWidget != null);

  final IconData? icon;
  final Widget? iconWidget;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PaykColors.tile,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PaykColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: iconWidget ?? Icon(icon, color: iconColor, size: 20),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: PaykColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: PaykColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AboutInfoRow extends StatelessWidget {
  const _AboutInfoRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: PaykColors.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.textPrimary,
                ),
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: PaykColors.primary,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 12,
                color: PaykColors.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 2. ДЕТАЛЬНЫЙ ЭКРАН ПРОФИЛЯ (ТЕКУЩИЙ ЭКРАН С 7 КАРТОЧКАМИ И КНОПКОЙ ВЫХОДА)
// =============================================================================

/// Детальный экран настроек профиля:
/// Открывается при нажатии на верхний виджет пользователя на главном экране профиля.
/// Содержит AppBar с кнопкой «Выйти» и карточки профиля:
/// аватар, данные пользователя, контакты, способы входа и удаление аккаунта.
class ProfileDetailsScreen extends ConsumerWidget {
  const ProfileDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildPaykAppBar(
        context,
        title: tr(locale, 'profile.title'),
        backTooltip: tr(locale, 'common.back'),
        onBack: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            PaykMotion.go(
              context,
              '/profile',
              fallback: () => const ProfileScreen(),
            );
          }
        },
        actions: [
          PaykPressable(
            scaleDown: PaykMotion.scaleIcon,
            child: IconButton(
              icon: const Icon(
                Icons.logout_rounded,
                color: PaykColors.textPrimary,
              ),
              tooltip: tr(locale, 'profile.logout'),
              onPressed: () {
                HapticFeedback.lightImpact();
                _confirmLogout(context, ref, locale);
              },
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: AsyncView(
        value: ref.watch(meProvider),
        onRetry: () => ref.invalidate(meProvider),
        loading: const ProfileDetailsSkeleton(),
        data: (account) {
          final member = account.member;

          final bottomInset = MediaQuery.paddingOf(context).bottom;
          return ListView(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            children: [
              // 1. Карточка аватара
              _ProfileAvatarCard(
                member: member,
                locale: locale,
                onAddImage: () => _pickAvatar(context, ref),
                onRemoveImage:
                    member.avatarUrl != null && member.avatarUrl!.isNotEmpty
                    ? () => _removeAvatar(context, ref)
                    : null,
              ),
              const SizedBox(height: 14),

              // 2. Карточка «Пользователь»
              _UserInfoCard(
                member: member,
                locale: locale,
                onEdit: () => showEditProfileSheet(
                  context,
                  ref,
                  member,
                  dobVerified: account.dobVerified,
                ),
              ),
              const SizedBox(height: 14),

              // 3. Карточка «Контакты»
              _ContactsCard(
                member: member,
                locale: locale,
                onChangePassword: () =>
                    showPaykMessage(context, tr(locale, 'profile.passwordSms')),
                onEditEmail: () => showEditProfileSheet(
                  context,
                  ref,
                  member,
                  dobVerified: account.dobVerified,
                ),
              ),
              const SizedBox(height: 14),

              // 4. Карточка «Способы входа»
              const _LoginMethodsCard(),
              const SizedBox(height: 14),

              // 7. Карточка «Удаление аккаунта»
              _DeleteAccountCard(
                locale: locale,
                onDelete: () => _confirmDeleteAccount(context, ref, locale),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 7 ИСХОДНЫХ КАРТОЧЕК ДЕТАЛЬНОГО ПРОФИЛЯ
// -----------------------------------------------------------------------------

Future<void> _pickAvatar(BuildContext context, WidgetRef ref) async {
  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;
    await ref.read(loyaltyApiProvider).uploadAvatar(picked.path);
    ref.invalidate(meProvider);
    if (context.mounted) {
      showPaykMessage(
        context,
        tr(ref.read(localeProvider), 'profile.photoUpdated'),
      );
    }
  } catch (error) {
    if (context.mounted) showPaykMessage(context, errorText(error));
  }
}

Future<void> _removeAvatar(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(loyaltyApiProvider).removeAvatar();
    ref.invalidate(meProvider);
    if (context.mounted) {
      showPaykMessage(
        context,
        tr(ref.read(localeProvider), 'details.photoRemoved'),
      );
    }
  } catch (error) {
    if (context.mounted) showPaykMessage(context, errorText(error));
  }
}

/// 1. Карточка аватара
class _ProfileAvatarCard extends StatelessWidget {
  const _ProfileAvatarCard({
    required this.member,
    required this.locale,
    required this.onAddImage,
    this.onRemoveImage,
  });

  final Member member;
  final String locale;
  final VoidCallback onAddImage;
  final VoidCallback? onRemoveImage;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = member.avatarUrl != null && member.avatarUrl!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
      ),
      child: Row(
        children: [
          PaykAvatar(member: member, size: 56, onAdd: onAddImage),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(locale, 'profile.image'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    GestureDetector(
                      key: const ValueKey('profile-photo-pick'),
                      onTap: onAddImage,
                      child: Text(
                        tr(
                          locale,
                          hasPhoto ? 'details.changePhoto' : 'profile.addImage',
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: PaykColors.primary,
                        ),
                      ),
                    ),
                    if (hasPhoto && onRemoveImage != null)
                      GestureDetector(
                        key: const ValueKey('profile-photo-remove'),
                        onTap: onRemoveImage,
                        child: Text(
                          tr(locale, 'details.removePhoto'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: PaykColors.danger,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 2. Карточка «Пользователь»
class _UserInfoCard extends StatelessWidget {
  const _UserInfoCard({
    required this.member,
    required this.locale,
    required this.onEdit,
  });

  final Member member;
  final String locale;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final rawName = '${member.firstName} ${member.lastName}'.trim();
    final fullName = rawName.isNotEmpty
        ? rawName
        : tr(locale, 'profile.notSet');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr(locale, 'profile.user'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textPrimary,
                ),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: PaykColors.primary,
                ),
                label: Text(
                  tr(locale, 'profile.change'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.primary,
                  ),
                ),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _InfoRow(label: tr(locale, 'profile.fullName'), value: fullName),
          const SizedBox(height: 8),
          _InfoRow(
            label: tr(locale, 'profile.birth'),
            value: _birthLabel(member.birthDate, locale),
          ),
          const SizedBox(height: 8),
          _InfoRow(
            label: tr(locale, 'profile.gender'),
            value: _genderLabel(member.gender, locale),
          ),
          if (member.city != null && member.city!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            _InfoRow(
              label: tr(locale, 'edit.city'),
              value: member.city!.trim(),
            ),
          ],
        ],
      ),
    );
  }
}

/// 3. Карточка «Контакты»
class _ContactsCard extends StatelessWidget {
  const _ContactsCard({
    required this.member,
    required this.locale,
    required this.onChangePassword,
    required this.onEditEmail,
  });

  final Member member;
  final String locale;
  final VoidCallback onChangePassword;
  final VoidCallback onEditEmail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr(locale, 'profile.contacts'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textPrimary,
                ),
              ),
              TextButton(
                onPressed: onChangePassword,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  tr(locale, 'profile.changePassword'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _InfoRow(
            label: tr(locale, 'profile.phoneNumber'),
            value: formatPhone(member.phone),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                PaykMotion.push<void>(
                  context,
                  '/profile/phone',
                  fallback: () => const PhoneChangeScreen(),
                );
              },
              child: Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Text(
                  tr(locale, 'profile.changePhone'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.primary,
                    fontFamily: 'Inter',
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _InfoRow(
            label: tr(locale, 'profile.email'),
            value: (member.email != null && member.email!.isNotEmpty)
                ? member.email!
                : tr(locale, 'profile.notSetDate'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              key: const ValueKey('profile-edit-email-link'),
              onTap: () {
                HapticFeedback.lightImpact();
                onEditEmail();
              },
              child: Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Text(
                  tr(locale, 'profile.change'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.primary,
                    fontFamily: 'Inter',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: PaykColors.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: PaykColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// 6. Карточка «Способы входа»
class _LoginMethodsCard extends ConsumerWidget {
  const _LoginMethodsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final member = ref.watch(meProvider).asData?.value.member;
    final isTelegramLinked = member?.telegram ?? false;
    final isGoogleLinked = member?.google != null;
    final showGoogle =
        isGoogleLinked || ref.watch(googleAuthServiceProvider).isAvailable;

    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      child: Container(
        decoration: BoxDecoration(
          color: PaykColors.sheet,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PaykColors.border, width: 1.0),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              HapticFeedback.lightImpact();
              PaykMotion.push<void>(
                context,
                '/profile/connect',
                fallback: () => const ConnectScreen(),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr(locale, 'profile.loginMethods'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PaykColors.textPrimary,
                          fontFamily: 'Inter',
                        ),
                      ),
                      Text(
                        tr(locale, 'profile.view'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: PaykColors.primary,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const _SocialCheckBadge(type: _SocialBadgeType.sms),
                      if (showGoogle) ...[
                        const SizedBox(width: 12),
                        _SocialCheckBadge(
                          key: const ValueKey('details-method-google'),
                          type: _SocialBadgeType.google,
                          isConnected: isGoogleLinked,
                        ),
                      ],
                      const SizedBox(width: 12),
                      _SocialCheckBadge(
                        type: _SocialBadgeType.telegram,
                        isConnected: isTelegramLinked,
                      ),
                    ],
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

/// 7. Карточка «Удаление аккаунта»
class _DeleteAccountCard extends StatelessWidget {
  const _DeleteAccountCard({required this.locale, required this.onDelete});

  final String locale;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(locale, 'profile.deleteAccount'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(locale, 'profile.deleteAccountHint'),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: PaykColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onDelete,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: PaykColors.danger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(tr(locale, 'profile.delete')),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// ДИАЛОГИ РЕДАКТИРОВАНИЯ И ВЫХОДА ДЕТАЛЬНОГО ПРОФИЛЯ
// -----------------------------------------------------------------------------

Future<void> showEditProfileSheet(
  BuildContext context,
  WidgetRef ref,
  Member member, {
  bool dobVerified = false,
}) async {
  final saved = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: PaykColors.sheet,
    sheetAnimationStyle: PaykMotion.sheetStyle(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => _EditProfileSheet(
      member: member,
      dobVerified: dobVerified,
    ),
  );
  if (saved != null && context.mounted) {
    ref.invalidate(meProvider);
    showPaykMessage(context, saved);
  }
}

class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({
    required this.member,
    this.dobVerified = false,
  });

  final Member member;
  final bool dobVerified;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

final _profileEmailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  late final TextEditingController _first = TextEditingController(
    text: widget.member.firstName,
  );
  late final TextEditingController _last = TextEditingController(
    text: widget.member.lastName,
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.member.email ?? '',
  );
  late final TextEditingController _city = TextEditingController(
    text: widget.member.city ?? '',
  );
  late final DateTime? _storedBirth = DateTime.tryParse(
    widget.member.birthDate ?? '',
  );
  late final TextEditingController _day = TextEditingController(
    text: _storedBirth == null ? '' : '${_storedBirth.day}',
  );
  late int? _month = _storedBirth?.month;
  late final TextEditingController _year = TextEditingController(
    text: _storedBirth == null
        ? (widget.member.birthYear != null ? '${widget.member.birthYear}' : '')
        : '${_storedBirth.year}',
  );
  late String _gender =
      widget.member.gender == 'm' || widget.member.gender == 'f'
      ? widget.member.gender!
      : '';
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _day.addListener(_onBirthFieldChanged);
    _year.addListener(_onBirthFieldChanged);
  }

  void _onBirthFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _day.removeListener(_onBirthFieldChanged);
    _year.removeListener(_onBirthFieldChanged);
    _first.dispose();
    _last.dispose();
    _email.dispose();
    _city.dispose();
    _day.dispose();
    _year.dispose();
    super.dispose();
  }

  bool get _birthLocked => widget.member.birthDateLocked || widget.dobVerified;

  bool get _hasBirthInput {
    if (_birthLocked) return false;
    final hadDate =
        widget.member.birthDate != null && widget.member.birthDate!.isNotEmpty;
    if (hadDate) return false;
    return _day.text.trim().isNotEmpty &&
        _month != null &&
        _year.text.trim().length == 4;
  }

  Future<void> _save() async {
    final locale = ref.read(localeProvider);
    final firstName = _first.text.trim();
    final lastName = _last.text.trim();
    final email = _email.text.trim();
    if (!_hasLetter(firstName) || !_hasLetter(lastName)) {
      setState(() => _error = tr(locale, 'profile.needName'));
      return;
    }
    if (email.isNotEmpty &&
        (!_profileEmailPattern.hasMatch(email) || email.length > 255)) {
      setState(() => _error = tr(locale, 'reg.emailInvalid'));
      return;
    }
    String? birthDate;
    var addingDate = false;
    if (!_birthLocked) {
      final lockedYear = widget.member.birthYear;
      final onlyPrefilledYear =
          _day.text.trim().isEmpty &&
          _month == null &&
          lockedYear != null &&
          _year.text.trim() == '$lockedYear';
      if (!onlyPrefilledYear) {
        final first = lockedYear != null
            ? DateTime(lockedYear, 1, 1)
            : DateTime(1920);
        final last = lockedYear != null
            ? DateTime(lockedYear, 12, 31)
            : latestBirthDate(DateTime.now());
        final birth = parseBirthDate(
          day: _day.text,
          month: _month == null ? '' : '$_month',
          year: _year.text,
          first: first,
          last: last,
        );
        if (!birth.isOk && !birth.isEmpty) {
          final isWrongLockedYear =
              lockedYear != null &&
              birth.date == null &&
              int.tryParse(_year.text.trim()) != null &&
              int.tryParse(_year.text.trim()) != lockedYear;
          setState(
            () => _error = isWrongLockedYear
                ? tr(locale, 'edit.yearLocked', {'year': '$lockedYear'})
                : birthDateError(locale, birth, first, last),
          );
          return;
        }
        if (birth.date != null) {
          if (lockedYear != null && birth.date!.year != lockedYear) {
            setState(
              () => _error = tr(locale, 'edit.yearLocked', {
                'year': '$lockedYear',
              }),
            );
            return;
          }
          birthDate =
              '${birth.date!.year.toString().padLeft(4, '0')}-${birth.date!.month.toString().padLeft(2, '0')}-${birth.date!.day.toString().padLeft(2, '0')}';
          final hadDate =
              widget.member.birthDate != null &&
              widget.member.birthDate!.isNotEmpty;
          addingDate = !hadDate;
        }
      }
      if (addingDate) {
        final confirmed = await PaykMotion.showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tr(locale, 'edit.confirmDateTitle')),
            content: Text(tr(locale, 'edit.confirmDateText')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr(locale, 'common.cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr(locale, 'edit.confirmDateYes')),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final initialEmail = (widget.member.email ?? '').trim();
      final city = _city.text.trim();
      final initialCity = (widget.member.city ?? '').trim();
      await ref
          .read(sessionProvider.notifier)
          .updateProfile(
            firstName: firstName,
            lastName: lastName,
            email: email != initialEmail ? email : null,
            birthDate: _birthLocked ? null : birthDate,
            gender: _gender,
            city: city != initialCity ? city : null,
          );
      if (!mounted) return;
      final bonus = widget.member.dobBonus ?? 0;
      final message = addingDate && bonus > 0
          ? tr(locale, 'edit.bonusAdded', {'bonus': formatMoneyAuto(bonus)})
          : tr(locale, 'profile.saved');
      Navigator.pop(context, message);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    return _KeyboardInset(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 16),
              Text(
                tr(locale, 'profile.editTitle'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: PaykColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr(locale, 'profile.editHint'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: PaykColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _first,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                enabled: !_busy,
                decoration: _fieldDecoration(tr(locale, 'profile.firstName')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _last,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                enabled: !_busy,
                decoration: _fieldDecoration(tr(locale, 'profile.lastName')),
              ),
              const SizedBox(height: 18),
              Text(
                tr(locale, 'profile.birth'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              if (_birthLocked)
                Text(
                  _birthLabel(widget.member.birthDate, locale),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                )
              else ...[
                BirthDateFields(
                  day: _day,
                  month: _month,
                  year: _year,
                  locale: locale,
                  onMonth: (value) => setState(() => _month = value),
                  dayLabel: tr(locale, 'profile.birthDay'),
                  monthLabel: tr(locale, 'profile.birthMonth'),
                  yearLabel: tr(locale, 'profile.birthYear'),
                  enabled: !_busy,
                  decoration: _fieldDecoration,
                ),
                const SizedBox(height: 6),
                Text(
                  widget.member.birthYear != null
                      ? '${tr(locale, 'edit.yearLocked', {'year': '${widget.member.birthYear}'})}. ${tr(locale, 'edit.dateAddHint')}'
                      : tr(locale, 'edit.dateAddHint'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PaykColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              TextField(
                key: const ValueKey('edit-email-field'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                maxLength: 255,
                enabled: !_busy,
                decoration: _fieldDecoration(
                  tr(locale, 'profile.email'),
                ).copyWith(counterText: ''),
              ),
              const SizedBox(height: 18),
              Text(
                tr(locale, 'profile.gender'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _GenderChoice(
                      label: tr(locale, 'profile.male'),
                      selected: _gender == 'm',
                      onTap: _busy
                          ? null
                          : () => setState(
                              () => _gender = _gender == 'm' ? '' : 'm',
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GenderChoice(
                      label: tr(locale, 'profile.female'),
                      selected: _gender == 'f',
                      onTap: _busy
                          ? null
                          : () => setState(
                              () => _gender = _gender == 'f' ? '' : 'f',
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                key: const ValueKey('edit-city-field'),
                controller: _city,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                maxLength: 64,
                enabled: !_busy,
                decoration: _fieldDecoration(tr(locale, 'edit.city')).copyWith(
                  hintText: tr(locale, 'edit.cityPh'),
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PaykColors.danger,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('edit-profile-save'),
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy
                      ? tr(locale, 'profile.saving')
                      : (_hasBirthInput && (widget.member.dobBonus ?? 0) > 0)
                      ? tr(locale, 'edit.saveBonus', {
                          'bonus': formatMoneyAuto(widget.member.dobBonus!),
                        })
                      : tr(locale, 'profile.save'),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: Text(tr(locale, 'common.cancel')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Клавиатурный отступ отдельно от формы: поля даты не пересобираются на каждом кадре клавиатуры.
class _KeyboardInset extends StatelessWidget {
  const _KeyboardInset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: child,
    );
  }
}

class _GenderChoice extends StatelessWidget {
  const _GenderChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PaykPressable(
      enabled: onTap != null,
      scaleDown: PaykMotion.scaleButton,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: PaykMotion.duration(context, PaykMotion.fast),
            curve: PaykMotion.easeOut,
            decoration: BoxDecoration(
              color: selected ? PaykColors.primary : PaykColors.tile,
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : PaykColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _fieldDecoration(String label) {
  return InputDecoration(
    labelText: label,
    filled: true,
    fillColor: PaykColors.tile,
  );
}

bool _hasLetter(String value) => value.runes.any(
  (code) => String.fromCharCode(code).contains(RegExp(r'\p{L}', unicode: true)),
);

String _birthLabel(String? raw, String locale) {
  if (raw == null || raw.isEmpty) return tr(locale, 'profile.notSetDate');
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return formatDate(parsed);
}

String _genderLabel(String? raw, String locale) {
  return switch (raw) {
    'm' => tr(locale, 'profile.male'),
    'f' => tr(locale, 'profile.female'),
    _ => tr(locale, 'profile.notSetGender'),
  };
}

Future<void> _confirmLogout(
  BuildContext context,
  WidgetRef ref,
  String locale,
) async {
  final confirmed = await PaykMotion.showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr(locale, 'profile.logoutTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr(locale, 'profile.logoutText')),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: PaykColors.tile,
              foregroundColor: PaykColors.textPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(tr(locale, 'common.cancel')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: PaykColors.bad,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(tr(locale, 'profile.logout')),
          ),
        ],
      ),
    ),
  );

  if (confirmed == true) {
    await ref.read(sessionProvider.notifier).logout();
    ref.invalidate(meProvider);
    ref.invalidate(historyProvider);
    ref.invalidate(friendsProvider);
  }
}

Future<void> _confirmDeleteAccount(
  BuildContext context,
  WidgetRef ref,
  String locale,
) async {
  final confirmed = await PaykMotion.showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr(locale, 'profile.deleteTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr(locale, 'profile.deleteText')),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: PaykColors.tile,
              foregroundColor: PaykColors.textPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(tr(locale, 'common.cancel')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: PaykColors.bad,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(tr(locale, 'profile.deleteForever')),
          ),
        ],
      ),
    ),
  );

  if (confirmed == true) {
    try {
      await ref.read(sessionProvider.notifier).deleteAccount();
      ref.invalidate(meProvider);
      ref.invalidate(historyProvider);
      ref.invalidate(friendsProvider);
    } catch (error) {
      if (context.mounted) showPaykMessage(context, errorText(error));
    }
  }
}

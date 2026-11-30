import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_avatar.dart';
import '../../data/models/models.dart';
import 'quick_action_cards.dart';

/// Фиолетовая шапка Главного экрана в стиле UDC:
/// - Градиент Color(0xFF9F72E7) -> Color(0xFF8574E6)
/// - Скругление нижних углов 24 dp
/// - Аватар 48x48 dp с рамкой
/// - Заголовок «Привет, [Имя]!» и подзаголовок «С возвращением!»
/// - Кнопки QR-сканера и уведомлений в контейнерах 0x38FFFFFF
/// - Встроенные карточки быстрого доступа QuickActionCards
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.account,
    required this.locale,
    required this.onScannerTap,
    required this.onNotificationsTap,
    required this.onProfileTap,
    required this.onCodeTap,
    required this.onCompaniesTap,
    required this.onCertificatesTap,
    this.activePromoCodes,
  });

  final Account account;
  final String locale;
  final VoidCallback onScannerTap;
  final VoidCallback onNotificationsTap;
  final VoidCallback onProfileTap;
  final VoidCallback onCodeTap;
  final VoidCallback onCompaniesTap;
  final VoidCallback onCertificatesTap;
  final int? activePromoCodes;

  @override
  Widget build(BuildContext context) {
    final member = account.member;
    final rawName = member.firstName.trim();
    final firstName = rawName.isNotEmpty ? rawName : 'Фарзод';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Эластичная подложка шапки для iOS BouncingScrollPhysics (устраняет белую полосу сверху при pull-to-refresh / overscroll)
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              // Верхняя панель: Аватар + Приветствие + Кнопки действий
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: PaykPressable(
                        scaleDown: PaykMotion.scaleSubtle,
                        onTap: onProfileTap,
                        child: Row(
                          children: [
                            PaykAvatar(member: member, size: 48, ring: true),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr(locale, 'home.hello', {
                                      'name': firstName,
                                    }),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15.0,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.1,
                                      color: PaykColors.textOnHeader,
                                    ),
                                  ),
                                  const SizedBox(height: 1.5),
                                  Text(
                                    tr(locale, 'home.welcomeBack'),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w500,
                                      color: PaykColors.textOnHeaderSubtitle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Кнопка уведомлений (колокольчик)
                    _HeaderIconButton(
                      iconWidget: const Bell3dIcon(
                        size: 24,
                        fallbackColor: Colors.white,
                      ),
                      tooltip: tr(locale, 'home.notifications'),
                      onTap: onNotificationsTap,
                      badgeCount: account.messagesUnread,
                    ),
                    const SizedBox(width: 8),

                    // Кнопка QR-сканера
                    _HeaderIconButton(
                      iconWidget: const QrCode3dIcon(
                        size: 24,
                        fallbackColor: Colors.white,
                      ),
                      tooltip: tr(locale, 'home.qrScanner'),
                      onTap: onScannerTap,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Горизонтальные карточки быстрых действий
              QuickActionCards(
                account: account,
                locale: locale,
                onOpenCode: onCodeTap,
                onOpenCompanies: onCompaniesTap,
                onOpenCertificates: onCertificatesTap,
                activePromoCodes: activePromoCodes,
              ),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ],
    );
  }
}

/// Полупрозрачная квадратная кнопка хедера 42x42 dp со скруглением 14 dp
class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.iconWidget,
    required this.tooltip,
    required this.onTap,
    this.badgeCount = 0,
  });

  final Widget iconWidget;
  final String tooltip;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: PaykPressable(
        scaleDown: PaykMotion.scaleIcon,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: PaykColors.headerButtonBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  iconWidget,
                  if (badgeCount > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: PaykColors.orange,
                          shape: BoxShape.circle,
                        ),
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/strings.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import 'gift_code_widget.dart';

/// Карточка личного подарка в «Моих подарках»: фото, название и размер, текст магазина,
/// срок получения, статус и кнопка кода кассиру (для `sent`).
/// Открыт ли код, управляется экраном (`codeOpen`) — живым всегда держим ровно один код.
class PersonalGiftCard extends ConsumerWidget {
  const PersonalGiftCard({
    super.key,
    required this.gift,
    required this.locale,
    required this.codeOpen,
    required this.onShow,
    required this.onHide,
    required this.onChanged,
  });

  final PersonalGiftItem gift;
  final String locale;
  final bool codeOpen;
  final VoidCallback onShow;
  final VoidCallback onHide;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = gift.isWaiting;
    final showCode = live && codeOpen;
    final photoUrl = jobLogoUrl(gift.photo);
    final companyLogoUrl = jobLogoUrl(gift.company?.logo);

    final statusIcon = switch (gift.status) {
      'picked' => Icons.check_circle_outline_rounded,
      'cancelled' => Icons.cancel_outlined,
      'expired' => Icons.timer_off_outlined,
      _ => Icons.card_giftcard_rounded,
    };
    final statusColor = switch (gift.status) {
      'picked' => PaykColors.success,
      'sent' => PaykColors.primary,
      _ => PaykColors.textMuted,
    };

    return Opacity(
      opacity: live ? 1.0 : 0.9,
      child: Container(
        key: ValueKey('personal-gift-card-${gift.id}'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PaykColors.sheet,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PaykColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: photoUrl.isNotEmpty
                      ? Image.network(
                          photoUrl,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _GiftPlaceholder(),
                        )
                      : _GiftPlaceholder(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        personalGiftTitle(locale, gift.name, gift.size),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PaykColors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      if (gift.note != null &&
                          gift.note!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          gift.note!.trim(),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            height: 1.35,
                            color: PaykColors.textSecondary,
                          ),
                        ),
                      ],
                      if (gift.company != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (companyLogoUrl.isNotEmpty) ...[
                              ClipOval(
                                child: Image.network(
                                  companyLogoUrl,
                                  width: 20,
                                  height: 20,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                gift.company!.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  color: PaykColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (live) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.event_available_outlined,
                      size: 17,
                      color: PaykColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(locale, 'pgift.until', {
                        'date': formatGiftDate(gift.validTo),
                      }),
                      key: ValueKey('personal-gift-until-${gift.id}'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: PaykColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(statusIcon, size: 17, color: statusColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    personalGiftStatusText(
                      locale,
                      gift.status,
                      pickedAt: gift.pickedAt,
                    ),
                    key: ValueKey('personal-gift-status-${gift.id}'),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (live) ...[
              if (showCode) ...[
                GiftCodeWidget(
                  key: ValueKey('personal-gift-code-${gift.id}'),
                  giftId: gift.id,
                  loader: () =>
                      ref.read(giftsApiProvider).personalCode(gift.id),
                  onClosed: () {
                    onHide();
                    onChanged();
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  key: ValueKey('personal-gift-hide-${gift.id}'),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onHide();
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(tr(locale, 'pgift.hide')),
                ),
              ] else ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: ValueKey('personal-gift-show-${gift.id}'),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onShow();
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.qr_code_rounded, size: 20),
                  label: Text(tr(locale, 'pgift.show')),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _GiftPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: PaykColors.primary,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.card_giftcard_rounded,
        color: Colors.white,
        size: 28,
      ),
    );
  }
}

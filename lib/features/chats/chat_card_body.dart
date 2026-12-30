import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/strings.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/message.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/providers.dart';

/// Тело карточки поздравления, проверки паспорта или личного подарка в чате магазина.
/// Кнопка с `route` ведёт на экран приложения (работает всегда); без `route` —
/// отправляет ответ `POST /me/chats/{thread_id}/action`, после чего лента перечитывается целиком.
class StoreChatCardBody extends ConsumerStatefulWidget {
  const StoreChatCardBody({
    super.key,
    required this.message,
    required this.locale,
    required this.onAnswered,
    this.onNavigate,
    this.textColor = PaykColors.textPrimary,
  });

  /// Цвет текста пузыря: карточка заказа торта приходит и от самого клиента.
  final Color textColor;
  final StoreChatMessage message;
  final String locale;
  final VoidCallback onAnswered;
  final void Function(String route)? onNavigate;

  @override
  ConsumerState<StoreChatCardBody> createState() => _StoreChatCardBodyState();
}

class _StoreChatCardBodyState extends ConsumerState<StoreChatCardBody> {
  String? _busyId;

  Future<void> _press(ChatCardButton button) async {
    final route = button.route?.trim();
    if (route != null && route.isNotEmpty) {
      HapticFeedback.lightImpact();
      if (widget.onNavigate != null) {
        widget.onNavigate!(route);
      } else {
        GoRouter.maybeOf(context)?.push(route);
      }
      return;
    }
    final card = widget.message.card;
    if (card?.done != null || _busyId != null) return;

    HapticFeedback.selectionClick();
    setState(() => _busyId = button.id);
    try {
      await ref
          .read(chatsApiProvider)
          .action(widget.message.threadId, widget.message.id, button.id);
      if (mounted) {
        ref.invalidate(meProvider);
        ref.invalidate(historyProvider);
      }
    } catch (err) {
      if (mounted) {
        showPaykMessage(context, errorText(err));
      }
    } finally {
      if (mounted) {
        setState(() => _busyId = null);
      }
      widget.onAnswered();
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final card = msg.card;
    final locale = widget.locale;
    final buttons = card?.buttons ?? const <ChatCardButton>[];
    final done = card?.done;

    ChatCardButton? chosen;
    if (done != null) {
      for (final b in buttons) {
        if (b.id == done.action) {
          chosen = b;
          break;
        }
      }
    }

    // Личный подарок: фото сверху и статус снизу (синхронизируется сервером при перечитывании ленты).
    final isPersonal = card?.type == 'personal_gift';
    final rawPhoto = isPersonal ? card?.data['photo'] : null;
    final photoUrl = rawPhoto is String ? jobLogoUrl(rawPhoto) : '';
    final rawStatus = isPersonal ? card?.data['status'] : null;
    final personalStatus = rawStatus is String && rawStatus.trim().isNotEmpty
        ? rawStatus.trim()
        : null;

    return Column(
      key: ValueKey('chat-card-${msg.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (photoUrl.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              photoUrl,
              key: ValueKey('chat-card-photo-${msg.id}'),
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                height: 120,
                decoration: BoxDecoration(
                  color: PaykColors.brandSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Gift3dIcon(size: 44),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (msg.text != null && msg.text!.isNotEmpty)
          Text(
            msg.text!,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              height: 1.38,
              color: widget.textColor,
            ),
          ),
        if (personalStatus != null) ...[
          const SizedBox(height: 8),
          Text(
            personalGiftStatusText(locale, personalStatus),
            key: ValueKey('chat-card-status-${msg.id}'),
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: personalStatus == 'picked'
                  ? PaykColors.success
                  : personalStatus == 'sent'
                  ? PaykColors.primary
                  : PaykColors.textMuted,
            ),
          ),
        ],
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _CardButton(
              button: buttons[i],
              locale: locale,
              picked: chosen?.id == buttons[i].id,
              busy: _busyId == buttons[i].id,
              inactive:
                  (buttons[i].route == null || buttons[i].route!.trim().isEmpty) &&
                  (done != null || (_busyId != null && _busyId != buttons[i].id)),
              onPressed: () => _press(buttons[i]),
            ),
          ],
        ],
        if (done != null) ...[
          const SizedBox(height: 8),
          Text(
            tr(locale, 'chats.cardDone', {
              'answer': chosen != null ? chosen.label(locale) : done.action,
            }),
            key: ValueKey('chat-card-done-${msg.id}'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: PaykColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.button,
    required this.locale,
    required this.picked,
    required this.busy,
    required this.inactive,
    required this.onPressed,
  });

  final ChatCardButton button;
  final String locale;
  final bool picked;
  final bool busy;
  final bool inactive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = picked ? PaykColors.primary : Colors.white;
    final fg = picked
        ? Colors.white
        : inactive
        ? PaykColors.textMuted
        : PaykColors.primary;
    final border = picked
        ? PaykColors.primary
        : inactive
        ? PaykColors.border
        : PaykColors.primary.withValues(alpha: 0.42);

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        key: ValueKey('chat-card-btn-${button.id}'),
        onPressed: inactive ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg,
          disabledForegroundColor: fg,
          side: BorderSide(color: border),
          minimumSize: const Size.fromHeight(44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) ...[
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              ),
              const SizedBox(width: 8),
            ] else if (picked) ...[
              const Icon(Icons.check_rounded, size: 17, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                button.label(locale),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

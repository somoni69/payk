import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_api.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/providers.dart';
import '../gifts/passport_upload_block.dart';
import '../jobs/widgets/jobs_widgets.dart';
import 'chat_card_body.dart';

/// Вычисляет `after` для опроса чата магазина: id первого своего непрочитанного
/// сообщения минус 1 среди последних 30 сообщений, иначе id последнего сообщения.
int? computeStoreChatCursor(List<StoreChatMessage> items) {
  if (items.isEmpty) return null;
  final last = items.last.id;
  final start = items.length > 30 ? items.length - 30 : 0;
  StoreChatMessage? firstUnread;
  for (var i = start; i < items.length; i++) {
    final m = items[i];
    if (m.side == 'member' && (m.readAt == null || m.readAt!.isEmpty)) {
      firstUnread = m;
      break;
    }
  }
  final after = firstUnread != null
      ? (last < firstUnread.id - 1 ? last : firstUnread.id - 1)
      : last;
  return after > 0 ? after : null;
}

/// Исправления, которых ещё нет на экране: сервер присылает `edited` в каждом
/// ответе, поэтому берём только известные сообщения с другим `editedAt`.
List<StoreChatMessage> newStoreChatEdits(
  List<StoreChatMessage> known,
  List<StoreChatMessage> edited,
) {
  if (edited.isEmpty) return const [];
  final byId = {for (final m in known) m.id: m};
  return [
    for (final m in edited)
      if (byId[m.id] case final old? when old.editedAt != m.editedAt) m,
  ];
}

/// Определяет id карточки, под которой нужно показать блок загрузки фото паспорта
/// (последняя карточка `card.type == 'bday'`, если её `kind` в [passportUploadCardKinds]
/// и в `GET /me` `gift.status == 'hidden'` и `!gift.checking`).
int? passportUploadTargetMessageId(
  List<StoreChatMessage>? items,
  GiftView? gift,
) {
  if (items == null || items.isEmpty) return null;
  if (gift == null || gift.status != 'hidden' || gift.checking) return null;
  for (var i = items.length - 1; i >= 0; i--) {
    final m = items[i];
    if (m.kind == 'card' && m.card?.type == 'bday') {
      final kind = m.card?.kind ?? '';
      return passportUploadCardKinds.contains(kind) ? m.id : null;
    }
  }
  return null;
}

const _stateChangingCardKinds = <String>{
  'bday_doc_sent',
  'bday_open',
  'bday_open_staff',
  'bday_manual',
  'bday_foreign',
  'bday_dup',
  'bday_expired',
  'bday_revoked',
  'bday_alt_done',
  'bday_choose',
  'bday_choose_staff',
  'bday_chosen',
  'bday_auto',
  'bday_used_pct',
  'bday_verified',
  'bday_late',
  'bday_cake_ok',
  'bday_cake_no',
  'bday_relative',
  'bday_anniversary',
};

/// Экран переписки клиента со своим магазином (`/chats/:id`).
/// Поддерживает:
/// - опрос каждые 4 с только на переднем плане и полное обновление раз в 4 мин;
/// - галочки «отправлено / доставлено / прочитано», имя сотрудника, автоответ «авто»;
/// - текст (до 2000), фото (до 1600 px) и файлы (до 10 МБ; без голосовых/видео);
/// - карточки поздравлений, проверки паспорта и личных подарков;
/// - блок загрузки фото паспорта с согласием под последней карточкой ДР.
class StoreChatScreen extends ConsumerStatefulWidget {
  const StoreChatScreen({
    super.key,
    required this.threadId,
    this.onNavigate,
  });

  final int threadId;
  final void Function(String route)? onNavigate;

  @override
  ConsumerState<StoreChatScreen> createState() => _StoreChatScreenState();
}

class _StoreChatScreenState extends ConsumerState<StoreChatScreen>
    with WidgetsBindingObserver {
  static const _pollInterval = Duration(seconds: 4);
  static const _relinkInterval = Duration(minutes: 4);
  static const _textMax = 2000;
  static const _maxFileBytes = 10 * 1024 * 1024;
  static const _allowedExts = [
    'pdf',
    'doc',
    'docx',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
  ];

  final _scrollCtrl = ScrollController();
  final _inputCtrl = TextEditingController();
  final _imagePicker = ImagePicker();

  StoreThread? _thread;
  List<StoreChatMessage>? _items;
  String? _error;
  var _off = false;
  String? _sending; // 'text' | 'file'
  var _inFlight = false;
  var _wantFull = false;
  var _foreground = true;
  var _relinkAt = DateTime.now().add(_relinkInterval);
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(activeStoreChatThreadIdProvider.notifier)
          .setActive(widget.threadId);
    });
    _load(full: true);
    _startPolling();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    try {
      final active = ref.read(activeStoreChatThreadIdProvider);
      if (active == widget.threadId) {
        ref.read(activeStoreChatThreadIdProvider.notifier).setActive(null);
      }
    } catch (_) {}
    _scrollCtrl.dispose();
    _inputCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nowForeground = state == AppLifecycleState.resumed;
    _foreground = nowForeground;
    if (nowForeground && !_off) {
      _startPolling();
      _load(full: DateTime.now().isAfter(_relinkAt));
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) {
      if (!_foreground || !mounted || _off) return;
      final relink = DateTime.now().isAfter(_relinkAt);
      _load(full: relink);
    });
  }

  List<StoreChatMessage> _merge(
    List<StoreChatMessage> prev,
    List<StoreChatMessage> fresh,
  ) {
    if (fresh.isEmpty) return prev;
    final byId = <int, StoreChatMessage>{for (final m in prev) m.id: m};
    for (final m in fresh) {
      byId[m.id] = m;
    }
    return byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    final pos = _scrollCtrl.position;
    return pos.maxScrollExtent - pos.pixels < 200;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
    });
  }

  Future<void> _load({required bool full}) async {
    if (_inFlight) {
      if (full) _wantFull = true;
      return;
    }
    _inFlight = true;
    try {
      final prev = _items ?? const <StoreChatMessage>[];
      final knownIds = {for (final m in prev) m.id};
      final firstLoad = prev.isEmpty;
      final shouldStick = firstLoad || _isNearBottom();

      final page = await ref.read(chatsApiProvider).messages(
        widget.threadId,
        after: full ? null : computeStoreChatCursor(prev),
      );
      if (!mounted) return;

      final nextItems = full
          ? page.items
          : _merge(prev, [
              ...newStoreChatEdits(prev, page.edited),
              ...page.items,
            ]);
      if (full) {
        _relinkAt = DateTime.now().add(_relinkInterval);
      }

      setState(() {
        _thread = page.thread;
        _items = nextItems;
        _error = null;
        _off = false;
      });
      if (shouldStick) _scrollToBottom();

      final freshStaff = page.items
          .where((m) => m.side == 'staff' && !knownIds.contains(m.id))
          .toList();
      final hasStateChangeCard = freshStaff.any(
        (m) =>
            m.kind == 'card' &&
            _stateChangingCardKinds.contains(m.card?.kind ?? ''),
      );
      if (hasStateChangeCard) {
        ref.invalidate(meProvider);
      }

      if ((firstLoad || freshStaff.isNotEmpty || page.thread.memberUnread > 0) &&
          _foreground) {
        ref.read(chatsApiProvider).read(widget.threadId).then((_) {
          if (mounted) ref.invalidate(meProvider);
        }).catchError((_) {});
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      if (isChatDisabledError(err)) {
        _pollTimer?.cancel();
        setState(() => _off = true);
      } else if ((_items == null || _items!.isEmpty) || err.status == 404) {
        setState(() => _error = errorText(err));
      }
    } catch (err) {
      if (!mounted) return;
      if (_items == null || _items!.isEmpty) {
        setState(() => _error = errorText(err));
      }
    } finally {
      _inFlight = false;
      if (mounted && _wantFull && !_off) {
        _wantFull = false;
        unawaited(_load(full: true));
      }
    }
  }

  void _appendSent(StoreChatMessage msg) {
    setState(() {
      _items = _merge(_items ?? const [], [msg]);
    });
    _scrollToBottom();
    // Вне рабочих часов сервер сразу добавляет автоответ — подтягиваем без ожидания опроса.
    unawaited(_load(full: false));
  }

  Future<void> _submitText() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _sending != null) return;
    final clipped = text.length > _textMax ? text.substring(0, _textMax) : text;
    setState(() => _sending = 'text');
    try {
      final msg = await ref
          .read(chatsApiProvider)
          .send(widget.threadId, clipped);
      if (!mounted) return;
      _inputCtrl.clear();
      _appendSent(msg);
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      if (isChatDisabledError(err)) {
        _pollTimer?.cancel();
        setState(() => _off = true);
      }
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  Future<void> _sendFile(
    String path,
    String name, {
    required String kind,
    required String locale,
  }) async {
    final size = await File(path).length();
    if (!mounted) return;
    if (size > _maxFileBytes) {
      showPaykMessage(context, tr(locale, 'jobs.r.fileTooBig'));
      return;
    }
    setState(() => _sending = 'file');
    try {
      final msg = await ref.read(chatsApiProvider).sendFile(
        widget.threadId,
        path,
        kind: kind,
        filename: name,
      );
      if (!mounted) return;
      _appendSent(msg);
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      if (isChatDisabledError(err)) {
        _pollTimer?.cancel();
        setState(() => _off = true);
      }
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  Future<void> _openAttachMenu(String locale) async {
    if (_sending != null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: PaykColors.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_outlined,
                color: PaykColors.primary,
              ),
              title: Text(tr(locale, 'jobs.chat.attachPhoto')),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(
                Icons.camera_alt_outlined,
                color: PaykColors.primary,
              ),
              title: Text(tr(locale, 'jobs.chat.attachCamera')),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(
                Icons.attach_file_rounded,
                color: PaykColors.primary,
              ),
              title: Text(tr(locale, 'jobs.chat.attachFile')),
              onTap: () => Navigator.pop(ctx, 'file'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;

    if (choice == 'gallery' || choice == 'camera') {
      final picked = await _imagePicker.pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (picked != null && mounted) {
        await _sendFile(
          picked.path,
          picked.name.isNotEmpty ? picked.name : 'photo.jpg',
          kind: 'photo',
          locale: locale,
        );
      }
      return;
    }

    if (choice == 'file') {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _allowedExts,
      );
      if (picked != null && picked.path != null && mounted) {
        final isImg = isImageFileName(picked.name);
        await _sendFile(
          picked.path!,
          picked.name,
          kind: isImg ? 'photo' : 'file',
          locale: locale,
        );
      }
    }
  }

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      GoRouter.maybeOf(context)?.go('/chats');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(storeChatRefreshTickProvider, (_, _) {
      if (mounted && !_off) _load(full: true);
    });

    final locale = ref.watch(localeProvider);
    final account = ref.watch(meProvider).asData?.value;
    final thread = _thread;
    final items = _items;
    // В чате другой компании проверки паспорта нет: она у своего магазина.
    final gift = account?.gift;
    final ownChat = gift?.threadId == null || gift!.threadId == widget.threadId;
    final uploadUnderId = ownChat
        ? passportUploadTargetMessageId(items, gift)
        : null;

    if (_off) {
      return Scaffold(
        backgroundColor: PaykColors.canvas,
        appBar: AppBar(
          backgroundColor: PaykColors.canvas,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: PaykColors.textPrimary,
            ),
            onPressed: _goBack,
          ),
          title: Text(
            tr(locale, 'chats.title'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: EmptyState(
              key: const ValueKey('store-chat-off'),
              iconWidget: const Speech3dIcon(size: 46),
              title: tr(locale, 'chats.offTitle'),
              body: tr(locale, 'chats.offText'),
              actionLabel: tr(locale, 'common.back'),
              onAction: _goBack,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: AppBar(
        backgroundColor: PaykColors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: PaykColors.textPrimary,
          ),
          onPressed: _goBack,
        ),
        titleSpacing: 0,
        title: thread == null
            ? const SkeletonBox(height: 36, width: 180, radius: 10)
            : Row(
                children: [
                  CompanyLogo(
                    logo: thread.company.logo,
                    size: 38,
                    fallback: const Gem3dIcon(size: 26),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      thread.company.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
      ),
      body: _error != null && items == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ErrorState(
                      message: _error!,
                      onRetry: () => _load(full: true),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        final router = GoRouter.maybeOf(context);
                        if (router != null) {
                          router.go('/chats');
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                      child: Text(tr(locale, 'chats.toList')),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: items == null
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: SkeletonBox(
                                  height: 44,
                                  width: 220,
                                  radius: 18,
                                ),
                              ),
                              SizedBox(height: 12),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SkeletonBox(
                                  height: 56,
                                  width: 240,
                                  radius: 18,
                                ),
                              ),
                            ],
                          ),
                        )
                      : items.isEmpty
                      ? Center(
                          child: EmptyState(
                            key: const ValueKey('store-chat-empty'),
                            iconWidget: const Speech3dIcon(size: 46),
                            title: tr(locale, 'chats.emptyTitle'),
                            body: tr(locale, 'chats.emptyText'),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final msg = items[index];
                            final dt = DateTime.tryParse(msg.createdAt);
                            final prevDt = index > 0
                                ? DateTime.tryParse(items[index - 1].createdAt)
                                : null;
                            final showDay =
                                dt != null &&
                                (prevDt == null ||
                                    !isSameCalendarDay(
                                      dayKeyOf(dt),
                                      dayKeyOf(prevDt),
                                    ));
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showDay)
                                  Center(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: PaykColors.tile,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          formatShortDate(dt),
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: PaykColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _StoreChatBubble(
                                    message: msg,
                                    locale: locale,
                                    onAnswered: () => _load(full: true),
                                    onNavigate: widget.onNavigate,
                                  ),
                                ),
                                if (msg.id == uploadUnderId)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: 10,
                                      right: 40,
                                    ),
                                    child: PassportUploadBlock(
                                      onSent: () {
                                        ref.invalidate(meProvider);
                                        _load(full: true);
                                        _scrollToBottom();
                                      },
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                ),
                if (thread != null)
                  Container(
                    key: const ValueKey('store-chat-composer'),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: PaykColors.border)),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            IconButton(
                              key: const ValueKey('store-chat-attach'),
                              tooltip: tr(locale, 'jobs.chat.attach'),
                              onPressed: _sending != null
                                  ? null
                                  : () => _openAttachMenu(locale),
                              icon: _sending == 'file'
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.attach_file_rounded,
                                      color: PaykColors.textSecondary,
                                    ),
                            ),
                            Expanded(
                              child: TextField(
                                key: const ValueKey('store-chat-input'),
                                controller: _inputCtrl,
                                minLines: 1,
                                maxLines: 4,
                                maxLength: _textMax,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  counterText: '',
                                  hintText: tr(locale, 'jobs.chat.placeholder'),
                                  filled: true,
                                  fillColor: PaykColors.tile,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    borderSide: const BorderSide(
                                      color: PaykColors.border,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    borderSide: const BorderSide(
                                      color: PaykColors.border,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              key: const ValueKey('store-chat-send'),
                              tooltip: tr(locale, 'jobs.chat.send'),
                              onPressed:
                                  _sending != null ||
                                      _inputCtrl.text.trim().isEmpty
                                  ? null
                                  : _submitText,
                              style: IconButton.styleFrom(
                                backgroundColor: PaykColors.primary,
                                foregroundColor: Colors.white,
                                fixedSize: const Size(46, 46),
                              ),
                              icon: _sending == 'text'
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.send_rounded, size: 20),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _StoreChatBubble extends StatelessWidget {
  const _StoreChatBubble({
    required this.message,
    required this.locale,
    required this.onAnswered,
    this.onNavigate,
  });

  final StoreChatMessage message;
  final String locale;
  final VoidCallback onAnswered;
  final void Function(String route)? onNavigate;

  @override
  Widget build(BuildContext context) {
    final mine = message.side == 'member';
    final file = message.file;
    final created = DateTime.tryParse(message.createdAt);
    final timeStr = created != null ? formatTimeOfDay(created) : '';
    final fg = mine ? Colors.white : PaykColors.textPrimary;
    final hasStaffMeta =
        !mine &&
        ((message.staffName != null && message.staffName!.trim().isNotEmpty) ||
            message.isAuto);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          key: ValueKey('store-chat-msg-${message.id}'),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: mine ? PaykColors.primary : PaykColors.tile,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 6),
              bottomRight: Radius.circular(mine ? 6 : 18),
            ),
            border: mine ? null : Border.all(color: PaykColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasStaffMeta) ...[
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (message.staffName != null &&
                        message.staffName!.trim().isNotEmpty)
                      Text(
                        message.staffName!.trim(),
                        key: ValueKey('msg-staff-name-${message.id}'),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PaykColors.primary,
                        ),
                      ),
                    if (message.isAuto)
                      Container(
                        key: ValueKey('msg-auto-${message.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: PaykColors.brandSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tr(locale, 'chats.auto'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
              ],
              if (message.kind == 'card')
                StoreChatCardBody(
                  message: message,
                  textColor: fg,
                  locale: locale,
                  onAnswered: onAnswered,
                  onNavigate: onNavigate,
                )
              else if (message.kind == 'text')
                Text(
                  message.text ?? '',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    height: 1.35,
                    color: fg,
                  ),
                )
              else if (message.kind == 'photo' && file != null)
                GestureDetector(
                  onTap: () => launchExternalUrl(jobFileUrl(file.url)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      jobFileUrl(file.url),
                      height: 200,
                      width: 220,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.image_outlined, color: fg),
                          const SizedBox(width: 6),
                          Text(
                            tr(locale, 'jobs.chat.photo'),
                            style: TextStyle(color: fg),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (message.kind == 'file' && file != null)
                InkWell(
                  onTap: () => launchExternalUrl(jobFileUrl(file.url)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.description_outlined, size: 28, color: fg),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                            Text(
                              formatFileSize(file.size),
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11.5,
                                color: fg.withValues(alpha: 0.75),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  tr(locale, 'jobs.chat.fileGone'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontStyle: FontStyle.italic,
                    color: fg.withValues(alpha: 0.75),
                  ),
                ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.editedAt != null) ...[
                      Text(
                        tr(locale, 'chats.edited'),
                        key: ValueKey('msg-edited-${message.id}'),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: fg.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      timeStr,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        color: fg.withValues(alpha: 0.72),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (mine) ...[
                      const SizedBox(width: 4),
                      _StoreTickIcon(tick: message.tickStatus),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoreTickIcon extends StatelessWidget {
  const _StoreTickIcon({required this.tick});

  final String tick;

  @override
  Widget build(BuildContext context) {
    final isRead = tick == 'read';
    final icon = tick == 'sent' ? Icons.check_rounded : Icons.done_all_rounded;
    return Icon(
      icon,
      size: 15,
      color: isRead
          ? const Color(0xFF9FE5FF)
          : Colors.white.withValues(alpha: 0.72),
    );
  }
}

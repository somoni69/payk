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
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import '../../data/providers.dart';
import 'widgets/jobs_voice_widgets.dart';
import 'widgets/jobs_widgets.dart';

/// Вычисляет `after` для опроса чата: id первого своего непрочитанного сообщения минус 1
/// (не дальше последних 30 сообщений), чтобы обновлялись галочки «доставлено / прочитано».
int? computeChatCursor(List<JobChatMessage> items) {
  if (items.isEmpty) return null;
  final last = items.last.id;
  final start = items.length > 30 ? items.length - 30 : 0;
  JobChatMessage? firstUnread;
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

/// Экран чата с компанией по вакансии:
/// - опрос каждые 4 секунды только на переднем плане;
/// - полное обновление каждые 4 минуты (подписанные ссылки живут 5 минут);
/// - галочки «отправлено / доставлено / прочитано»;
/// - быстрые вопросы, фото, файлы, голосовые `.m4a` до 2 мин;
/// - «Отправить мой номер», «Пожаловаться», «Заблокировать / Разблокировать».
class JobChatScreen extends ConsumerStatefulWidget {
  const JobChatScreen({super.key, required this.threadId});

  final int threadId;

  @override
  ConsumerState<JobChatScreen> createState() => _JobChatScreenState();
}

class _JobChatScreenState extends ConsumerState<JobChatScreen>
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

  JobThread? _thread;
  List<JobChatMessage>? _items;
  List<String> _quick = const [];
  String? _error;
  String? _sending; // 'text' | 'file' | 'voice'
  var _recording = false;
  var _inFlight = false;
  var _foreground = true;
  var _playingVoiceCount = 0;
  var _relinkAt = DateTime.now().add(_relinkInterval);
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(activeJobChatThreadIdProvider.notifier).setActive(widget.threadId);
    });
    _load(full: true);
    _startPolling();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    try {
      final active = ref.read(activeJobChatThreadIdProvider);
      if (active == widget.threadId) {
        ref.read(activeJobChatThreadIdProvider.notifier).setActive(null);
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
    if (nowForeground) {
      _startPolling();
      _load(full: false);
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) {
      if (!_foreground || !mounted) return;
      final relink =
          DateTime.now().isAfter(_relinkAt) && _playingVoiceCount == 0;
      _load(full: relink);
    });
  }

  List<JobChatMessage> _merge(
    List<JobChatMessage> prev,
    List<JobChatMessage> fresh,
  ) {
    if (fresh.isEmpty) return prev;
    final byId = <int, JobChatMessage>{for (final m in prev) m.id: m};
    for (final m in fresh) {
      byId[m.id] = m;
    }
    final list = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  bool _isNearBottom() {
    if (!_scrollCtrl.hasClients) return true;
    final pos = _scrollCtrl.position;
    return pos.maxScrollExtent - pos.pixels < 180;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
    });
  }

  Future<void> _load({required bool full}) async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      final prev = _items ?? const <JobChatMessage>[];
      final knownIds = {for (final m in prev) m.id};
      final firstLoad = prev.isEmpty;
      final shouldStick = firstLoad || _isNearBottom();

      final page = await ref.read(jobsApiProvider).chatMessages(
        widget.threadId,
        after: full ? null : computeChatCursor(prev),
      );
      if (!mounted) return;

      final nextItems = full ? page.items : _merge(prev, page.items);
      if (full) {
        _relinkAt = DateTime.now().add(_relinkInterval);
      }

      setState(() {
        _thread = page.thread;
        _quick = page.quick;
        _items = nextItems;
        _error = null;
      });
      if (shouldStick) _scrollToBottom();

      final hasFreshStaff = page.items.any(
        (m) => m.side == 'staff' && !knownIds.contains(m.id),
      );
      if ((firstLoad || hasFreshStaff || page.thread.memberUnread > 0) &&
          _foreground) {
        ref.read(jobsApiProvider).readChat(widget.threadId).catchError((_) {});
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      if ((_items == null || _items!.isEmpty) || err.status == 404) {
        setState(() => _error = errorText(err));
      }
    } catch (err) {
      if (!mounted) return;
      if (_items == null || _items!.isEmpty) {
        setState(() => _error = errorText(err));
      }
    } finally {
      _inFlight = false;
    }
  }

  void _appendSent(JobChatMessage msg) {
    setState(() {
      _items = _merge(_items ?? const [], [msg]);
    });
    _scrollToBottom();
  }

  Future<bool> _sendText(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _sending != null) return false;
    final clipped = text.length > _textMax ? text.substring(0, _textMax) : text;
    setState(() => _sending = 'text');
    try {
      final msg = await ref
          .read(jobsApiProvider)
          .sendMessage(widget.threadId, clipped);
      if (!mounted) return false;
      _appendSent(msg);
      return true;
    } on ApiException catch (err) {
      if (!mounted) return false;
      showPaykMessage(context, errorText(err));
      if (err.status == 403 || err.code == 'blocked') {
        _load(full: true);
      }
      return false;
    } catch (err) {
      if (!mounted) return false;
      showPaykMessage(context, errorText(err));
      return false;
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  Future<void> _submitInput() async {
    final ok = await _sendText(_inputCtrl.text);
    if (ok && mounted) {
      _inputCtrl.clear();
      setState(() {});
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
    setState(() => _sending = kind == 'voice' ? 'voice' : 'file');
    try {
      final msg = await ref.read(jobsApiProvider).sendChatFile(
        widget.threadId,
        path,
        kind: kind,
        filename: name,
      );
      if (!mounted) return;
      _appendSent(msg);
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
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
              leading: const Icon(Icons.photo_outlined, color: PaykColors.primary),
              title: Text(tr(locale, 'jobs.chat.attachPhoto')),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: PaykColors.primary),
              title: Text(tr(locale, 'jobs.chat.attachCamera')),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded, color: PaykColors.primary),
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

  Future<void> _openThreadMenu(String locale) async {
    final thread = _thread;
    if (thread == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: PaykColors.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!thread.blocked)
                ListTile(
                  leading: const Icon(
                    Icons.phone_outlined,
                    color: PaykColors.primary,
                  ),
                  title: Text(
                    tr(
                      locale,
                      thread.phoneShared
                          ? 'jobs.chat.phoneAgain'
                          : 'jobs.chat.phone',
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, 'phone'),
                ),
              ListTile(
                leading: const Icon(
                  Icons.flag_outlined,
                  color: PaykColors.textSecondary,
                ),
                title: Text(tr(locale, 'jobs.chat.complain')),
                onTap: () => Navigator.pop(ctx, 'complain'),
              ),
              if (thread.blockedByMe)
                ListTile(
                  leading: const Icon(
                    Icons.lock_open_rounded,
                    color: PaykColors.textSecondary,
                  ),
                  title: Text(tr(locale, 'jobs.chat.unblock')),
                  onTap: () => Navigator.pop(ctx, 'unblock'),
                )
              else if (!thread.blocked)
                ListTile(
                  leading: const Icon(
                    Icons.block_rounded,
                    color: PaykColors.danger,
                  ),
                  title: Text(
                    tr(locale, 'jobs.chat.block'),
                    style: const TextStyle(color: PaykColors.danger),
                  ),
                  onTap: () => Navigator.pop(ctx, 'block'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;

    switch (choice) {
      case 'phone':
        final phone = formatJobPhone(
          ref.read(meProvider).asData?.value.member.phone,
        );
        final ok = await showJobsConfirmSheet(
          context,
          locale: locale,
          title: tr(locale, 'jobs.chat.phoneTitle'),
          text: tr(locale, 'jobs.chat.phoneText', {'phone': phone}),
          confirmLabel: tr(locale, 'jobs.chat.phoneSend'),
        );
        if (!ok || !mounted) return;
        try {
          final msg = await ref.read(jobsApiProvider).sharePhone(widget.threadId);
          if (!mounted) return;
          _appendSent(msg);
          setState(() => _thread = _thread?.copyWith(phoneShared: true));
          showPaykMessage(context, tr(locale, 'jobs.chat.phoneSent'));
        } catch (err) {
          if (mounted) showPaykMessage(context, errorText(err));
        }
      case 'complain':
        await showJobsComplaintSheet(
          context,
          locale: locale,
          title: tr(locale, 'jobs.chat.complainTitle'),
          onSubmit: (reason) =>
              ref.read(jobsApiProvider).complainChat(widget.threadId, reason),
        );
      case 'block':
        final ok = await showJobsConfirmSheet(
          context,
          locale: locale,
          title: tr(locale, 'jobs.chat.blockTitle'),
          text: tr(locale, 'jobs.chat.blockText'),
          confirmLabel: tr(locale, 'jobs.chat.block'),
          danger: true,
        );
        if (ok && mounted) await _setBlocked(true, locale);
      case 'unblock':
        await _setBlocked(false, locale);
    }
  }

  Future<void> _setBlocked(bool on, String locale) async {
    final thread = _thread;
    if (thread == null) return;
    try {
      await ref
          .read(jobsApiProvider)
          .blockCompany(thread.company.storeId, on: on);
      if (!mounted) return;
      showPaykMessage(
        context,
        tr(locale, on ? 'jobs.chat.blockedToast' : 'jobs.chat.unblockedToast'),
      );
      await _load(full: true);
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(jobChatRefreshTickProvider, (_, _) {
      if (mounted) _load(full: false);
    });

    final locale = ref.watch(localeProvider);
    final thread = _thread;
    final items = _items;
    final blocked = thread?.blocked ?? false;

    final sentTexts = {
      for (final m in items ?? const <JobChatMessage>[])
        if (m.side == 'member' && m.kind == 'text' && m.text != null) m.text!,
    };
    final quickLeft = [
      for (final key in _quick)
        if (!sentTexts.contains(tr(locale, 'jobs.chat.quick.$key'))) key,
    ];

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
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/jobs/chats');
            }
          },
        ),
        titleSpacing: 0,
        title: thread == null
            ? const SkeletonBox(height: 36, width: 180, radius: 10)
            : Row(
                children: [
                  CompanyLogo(logo: thread.company.logo, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          thread.company.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                        GestureDetector(
                          onTap: () =>
                              context.push('/jobs/${thread.vacancyId}'),
                          child: Text(
                            thread.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PaykColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        actions: [
          if (thread != null)
            IconButton(
              tooltip: tr(locale, 'jobs.chat.menu'),
              onPressed: () => _openThreadMenu(locale),
              icon: const Icon(
                Icons.more_vert_rounded,
                color: PaykColors.textPrimary,
              ),
            ),
        ],
      ),
      body: _error != null && items == null
          ? ErrorState(message: _error!, onRetry: () => _load(full: true))
          : Column(
              children: [
                if (thread != null && thread.closed && !blocked)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: PaykColors.tile,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      tr(locale, 'jobs.chat.closed'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        color: PaykColors.textSecondary,
                      ),
                    ),
                  ),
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
                            icon: Icons.chat_bubble_outline_rounded,
                            title: tr(locale, 'jobs.chat.emptyTitle'),
                            body: tr(locale, 'jobs.chat.emptyText'),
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
                            final showDay = dt != null &&
                                (prevDt == null ||
                                    !isSameCalendarDay(
                                      dayKeyOf(dt),
                                      dayKeyOf(prevDt),
                                    ));
                            return Column(
                              children: [
                                if (showDay)
                                  Padding(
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
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _ChatBubble(
                                    message: msg,
                                    locale: locale,
                                    onVoicePlayingChanged: (playing) {
                                      _playingVoiceCount =
                                          (_playingVoiceCount +
                                                  (playing ? 1 : -1))
                                              .clamp(0, 99);
                                    },
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),

                if (blocked && thread != null)
                  SafeArea(
                    top: false,
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: PaykColors.expenseSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(
                              locale,
                              thread.blockedByMe
                                  ? 'jobs.chat.blockedByMe'
                                  : 'jobs.chat.unavailable',
                            ),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: PaykColors.danger,
                            ),
                          ),
                          if (thread.blockedByMe) ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () => _setBlocked(false, locale),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.lock_open_rounded,
                                size: 16,
                              ),
                              label: Text(tr(locale, 'jobs.chat.unblock')),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else if (thread != null)
                  Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: PaykColors.border)),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (quickLeft.isNotEmpty && !_recording) ...[
                              SizedBox(
                                height: 36,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: quickLeft.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (context, idx) {
                                    final key = quickLeft[idx];
                                    final label = tr(
                                      locale,
                                      'jobs.chat.quick.$key',
                                    );
                                    return ActionChip(
                                      label: Text(label),
                                      backgroundColor: PaykColors.brandSoft,
                                      side: BorderSide(
                                        color: PaykColors.primary.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                      labelStyle: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: PaykColors.primary,
                                      ),
                                      onPressed: _sending != null
                                          ? null
                                          : () => _sendText(label),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (!_recording) ...[
                                  IconButton(
                                    tooltip: tr(locale, 'jobs.chat.attach'),
                                    onPressed: _sending != null
                                        ? null
                                        : () => _openAttachMenu(locale),
                                    icon: const Icon(
                                      Icons.attach_file_rounded,
                                      color: PaykColors.textSecondary,
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _inputCtrl,
                                      minLines: 1,
                                      maxLines: 4,
                                      maxLength: _textMax,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        counterText: '',
                                        hintText: _sending == 'voice'
                                            ? tr(
                                                locale,
                                                'jobs.chat.sendingVoice',
                                              )
                                            : tr(
                                                locale,
                                                'jobs.chat.placeholder',
                                              ),
                                        filled: true,
                                        fillColor: PaykColors.tile,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          borderSide: const BorderSide(
                                            color: PaykColors.border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          borderSide: const BorderSide(
                                            color: PaykColors.border,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (_inputCtrl.text.trim().isNotEmpty &&
                                    !_recording)
                                  IconButton.filled(
                                    tooltip: tr(locale, 'jobs.chat.send'),
                                    onPressed:
                                        _sending != null ? null : _submitInput,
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
                                        : const Icon(
                                            Icons.send_rounded,
                                            size: 20,
                                          ),
                                  )
                                else
                                  JobsVoiceRecorder(
                                    locale: locale,
                                    disabled: _sending != null,
                                    onRecorded: (path, name) => _sendFile(
                                      path,
                                      name,
                                      kind: 'voice',
                                      locale: locale,
                                    ),
                                    onError: (msg) =>
                                        showPaykMessage(context, msg),
                                    onRecordingChanged: (rec) =>
                                        setState(() => _recording = rec),
                                  ),
                              ],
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

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    required this.locale,
    required this.onVoicePlayingChanged,
  });

  final JobChatMessage message;
  final String locale;
  final ValueChanged<bool> onVoicePlayingChanged;

  @override
  Widget build(BuildContext context) {
    final mine = message.side == 'member';
    final file = message.file;
    final created = DateTime.tryParse(message.createdAt);
    final timeStr = created != null ? formatTimeOfDay(created) : '';
    final fg = mine ? Colors.white : PaykColors.textPrimary;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.80,
        ),
        child: Container(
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
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.kind == 'text')
                Text(
                  message.text ?? '',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    height: 1.35,
                    color: fg,
                  ),
                )
              else if (message.kind == 'phone')
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.phone_outlined, size: 17, color: fg),
                    const SizedBox(width: 6),
                    Text(
                      formatJobPhone(message.text),
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: fg,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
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
              else if (message.kind == 'voice' && file != null)
                JobsVoicePlayerBubble(
                  file: file,
                  mine: mine,
                  onPlayingChanged: onVoicePlayingChanged,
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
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
                    _MessageTick(tick: message.tickStatus),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageTick extends StatelessWidget {
  const _MessageTick({required this.tick});

  final String tick;

  @override
  Widget build(BuildContext context) {
    final isRead = tick == 'read';
    final icon = tick == 'sent' ? Icons.check_rounded : Icons.done_all_rounded;
    return Icon(
      icon,
      size: 15,
      color: isRead ? const Color(0xFF9FE5FF) : Colors.white.withValues(alpha: 0.72),
    );
  }
}

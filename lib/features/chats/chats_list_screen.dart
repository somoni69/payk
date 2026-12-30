import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_api.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/providers.dart';
import '../jobs/widgets/jobs_widgets.dart';

/// Экран «Чаты»: первым всегда идёт свой магазин, ниже — чаты вакансий (если раздел включён).
class ChatsListScreen extends ConsumerStatefulWidget {
  const ChatsListScreen({super.key});

  @override
  ConsumerState<ChatsListScreen> createState() => _ChatsListScreenState();
}

class _ChatsListScreenState extends ConsumerState<ChatsListScreen>
    with WidgetsBindingObserver {
  ChatsList? _data;
  String? _error;
  var _off = false;
  var _opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(chatsApiProvider).list();
      if (!mounted) return;
      setState(() {
        _data = list;
        _off = false;
        _error = null;
      });
    } catch (err) {
      if (!mounted) return;
      if (isChatDisabledError(err)) {
        setState(() {
          _off = true;
          _error = null;
        });
      } else {
        setState(() => _error = errorText(err));
      }
    }
  }

  Future<void> _openThread(String route) async {
    await context.push(route);
    if (!mounted) return;
    ref.invalidate(meProvider);
    _load();
  }

  Future<void> _openStoreChat() async {
    if (_opening) return;
    HapticFeedback.lightImpact();
    final existing = _data?.store.thread;
    if (existing != null) {
      await _openThread('/chats/${existing.id}');
      return;
    }
    setState(() => _opening = true);
    try {
      final created = await ref.read(chatsApiProvider).openStore();
      if (!mounted) return;
      setState(() => _opening = false);
      await context.push('/chats/${created.id}');
      if (mounted) {
        ref.invalidate(meProvider);
        _load();
      }
    } catch (err) {
      if (!mounted) return;
      setState(() => _opening = false);
      if (isChatDisabledError(err)) {
        setState(() => _off = true);
      } else {
        showPaykMessage(context, errorText(err));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final data = _data;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildPaykAppBar(
        context,
        title: tr(locale, 'chats.title'),
        backTooltip: tr(locale, 'common.back'),
      ),
      body: RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            if (_off)
              EmptyState(
                key: const ValueKey('chats-off'),
                iconWidget: const Speech3dIcon(size: 46),
                title: tr(locale, 'chats.offTitle'),
                body: tr(locale, 'chats.offText'),
              )
            else if (_error != null && data == null)
              ErrorState(message: _error!, onRetry: _load)
            else if (data == null)
              const Column(
                children: [
                  SkeletonBox(height: 78, radius: 18),
                  SizedBox(height: 10),
                  SkeletonBox(height: 78, radius: 18),
                ],
              )
            else ...[
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: PaykColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _StoreChatRow(
                      key: const ValueKey('chats-store-row'),
                      entry: data.store,
                      locale: locale,
                      opening: _opening,
                      onTap: _openStoreChat,
                    ),
                    // Другие компании ПАЙК, которые писали на этот номер.
                    for (final thread in data.stores) ...[
                      const Divider(height: 1, color: PaykColors.border),
                      _StoreChatRow(
                        key: ValueKey('chats-other-store-${thread.id}'),
                        entry: StoreChatEntry(
                          company: thread.company,
                          thread: thread,
                        ),
                        locale: locale,
                        opening: false,
                        onTap: () => _openThread('/chats/${thread.id}'),
                      ),
                    ],
                  ],
                ),
              ),
              if (data.jobs.isNotEmpty) ...[
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    tr(locale, 'chats.jobs'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: PaykColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < data.jobs.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, color: PaykColors.border),
                        _JobChatListRow(
                          thread: data.jobs[i],
                          locale: locale,
                          onTap: () =>
                              _openThread('/jobs/chat/${data.jobs[i].id}'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _StoreChatRow extends StatelessWidget {
  const _StoreChatRow({
    super.key,
    required this.entry,
    required this.locale,
    required this.opening,
    required this.onTap,
  });

  final StoreChatEntry entry;
  final String locale;
  final bool opening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final thread = entry.thread;
    final unread = thread?.memberUnread ?? 0;
    final preview =
        (thread?.lastText != null && thread!.lastText!.trim().isNotEmpty)
        ? thread.lastText!.trim()
        : tr(locale, 'chats.writeUs');

    return InkWell(
      onTap: opening ? null : onTap,
      child: Opacity(
        opacity: opening ? 0.6 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              CompanyLogo(
                logo: entry.company.logo,
                size: 48,
                fallback: const Gem3dIcon(size: 32),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.company.name,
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
                        if (thread?.lastAt != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            jobChatWhen(thread!.lastAt, locale: locale),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: PaykColors.textMuted,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: unread > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: unread > 0
                                  ? PaykColors.textPrimary
                                  : PaykColors.textSecondary,
                            ),
                          ),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 8),
                          _UnreadBadge(count: unread),
                        ],
                      ],
                    ),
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

class _JobChatListRow extends StatelessWidget {
  const _JobChatListRow({
    required this.thread,
    required this.locale,
    required this.onTap,
  });

  final JobThread thread;
  final String locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = thread.memberUnread;
    final preview = thread.blocked
        ? tr(locale, 'jobs.chat.unavailable')
        : (thread.lastText != null && thread.lastText!.isNotEmpty
              ? thread.lastText!
              : tr(locale, 'jobs.chat.noMessages'));

    return InkWell(
      key: ValueKey('chats-job-row-${thread.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CompanyLogo(logo: thread.company.logo, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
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
                      ),
                      const SizedBox(width: 8),
                      Text(
                        jobChatWhen(thread.lastAt, locale: locale),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: PaykColors.textMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    thread.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: PaykColors.primary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13.5,
                            fontWeight: unread > 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: unread > 0
                                ? PaykColors.textPrimary
                                : PaykColors.textSecondary,
                          ),
                        ),
                      ),
                      if (unread > 0) ...[
                        const SizedBox(width: 8),
                        _UnreadBadge(count: unread),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final text = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: PaykColors.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

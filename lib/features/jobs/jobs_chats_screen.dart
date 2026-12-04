import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// Список чатов с компаниями по вакансиям.
class JobsChatsScreen extends ConsumerStatefulWidget {
  const JobsChatsScreen({super.key});

  @override
  ConsumerState<JobsChatsScreen> createState() => _JobsChatsScreenState();
}

class _JobsChatsScreenState extends ConsumerState<JobsChatsScreen>
    with WidgetsBindingObserver {
  List<JobThread>? _items;
  String? _error;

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
    setState(() => _error = null);
    try {
      final items = await ref.read(jobsApiProvider).chats();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.chats')),
      body: RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            if (_error != null && _items == null)
              ErrorState(message: _error!, onRetry: _load)
            else if (_items == null)
              const Column(
                children: [
                  SkeletonBox(height: 78, radius: 18),
                  SizedBox(height: 10),
                  SkeletonBox(height: 78, radius: 18),
                ],
              )
            else if (_items!.isEmpty)
              EmptyState(
                icon: Icons.forum_outlined,
                title: tr(locale, 'jobs.chat.listEmpty'),
                body: tr(locale, 'jobs.chat.listEmptyText'),
                actionLabel: tr(locale, 'jobs.all'),
                onAction: () => context.push('/jobs/list'),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: PaykColors.border),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _items!.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: PaykColors.border),
                      _ThreadRow(
                        thread: _items![i],
                        locale: locale,
                        onTap: () async {
                          await context.push('/jobs/chat/${_items![i].id}');
                          if (mounted) _load();
                        },
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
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
                        Container(
                          constraints: const BoxConstraints(minWidth: 22),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: PaykColors.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$unread',
                            textAlign: TextAlign.center,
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

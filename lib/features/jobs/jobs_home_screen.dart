import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// Главный экран раздела «Вакансии»: поиск, быстрые кнопки со счётчиками,
/// 11 категорий, «Рекомендуем вам» и «Свежие». При открытии шлёт `POST /open`.
class JobsHomeScreen extends ConsumerStatefulWidget {
  const JobsHomeScreen({super.key});

  @override
  ConsumerState<JobsHomeScreen> createState() => _JobsHomeScreenState();
}

class _JobsHomeScreenState extends ConsumerState<JobsHomeScreen>
    with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();
  JobsHome? _data;
  String? _error;
  var _loading = true;
  var _disabled = false;
  var _openedSent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load(silent: _data != null);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = ref.read(jobsApiProvider);
      final home = await api.home();
      if (!mounted) return;
      setState(() {
        _data = home;
        _error = null;
        _disabled = false;
        _loading = false;
      });
      if (!_openedSent) {
        _openedSent = true;
        api.open().catchError((_) {});
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (err.status == 403) {
          _disabled = true;
          _error = null;
        } else {
          _error = errorText(err);
        }
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(err);
      });
    }
  }

  void _submitSearch() {
    final q = _searchCtrl.text.trim();
    final path = q.isEmpty
        ? '/jobs/list'
        : '/jobs/list?q=${Uri.encodeQueryComponent(q)}';
    context.push(path);
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.title')),
      body: RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: () => _load(silent: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            // Поисковая строка
            TextField(
              controller: _searchCtrl,
              maxLength: 80,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submitSearch(),
              decoration: InputDecoration(
                counterText: '',
                hintText: tr(locale, 'jobs.searchPh'),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: PaykColors.textMuted,
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: PaykColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: PaykColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: PaykColors.primary,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            if (_disabled)
              EmptyState(
                icon: Icons.work_off_outlined,
                title: tr(locale, 'jobs.disabled'),
                body: '',
              )
            else if (_loading && _data == null)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Column(
                  children: [
                    SkeletonBox(height: 78, radius: 16),
                    SizedBox(height: 16),
                    SkeletonBox(height: 240, radius: 18),
                    SizedBox(height: 16),
                    SkeletonBox(height: 140, radius: 18),
                  ],
                ),
              )
            else if (_error != null && _data == null)
              ErrorState(message: _error!, onRetry: _load)
            else if (_data != null) ...[
              _QuickLinksRow(counts: _data!.counts, locale: locale),
              const SizedBox(height: 22),

              // Категории
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr(locale, 'jobs.categories'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context.push('/jobs/list'),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    label: Text(
                      tr(locale, 'jobs.all'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _data!.categories.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.96,
                ),
                itemBuilder: (context, index) {
                  final cat = _data!.categories[index];
                  return PaykPressable(
                    scaleDown: PaykMotion.scaleSubtle,
                    onTap: () =>
                        context.push('/jobs/list?category=${cat.code}'),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PaykColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: PaykColors.brandSoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  jobCategoryIcon(cat.code),
                                  size: 19,
                                  color: PaykColors.primary,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: cat.count > 0
                                      ? PaykColors.primary
                                      : PaykColors.tile,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${cat.count}',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: cat.count > 0
                                        ? Colors.white
                                        : PaykColors.textMuted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            tr(locale, 'jobs.cat.${cat.code}'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: PaykColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              if (_data!.recommended.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(
                  tr(locale, 'jobs.recommended'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: PaykColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 184,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _data!.recommended.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final item = _data!.recommended[index];
                      return JobCard(
                        item: item,
                        locale: locale,
                        compact: true,
                        onTap: () => context.push('/jobs/${item.id}'),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 24),
              Text(
                tr(locale, 'jobs.fresh'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: PaykColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (_data!.fresh.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: PaykColors.tile,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    tr(locale, 'jobs.freshEmpty'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaykColors.textSecondary,
                    ),
                  ),
                )
              else
                for (var i = 0; i < _data!.fresh.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  JobCard(
                    item: _data!.fresh[i],
                    locale: locale,
                    onTap: () => context.push('/jobs/${_data!.fresh[i].id}'),
                  ),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickLinksRow extends StatelessWidget {
  const _QuickLinksRow({required this.counts, required this.locale});

  final JobsCounts counts;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        route: '/jobs/applications',
        label: tr(locale, 'jobs.myApplications'),
        icon: Icons.send_rounded,
        badge: counts.applications,
        alert: false,
      ),
      (
        route: '/jobs/resume',
        label: tr(locale, 'jobs.myResume'),
        icon: Icons.description_outlined,
        badge: 0,
        alert: false,
      ),
      (
        route: '/jobs/favorites',
        label: tr(locale, 'jobs.favorites'),
        icon: Icons.favorite_border_rounded,
        badge: counts.favorites,
        alert: false,
      ),
      (
        route: '/jobs/chats',
        label: tr(locale, 'jobs.chats'),
        icon: Icons.forum_outlined,
        badge: counts.unreadChats,
        alert: counts.unreadChats > 0,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: PaykPressable(
              scaleDown: PaykMotion.scaleSubtle,
              onTap: () => context.push(items[i].route),
              child: Container(
                height: 80,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                decoration: BoxDecoration(
                  color: PaykColors.tile,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Stack(
                  children: [
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            items[i].icon,
                            size: 22,
                            color: PaykColors.primary,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            items[i].label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                              color: PaykColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (items[i].badge > 0)
                      Positioned(
                        top: 0,
                        right: 2,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: items[i].alert
                                ? PaykColors.danger
                                : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${items[i].badge}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: items[i].alert
                                  ? Colors.white
                                  : PaykColors.textSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

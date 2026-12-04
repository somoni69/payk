import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// «Избранное» и подписки «Сообщать о новых вакансиях» (до 20 подписок).
class JobsFavoritesScreen extends ConsumerStatefulWidget {
  const JobsFavoritesScreen({super.key});

  @override
  ConsumerState<JobsFavoritesScreen> createState() =>
      _JobsFavoritesScreenState();
}

class _JobsFavoritesScreenState extends ConsumerState<JobsFavoritesScreen> {
  static const _maxSubs = 20;

  List<JobItem>? _items;
  List<JobSubscription> _subs = const [];
  String? _error;
  String _category = 'seller';
  final _cityCtrl = TextEditingController();
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final api = ref.read(jobsApiProvider);
      final results = await Future.wait([api.favorites(), api.subscriptions()]);
      if (!mounted) return;
      setState(() {
        _items = results[0] as List<JobItem>;
        _subs = results[1] as List<JobSubscription>;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  Future<bool> _saveSubs(List<JobSubscription> next, String locale) async {
    setState(() => _saving = true);
    try {
      final saved = await ref.read(jobsApiProvider).saveSubscriptions(next);
      if (!mounted) return false;
      setState(() => _subs = saved);
      showPaykMessage(context, tr(locale, 'jobs.subsSaved'));
      return true;
    } catch (err) {
      if (!mounted) return false;
      showPaykMessage(context, errorText(err));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addSub(String locale) async {
    final city = _cityCtrl.text.trim();
    final c = city.isEmpty ? null : city;
    final duplicate = _subs.any(
      (s) => s.category == _category && (s.city ?? '') == (c ?? ''),
    );
    if (duplicate) return;
    final ok = await _saveSubs(
      [..._subs, JobSubscription(category: _category, city: c)],
      locale,
    );
    if (ok && mounted) _cityCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.favorites')),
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
              const SkeletonBox(height: 150, radius: 18)
            else if (_items!.isEmpty)
              EmptyState(
                icon: Icons.favorite_border_rounded,
                title: tr(locale, 'jobs.favEmpty'),
                body: tr(locale, 'jobs.favEmptyText'),
              )
            else
              for (var i = 0; i < _items!.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                JobCard(
                  item: _items![i],
                  locale: locale,
                  onTap: () async {
                    await context.push('/jobs/${_items![i].id}');
                    if (mounted) _load();
                  },
                ),
              ],
            const SizedBox(height: 24),
            Text(
              tr(locale, 'jobs.subs'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(locale, 'jobs.subsHint'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: PaykColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: PaykColors.border),
              ),
              child: _subs.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        tr(locale, 'jobs.subsEmpty'),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: PaykColors.textMuted,
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < _subs.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, color: PaykColors.border),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.notifications_active_outlined,
                                  size: 20,
                                  color: PaykColors.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${tr(locale, 'jobs.cat.${_subs[i].category}')}, '
                                    '${(_subs[i].city != null && _subs[i].city!.isNotEmpty) ? _subs[i].city! : tr(locale, 'jobs.subsAnyCity')}',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 14.5,
                                      color: PaykColors.textPrimary,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr(locale, 'jobs.subsRemove'),
                                  onPressed: _saving
                                      ? null
                                      : () => _saveSubs(
                                          [
                                            for (var j = 0;
                                                j < _subs.length;
                                                j++)
                                              if (j != i) _subs[j],
                                          ],
                                          locale,
                                        ),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: PaykColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
            if (_subs.length < _maxSubs) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: tr(locale, 'jobs.f.category'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  for (final c in jobCategories)
                    DropdownMenuItem(
                      value: c,
                      child: Text(tr(locale, 'jobs.cat.$c')),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _cityCtrl,
                maxLength: 64,
                decoration: InputDecoration(
                  counterText: '',
                  labelText: tr(locale, 'jobs.subsCity'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: _saving ? null : () => _addSub(locale),
                  style: FilledButton.styleFrom(
                    backgroundColor: PaykColors.brandSoft,
                    foregroundColor: PaykColors.primary,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          tr(locale, 'jobs.subsAdd'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

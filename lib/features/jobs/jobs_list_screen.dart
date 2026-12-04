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

/// Список и поиск вакансий с фильтрами, геолокацией «Рядом со мной»,
/// сортировкой, пагинацией по курсору и переходом на карту.
class JobsListScreen extends ConsumerStatefulWidget {
  const JobsListScreen({super.key, this.initialSearch = const JobsSearch()});

  final JobsSearch initialSearch;

  @override
  ConsumerState<JobsListScreen> createState() => _JobsListScreenState();
}

class _JobsListScreenState extends ConsumerState<JobsListScreen> {
  late JobsSearch _filters;
  late final TextEditingController _searchCtrl;
  ({double lat, double lng})? _origin;
  var _geoDenied = false;
  var _loading = true;
  var _loadingMore = false;
  var _disabled = false;
  String? _error;
  List<JobItem> _items = const [];
  int _total = 0;
  String? _nextCursor;
  var _seq = 0;

  @override
  void initState() {
    super.initState();
    _filters = widget.initialSearch;
    _searchCtrl = TextEditingController(text: _filters.q ?? '');
    _initAndLoad();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initAndLoad() async {
    if (_filters.near) {
      final loc = await requestUserLocation();
      if (!mounted) return;
      if (loc != null) {
        _origin = loc;
      } else {
        _geoDenied = true;
        _filters = _filters.copyWith(
          near: false,
          sort: _filters.sort == 'distance' ? null : _filters.sort,
        );
      }
    }
    await _fetchPage();
  }

  Future<void> _fetchPage({String? cursor}) async {
    final mine = ++_seq;
    final isMore = cursor != null && cursor.isNotEmpty;
    setState(() {
      if (isMore) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    final params = _filters.copyWith(
      lat: _origin?.lat,
      lng: _origin?.lng,
      cursor: cursor,
    );
    try {
      final page = await ref.read(jobsApiProvider).search(params);
      if (!mounted || mine != _seq) return;
      setState(() {
        _items = isMore ? [..._items, ...page.items] : page.items;
        _total = page.total;
        _nextCursor = page.nextCursor;
        _error = null;
        _disabled = false;
        _loading = false;
        _loadingMore = false;
      });
    } on ApiException catch (err) {
      if (!mounted || mine != _seq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (err.status == 403) {
          _disabled = true;
        } else {
          _error = errorText(err);
        }
      });
    } catch (err) {
      if (!mounted || mine != _seq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = errorText(err);
      });
    }
  }

  void _applyFilters(JobsSearch next) {
    setState(() => _filters = next);
    _fetchPage();
  }

  Future<void> _toggleNear() async {
    if (_filters.near) {
      setState(() => _origin = null);
      _applyFilters(
        _filters.copyWith(
          near: false,
          sort: _filters.sort == 'distance' ? null : _filters.sort,
        ),
      );
      return;
    }
    final loc = await requestUserLocation();
    if (!mounted) return;
    if (loc == null) {
      setState(() => _geoDenied = true);
      return;
    }
    setState(() {
      _geoDenied = false;
      _origin = loc;
    });
    _applyFilters(_filters.copyWith(near: true, sort: 'distance'));
  }

  Future<void> _openFiltersSheet(String locale) async {
    final result = await showModalBottomSheet<JobsSearch>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: PaykColors.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _JobsFiltersSheet(initial: _filters, locale: locale),
    );
    if (result != null && mounted) {
      _applyFilters(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final title = _filters.category != null
        ? tr(locale, 'jobs.cat.${_filters.category}')
        : tr(locale, 'jobs.title');
    final sortOptions =
        _origin != null ? const ['new', 'salary', 'distance'] : const ['new', 'salary'];
    final currentSort = sortOptions.contains(_filters.sort) ? _filters.sort! : 'new';

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: title),
      body: RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: () => _fetchPage(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            TextField(
              controller: _searchCtrl,
              maxLength: 80,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => _applyFilters(
                _filters.copyWith(q: v.trim().isEmpty ? null : v.trim()),
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: tr(locale, 'jobs.searchPh'),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: PaykColors.textMuted,
                ),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _applyFilters(_filters.copyWith(q: null));
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: PaykColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: PaykColors.border),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Быстрые фильтры
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _QuickChip(
                    label: tr(locale, 'jobs.f.filters'),
                    icon: Icons.tune_rounded,
                    active: false,
                    onTap: () => _openFiltersSheet(locale),
                  ),
                  const SizedBox(width: 8),
                  _QuickChip(
                    label: tr(locale, 'jobs.f.onlySalary'),
                    active: _filters.onlySalary,
                    onTap: () => _applyFilters(
                      _filters.copyWith(
                        onlySalary: !_filters.onlySalary,
                        negotiable: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _QuickChip(
                    label: tr(locale, 'jobs.f.negotiable'),
                    active: _filters.negotiable,
                    onTap: () => _applyFilters(
                      _filters.copyWith(
                        negotiable: !_filters.negotiable,
                        onlySalary: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _QuickChip(
                    label: tr(locale, 'jobs.f.near'),
                    icon: Icons.my_location_rounded,
                    active: _filters.near,
                    onTap: _toggleNear,
                  ),
                ],
              ),
            ),

            if (_geoDenied) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: PaykColors.amberSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  tr(locale, 'jobs.f.nearDenied'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: Color(0xFF7A4F12),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  _loading
                      ? ''
                      : tr(locale, 'jobs.list.found', {'n': '$_total'}),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    color: PaykColors.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PaykColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: currentSort,
                      isDense: true,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PaykColors.textPrimary,
                      ),
                      items: [
                        for (final s in sortOptions)
                          DropdownMenuItem(
                            value: s,
                            child: Text(tr(locale, 'jobs.sort.$s')),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          _applyFilters(_filters.copyWith(sort: value));
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () =>
                      context.push('/jobs/map${_filters.toRouteQuery()}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: PaykColors.brandSoft,
                    foregroundColor: PaykColors.primary,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: Text(
                    tr(locale, 'jobs.map'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_disabled)
              EmptyState(
                icon: Icons.work_off_outlined,
                title: tr(locale, 'jobs.disabled'),
                body: '',
              )
            else if (_loading)
              const Column(
                children: [
                  SkeletonBox(height: 140, radius: 18),
                  SizedBox(height: 12),
                  SkeletonBox(height: 140, radius: 18),
                  SizedBox(height: 12),
                  SkeletonBox(height: 140, radius: 18),
                ],
              )
            else if (_error != null)
              ErrorState(message: _error!, onRetry: _fetchPage)
            else if (_items.isEmpty)
              EmptyState(
                icon: Icons.search_off_rounded,
                title: tr(locale, 'jobs.list.empty'),
                body: tr(locale, 'jobs.list.emptyText'),
              )
            else ...[
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                JobCard(
                  item: _items[i],
                  locale: locale,
                  onTap: () => context.push('/jobs/${_items[i].id}'),
                ),
              ],
              if (_nextCursor != null && _nextCursor!.isNotEmpty) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: _loadingMore
                      ? null
                      : () => _fetchPage(cursor: _nextCursor),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _loadingMore
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(tr(locale, 'jobs.list.more')),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? PaykColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? PaykColors.primary : PaykColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color: active ? Colors.white : PaykColors.textPrimary,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : PaykColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JobsFiltersSheet extends StatefulWidget {
  const _JobsFiltersSheet({required this.initial, required this.locale});

  final JobsSearch initial;
  final String locale;

  @override
  State<_JobsFiltersSheet> createState() => _JobsFiltersSheetState();
}

class _JobsFiltersSheetState extends State<_JobsFiltersSheet> {
  String? _category;
  String? _schedule;
  String? _experience;
  late final TextEditingController _city;
  late final TextEditingController _district;
  late final TextEditingController _salary;

  @override
  void initState() {
    super.initState();
    _category = widget.initial.category;
    _schedule = widget.initial.schedule;
    _experience = widget.initial.experience;
    _city = TextEditingController(text: widget.initial.city ?? '');
    _district = TextEditingController(text: widget.initial.district ?? '');
    _salary = TextEditingController(
      text: widget.initial.salaryFrom?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _city.dispose();
    _district.dispose();
    _salary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(locale, 'jobs.f.filters'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: _category,
              decoration: InputDecoration(
                labelText: tr(locale, 'jobs.f.category'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(tr(locale, 'jobs.f.any')),
                ),
                for (final c in jobCategories)
                  DropdownMenuItem(
                    value: c,
                    child: Text(tr(locale, 'jobs.cat.$c')),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _city,
                    maxLength: 64,
                    decoration: InputDecoration(
                      counterText: '',
                      labelText: tr(locale, 'jobs.f.city'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _district,
                    maxLength: 64,
                    decoration: InputDecoration(
                      counterText: '',
                      labelText: tr(locale, 'jobs.f.district'),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _salary,
              keyboardType: TextInputType.number,
              maxLength: 9,
              decoration: InputDecoration(
                counterText: '',
                labelText: tr(locale, 'jobs.f.salaryFrom'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _schedule,
              decoration: InputDecoration(
                labelText: tr(locale, 'jobs.f.schedule'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(tr(locale, 'jobs.f.any')),
                ),
                for (final s in jobSchedules)
                  DropdownMenuItem(
                    value: s,
                    child: Text(tr(locale, 'jobs.schedule.$s')),
                  ),
              ],
              onChanged: (v) => setState(() => _schedule = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _experience,
              decoration: InputDecoration(
                labelText: tr(locale, 'jobs.f.experience'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(tr(locale, 'jobs.f.any')),
                ),
                for (final e in jobExperiences)
                  DropdownMenuItem(
                    value: e,
                    child: Text(tr(locale, 'jobs.exp.$e')),
                  ),
              ],
              onChanged: (v) => setState(() => _experience = v),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(
                        context,
                        JobsSearch(
                          q: widget.initial.q,
                          near: widget.initial.near,
                          sort: widget.initial.sort,
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.f.reset')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final sal = int.tryParse(
                        _salary.text.replaceAll(RegExp(r'\D'), ''),
                      );
                      Navigator.pop(
                        context,
                        widget.initial.copyWith(
                          category: _category,
                          city: _city.text.trim().isEmpty
                              ? null
                              : _city.text.trim(),
                          district: _district.text.trim().isEmpty
                              ? null
                              : _district.text.trim(),
                          salaryFrom: (sal != null && sal > 0) ? sal : null,
                          schedule: _schedule,
                          experience: _experience,
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: PaykColors.primary,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.f.show')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/formats.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/screen_skeletons.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import 'receipt_detail_screen.dart';

/// Вкладка «Чеки» внутри экрана истории: шапка месяца, фильтры, группировка по месяцам.
class ReceiptsTab extends ConsumerStatefulWidget {
  const ReceiptsTab({super.key});

  @override
  ConsumerState<ReceiptsTab> createState() => _ReceiptsTabState();
}

class _ReceiptsTabState extends ConsumerState<ReceiptsTab>
    with WidgetsBindingObserver {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  Timer? _refreshTimer;
  ReceiptsQuery _query = const ReceiptsQuery();
  bool _filtersOpen = false;
  bool _initDone = false;
  bool _wentToBackground = false;

  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  ReceiptsPage? _page;
  final List<ReceiptRow> _items = <ReceiptRow>[];
  int? _nextBeforeId;
  int _reqSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchCtrl.addListener(_onSearchChanged);
    final memberId = ref.read(meProvider).asData?.value.member.id;
    final saved = ref.read(receiptsFilterProvider.notifier).readFor(memberId);
    final validFmt = parseFormat(saved.fmt) ?? '';
    _query = saved.fmt == validFmt ? saved : saved.copyWith(fmt: validFmt);
    if (_query.search.isNotEmpty) {
      _searchCtrl.text = _query.search;
    }
    _filtersOpen = _query.filterCount > 0;
    _initDone = true;
    // Как в Sabt: прошлые чеки показываем сразу, свежие запрашиваем тихо в фоне.
    final snapshot = ref.read(receiptsCacheProvider.notifier).readFor(memberId, _query);
    if (snapshot != null) {
      _page = snapshot.page;
      _items.addAll(snapshot.items);
      _nextBeforeId = snapshot.nextBeforeId;
      _loading = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (snapshot == null) {
        _fetch(reset: true);
        return;
      }
      // Данные уже на экране: обновление ждёт конца анимации смены вкладки.
      _refreshTimer = Timer(PaykMotion.normal, () {
        if (mounted) _fetch(reset: true);
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _refreshTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wentToBackground = true;
      return;
    }
    if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      if (mounted && _initDone) {
        _fetch(reset: true);
      }
    }
  }

  void _onSearchChanged() {
    if (!_initDone) return;
    final nextText = _searchCtrl.text;
    if (nextText == _query.search) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _applyQuery(_query.copyWith(search: nextText));
    });
  }

  void _applyQuery(ReceiptsQuery next) {
    final memberId = ref.read(meProvider).asData?.value.member.id;
    ref.read(receiptsFilterProvider.notifier).writeFor(memberId, next);
    setState(() => _query = next);
    _fetch(reset: true);
  }

  Future<void> _fetch({required bool reset}) async {
    final seq = ++_reqSeq;
    setState(() {
      if (reset) {
        // Тихое обновление: уже показанный ответ (даже пустой) не прячем за скелетоном.
        _loading = _items.isEmpty && _page == null;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final res = await ref.read(loyaltyApiProvider).receipts(
            beforeId: reset ? null : _nextBeforeId,
            dFrom: _query.dFrom.isEmpty ? null : _query.dFrom,
            dTo: _query.dTo.isEmpty ? null : _query.dTo,
            fmt: _query.fmt.isEmpty ? null : _query.fmt,
            q: _query.search.trim().isEmpty ? null : _query.search.trim(),
          );
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        if (reset) {
          _page = res;
          _items
            ..clear()
            ..addAll(res.items);
        } else {
          final seen = {for (final item in _items) item.id};
          for (final item in res.items) {
            if (seen.add(item.id)) _items.add(item);
          }
        }
        _nextBeforeId = res.nextBeforeId;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
      final page = _page;
      if (page != null) {
        ref.read(receiptsCacheProvider.notifier).store(
              ReceiptsSnapshot(
                memberId: ref.read(meProvider).asData?.value.member.id,
                query: _query,
                page: page,
                items: List.unmodifiable(_items),
                nextBeforeId: _nextBeforeId,
              ),
            );
      }
    } catch (error) {
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _error = error;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initialRaw = isFrom ? _query.dFrom : _query.dTo;
    final initial = DateTime.tryParse(initialRaw) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null || !mounted) return;
    final iso = formatIsoDate(picked);
    _applyQuery(
      isFrom ? _query.copyWith(dFrom: iso) : _query.copyWith(dTo: iso),
    );
  }

  void _openDetail(ReceiptRow row) {
    HapticFeedback.lightImpact();
    PaykMotion.push<void>(
      context,
      '/history/receipt/${row.id}',
      fallback: () => ReceiptDetailScreen(receiptId: row.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final storeFormats =
        ref.watch(meProvider).asData?.value.activeFormats ?? allStoreFormats;
    final header = _page?.header;
    final monthsByKey = {
      for (final m in _page?.months ?? const <ReceiptMonth>[]) m.month: m,
    };

    return RefreshIndicator(
      color: PaykColors.violet,
      backgroundColor: Colors.white,
      onRefresh: () => _fetch(reset: true),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          104 + MediaQuery.paddingOf(context).bottom,
        ),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        children: [
          if (header != null) ...[
            _ReceiptsHeaderCard(header: header, locale: locale),
            const SizedBox(height: 12),
          ],
          _FilterBar(
            controller: _searchCtrl,
            query: _query,
            formats: storeFormats,
            locale: locale,
            filtersOpen: _filtersOpen,
            onToggleFilters: () => setState(() => _filtersOpen = !_filtersOpen),
            onClearSearch: () {
              _searchCtrl.clear();
              _applyQuery(_query.copyWith(search: ''));
            },
            onPickFrom: () => _pickDate(isFrom: true),
            onPickTo: () => _pickDate(isFrom: false),
            onClearDates: () => _applyQuery(_query.copyWith(dFrom: '', dTo: '')),
            onSelectFmt: (fmt) => _applyQuery(_query.copyWith(fmt: fmt)),
            onReset: () {
              _searchCtrl.clear();
              _applyQuery(const ReceiptsQuery());
            },
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: PaykMotion.duration(context, PaykMotion.fast),
            switchInCurve: PaykMotion.easeOut,
            switchOutCurve: PaykMotion.easeOut,
            layoutBuilder: PaykMotion.topAlignedLayoutBuilder,
            child: _loading && _items.isEmpty
                ? const KeyedSubtree(
                    key: ValueKey('receipts-loading'),
                    child: _ReceiptsLoadingSkeleton(),
                  )
                : _error != null && _items.isEmpty
                    ? KeyedSubtree(
                        key: const ValueKey('receipts-error'),
                        child: ErrorState(
                          message: _error is ApiException
                              ? (_error as ApiException).message
                              : tr(locale, 'receipts.loadError'),
                          onRetry: () => _fetch(reset: true),
                        ),
                      )
                    : _items.isEmpty
                        ? KeyedSubtree(
                            key: ValueKey('receipts-empty-${_query.isFiltered}'),
                            child: _EmptyReceiptsCard(
                              filtered: _query.isFiltered,
                              locale: locale,
                              onReset: _query.isFiltered
                                  ? () {
                                      _searchCtrl.clear();
                                      _applyQuery(const ReceiptsQuery());
                                    }
                                  : null,
                            ),
                          )
                        : Column(
                            key: const ValueKey('receipts-list'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ..._buildGroupedRows(locale, monthsByKey),
                              if (_nextBeforeId != null) ...[
                                const SizedBox(height: 14),
                                Center(
                                  child: PaykPressable(
                                    enabled: !_loadingMore,
                                    scaleDown: PaykMotion.scaleButton,
                                    child: OutlinedButton(
                                      onPressed: _loadingMore
                                          ? null
                                          : () => _fetch(reset: false),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: PaykColors.primary,
                                        side: const BorderSide(
                                          color: PaykColors.border,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                      child: Text(
                                        _loadingMore
                                            ? tr(locale, 'history.loading')
                                            : tr(locale, 'history.more'),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildGroupedRows(
    String locale,
    Map<String, ReceiptMonth> monthsByKey,
  ) {
    final widgets = <Widget>[];
    String? currentMonth;
    for (final row in _items) {
      final mKey = monthKeyOf(row.ts);
      if (mKey != currentMonth) {
        currentMonth = mKey;
        if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 14));
        widgets.add(
          _MonthHeaderRow(
            monthKey: mKey,
            stats: monthsByKey[mKey],
            locale: locale,
          ),
        );
        widgets.add(const SizedBox(height: 8));
      } else {
        widgets.add(const SizedBox(height: 8));
      }
      widgets.add(
        _ReceiptRowCard(
          row: row,
          locale: locale,
          onTap: () => _openDetail(row),
        ),
      );
    }
    return widgets;
  }
}

class _ReceiptsHeaderCard extends StatelessWidget {
  const _ReceiptsHeaderCard({required this.header, required this.locale});

  final ReceiptsHeader header;
  final String locale;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PaykColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatMonthTitle(header.month, locale),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: PaykColors.textPrimary,
                  ),
                ),
              ),
              Text(
                receiptsCountLabel(locale, header.bills),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _HeaderStat(
                  label: tr(locale, 'receipts.head.spend'),
                  value: formatMoney(header.spendMonth),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HeaderStat(
                  label: tr(locale, 'receipts.head.earned'),
                  value: '+${formatMoney(header.earned)}',
                  color: PaykColors.success,
                ),
              ),
            ],
          ),
          if (header.spent > 0 || header.toNext != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (header.spent > 0)
                  Expanded(
                    child: _HeaderStat(
                      label: tr(locale, 'receipts.head.spent'),
                      value: '−${formatMoney(header.spent)}',
                      color: PaykColors.danger,
                    ),
                  ),
                if (header.spent > 0 && (header.toNext != null || header.spendMonth > 0))
                  const SizedBox(width: 10),
                Expanded(
                  child: header.toNext != null
                      ? _HeaderStat(
                          label: tr(locale, 'receipts.head.toNext'),
                          value: formatMoney(header.toNext!),
                          color: PaykColors.primary,
                        )
                      : _HeaderStat(
                          label: tr(locale, 'receipts.head.top'),
                          value: '✓',
                          color: PaykColors.primary,
                        ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({
    required this.label,
    required this.value,
    this.color = PaykColors.textPrimary,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PaykColors.tile,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: PaykColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.controller,
    required this.query,
    required this.formats,
    required this.locale,
    required this.filtersOpen,
    required this.onToggleFilters,
    required this.onClearSearch,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onClearDates,
    required this.onSelectFmt,
    required this.onReset,
  });

  final TextEditingController controller;
  final ReceiptsQuery query;
  final List<String> formats;
  final String locale;
  final bool filtersOpen;
  final VoidCallback onToggleFilters;
  final VoidCallback onClearSearch;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onClearDates;
  final ValueChanged<String> onSelectFmt;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final activeCount = query.filterCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 46,
                child: TextField(
                  controller: controller,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: PaykColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: PaykColors.textSecondary,
                      size: 20,
                    ),
                    suffixIcon: query.search.isNotEmpty
                        ? IconButton(
                            onPressed: onClearSearch,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: PaykColors.textMuted,
                            ),
                          )
                        : null,
                    hintText: tr(locale, 'receipts.search'),
                    hintStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: PaykColors.textSecondary,
                    ),
                    filled: true,
                    fillColor: PaykColors.sheet,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: PaykColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: PaykColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: PaykColors.primary,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 0,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            PaykPressable(
              scaleDown: PaykMotion.scaleIcon,
              onTap: onToggleFilters,
              child: AnimatedContainer(
                duration: PaykMotion.duration(context, PaykMotion.fast),
                curve: PaykMotion.easeOut,
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: (filtersOpen || activeCount > 0)
                      ? PaykColors.activePill
                      : PaykColors.sheet,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: (filtersOpen || activeCount > 0)
                        ? PaykColors.primary.withValues(alpha: 0.35)
                        : PaykColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: (filtersOpen || activeCount > 0)
                          ? PaykColors.primary
                          : PaykColors.textSecondary,
                    ),
                    if (activeCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '$activeCount',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: PaykColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        AnimatedSize(
          duration: PaykMotion.duration(context, PaykMotion.normal),
          curve: PaykMotion.easeOut,
          alignment: Alignment.topCenter,
          clipBehavior: Clip.hardEdge,
          child: AnimatedSwitcher(
            duration: PaykMotion.duration(context, PaykMotion.fast),
            switchInCurve: PaykMotion.easeOut,
            switchOutCurve: PaykMotion.easeOut,
            layoutBuilder: PaykMotion.topAlignedLayoutBuilder,
            child: filtersOpen
                ? Padding(
                    key: const ValueKey('receipts-filters-open'),
                    padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: PaykColors.sheet,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: PaykColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _DateButton(
                                label: tr(locale, 'receipts.from'),
                                value: query.dFrom,
                                onTap: onPickFrom,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _DateButton(
                                label: tr(locale, 'receipts.to'),
                                value: query.dTo,
                                onTap: onPickTo,
                              ),
                            ),
                            if (query.dFrom.isNotEmpty || query.dTo.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                onPressed: onClearDates,
                                icon: const Icon(Icons.close_rounded, size: 18),
                                color: PaykColors.textMuted,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(locale, 'receipts.fmt'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _FormatFilterGrid(
                          formats: formats,
                          selectedFmt: query.fmt,
                          locale: locale,
                          onSelectFmt: onSelectFmt,
                        ),
                        if (query.isFiltered) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: onReset,
                              child: Text(
                                tr(locale, 'receipts.reset'),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w700,
                                  color: PaykColors.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('receipts-filters-closed')),
          ),
        ),
      ],
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PaykPressable(
      scaleDown: PaykMotion.scaleButton,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: PaykColors.tile,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PaykColors.border),
        ),
        child: Row(
          children: [
            Text(
              '$label: ',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: PaykColors.textSecondary,
              ),
            ),
            Expanded(
              child: Text(
                value.isEmpty ? '—' : value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptsLoadingSkeleton extends StatelessWidget {
  const _ReceiptsLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ShimmerSweep(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            const SkeletonCard(
              radius: 18,
              padding: EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 42, height: 42, radius: 13),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SkeletonBox(
                                height: 14,
                                width: 132,
                                radius: 5,
                              ),
                            ),
                            SizedBox(width: 16),
                            SkeletonBox(height: 15, width: 72, radius: 5),
                          ],
                        ),
                        SizedBox(height: 8),
                        SkeletonBox(height: 11, width: 164, radius: 5),
                        SizedBox(height: 10),
                        Row(
                          children: [
                            SkeletonBox(height: 20, width: 88, radius: 8),
                            SizedBox(width: 6),
                            SkeletonBox(height: 20, width: 76, radius: 8),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FormatFilterGrid extends StatelessWidget {
  const _FormatFilterGrid({
    required this.formats,
    required this.selectedFmt,
    required this.locale,
    required this.onSelectFmt,
  });

  final List<String> formats;
  final String selectedFmt;
  final String locale;
  final ValueChanged<String> onSelectFmt;

  @override
  Widget build(BuildContext context) {
    // Сохранённый фильтр по формату, которого магазин уже не использует, остаётся кнопкой — его можно снять.
    final saved = parseFormat(selectedFmt);
    final keys = saved != null && !formats.contains(saved)
        ? [...formats, saved]
        : formats;

    final tiles = [
      _FormatTile(
        key: const ValueKey('receipts-fmt-all'),
        label: tr(locale, 'receipts.fmtAll'),
        assetPath: 'assets/3d/receipt.webp',
        fallbackIcon: Icons.receipt_long_rounded,
        selected: selectedFmt.isEmpty,
        onTap: () {
          HapticFeedback.selectionClick();
          onSelectFmt('');
        },
      ),
      for (final fmt in keys)
        _FormatTile(
          key: ValueKey('receipts-fmt-$fmt'),
          label: tr(locale, 'format.$fmt'),
          assetPath: switch (fmt) {
            'CL' => 'assets/3d/coat.webp',
            'RS' => 'assets/3d/plate.webp',
            _ => 'assets/3d/cart.webp',
          },
          fallbackIcon: switch (fmt) {
            'CL' => Icons.checkroom_outlined,
            'RS' => Icons.restaurant_rounded,
            _ => Icons.shopping_cart_outlined,
          },
          selected: selectedFmt == fmt,
          onTap: () {
            HapticFeedback.selectionClick();
            onSelectFmt(fmt);
          },
        ),
    ];

    if (tiles.length <= 3) {
      return Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tiles[i]),
          ],
        ],
      );
    }

    return Column(
      children: [
        for (var rowStart = 0; rowStart < tiles.length; rowStart += 2) ...[
          if (rowStart > 0) const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: tiles[rowStart]),
              const SizedBox(width: 8),
              if (rowStart + 1 < tiles.length)
                Expanded(child: tiles[rowStart + 1])
              else
                const Spacer(),
            ],
          ),
        ],
      ],
    );
  }
}

class _FormatTile extends StatelessWidget {
  const _FormatTile({
    super.key,
    required this.label,
    required this.assetPath,
    required this.fallbackIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String assetPath;
  final IconData fallbackIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dur = PaykMotion.duration(context, PaykMotion.fast);
    return PaykPressable(
      scaleDown: PaykMotion.scaleButton,
      onTap: onTap,
      child: AnimatedContainer(
        duration: dur,
        curve: PaykMotion.easeOut,
        height: 64,
        decoration: BoxDecoration(
          color: selected ? PaykColors.activePill : PaykColors.surfaceNested,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? PaykColors.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 28, 6),
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: selected ? PaykColors.primary : PaykColors.textPrimary,
                ),
              ),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: AnimatedScale(
                scale: selected ? 1.08 : 1.0,
                duration: dur,
                curve: PaykMotion.easeOut,
                child: Image.asset(
                  assetPath,
                  width: 34,
                  height: 34,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => Icon(
                    fallbackIcon,
                    size: 24,
                    color: selected ? PaykColors.primary : PaykColors.textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyReceiptsCard extends StatelessWidget {
  const _EmptyReceiptsCard({
    required this.filtered,
    required this.locale,
    this.onReset,
  });

  final bool filtered;
  final String locale;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 24),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PaykColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: PaykColors.activePill,
            ),
            child: Center(
              child: Image.asset(
                'assets/3d/receipt.webp',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tr(locale, filtered ? 'receipts.notFound' : 'receipts.empty'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(locale, filtered ? 'receipts.notFoundText' : 'receipts.emptyText'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaykColors.textSecondary,
              height: 1.4,
            ),
          ),
          if (onReset != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: onReset,
              style: OutlinedButton.styleFrom(
                foregroundColor: PaykColors.primary,
                side: const BorderSide(color: PaykColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(tr(locale, 'receipts.reset')),
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthHeaderRow extends StatelessWidget {
  const _MonthHeaderRow({
    required this.monthKey,
    required this.stats,
    required this.locale,
  });

  final String monthKey;
  final ReceiptMonth? stats;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatMonthTitle(monthKey, locale),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: PaykColors.textPrimary,
                  ),
                ),
              ),
              if (s != null)
                Text(
                  '${receiptsCountLabel(locale, s.bills)} · ${formatMoney(s.amount)}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textSecondary,
                  ),
                ),
            ],
          ),
          if (s != null && (s.earned > 0 || s.spent > 0)) ...[
            const SizedBox(height: 2),
            Wrap(
              spacing: 10,
              children: [
                if (s.earned > 0)
                  Text(
                    tr(locale, 'receipts.month.earned', {
                      'amount': '+${formatMoney(s.earned)}',
                    }),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PaykColors.success,
                    ),
                  ),
                if (s.spent > 0)
                  Text(
                    tr(locale, 'receipts.month.spent', {
                      'amount': formatMoney(s.spent),
                    }),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PaykColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ReceiptRowCard extends StatelessWidget {
  const _ReceiptRowCard({
    required this.row,
    required this.locale,
    required this.onTap,
  });

  final ReceiptRow row;
  final String locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = (row.store != null && row.store!.trim().isNotEmpty)
        ? row.store!.trim()
        : tr(locale, 'receipts.titleShort');
    final fmtLabel = formatShortName(locale, row.format);

    final returned = row.isReturned || row.isPartiallyReturned;

    return RepaintBoundary(
      child: PaykPressable(
        scaleDown: PaykMotion.scaleSubtle,
        onTap: onTap,
        child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PaykColors.sheet,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: PaykColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: returned ? PaykColors.expenseSoft : PaykColors.activePill,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: (returned ? PaykColors.danger : PaykColors.primary)
                      .withValues(alpha: 0.14),
                ),
              ),
              alignment: Alignment.center,
              child: const MyReceipts3dIcon(size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                store,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.1,
                                  color: PaykColors.textPrimary,
                                ),
                              ),
                            ),
                            if (fmtLabel != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: PaykColors.activePill,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  fmtLabel,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: PaykColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMoney(row.amount),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                          color: PaykColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: PaykColors.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            if (row.number.isNotEmpty) '№ ${row.number}',
                            '${formatShortDate(row.ts)} ${formatTime(row.ts)}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: PaykColors.textSecondary,
                          ),
                        ),
                      ),
                      if (returned)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: PaykColors.expenseSoft,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            tr(
                              locale,
                              row.isReturned
                                  ? 'receipts.row.returned'
                                  : 'receipts.row.partial',
                            ),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: PaykColors.danger,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (row.earn > 0 ||
                      row.burn > 0 ||
                      row.round > 0 ||
                      row.coupon > 0) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        if (row.earn > 0)
                          _RowChip(
                            text: tr(locale, 'receipts.row.earn', {
                              'amount': '+${formatMoney(row.earn)}',
                            }),
                            color: PaykColors.success,
                            background: PaykColors.incomeSoft,
                            icon: const CashbackPlus3dIcon(
                              size: 14,
                              fallbackColor: PaykColors.success,
                            ),
                          ),
                        if (row.burn > 0)
                          _RowChip(
                            text: tr(locale, 'receipts.row.burn', {
                              'amount': '−${formatMoney(row.burn)}',
                            }),
                            color: PaykColors.danger,
                            background: PaykColors.expenseSoft,
                            icon: const CashbackMinus3dIcon(
                              size: 14,
                              fallbackColor: PaykColors.bad,
                            ),
                          ),
                        if (row.round > 0)
                          _RowChip(
                            text: tr(locale, 'receipts.row.round', {
                              'amount': '−${formatMoney(row.round)}',
                            }),
                            color: PaykColors.primary,
                            background: PaykColors.activePill,
                          ),
                        if (row.coupon > 0)
                          _RowChip(
                            text: tr(locale, receiptDiscountKeys(row.gift).chip, {
                              'amount': '−${formatMoney(row.coupon)}',
                            }),
                            color: PaykColors.primary,
                            background: PaykColors.activePill,
                          ),
                      ],
                    ),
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

class _RowChip extends StatelessWidget {
  const _RowChip({
    required this.text,
    required this.color,
    required this.background,
    this.icon,
  });

  final String text;
  final Color color;
  final Color background;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            icon!,
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

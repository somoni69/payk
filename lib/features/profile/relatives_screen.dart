import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/birth_date_fields.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/providers.dart';
import '../gifts/fix_birth_date_screen.dart';
import '../jobs/widgets/jobs_widgets.dart';

const _noteStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 13.5,
  height: 1.4,
  color: PaykColors.textSecondary,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// Что происходит со скидкой этого близкого — одной строкой.
String relativeStatusLine(String locale, Relative r) {
  final discount = r.discount;
  if (discount != null && r.discountStatus == 'issued') {
    return tr(locale, 'relatives.discount', {
      'p': formatPercentNumber(discount.percent),
      'date': formatGiftDate(discount.validTo),
    });
  }
  if (r.discountStatus == 'used') return tr(locale, 'relatives.used');
  if (r.activeFrom case final from?) {
    return tr(locale, 'relatives.waiting', {
      'date': formatGiftDate(from),
      'next': formatGiftDate(r.nextDiscount),
    });
  }
  return tr(locale, 'relatives.next', {'date': formatGiftDate(r.nextDiscount)});
}

/// «Дни рождения близких» (`/profile/relatives`): напоминание и скидка на один
/// чек. Все сроки и числа правил присылает сервер.
class RelativesScreen extends ConsumerStatefulWidget {
  const RelativesScreen({super.key});

  @override
  ConsumerState<RelativesScreen> createState() => _RelativesScreenState();
}

class _RelativesScreenState extends ConsumerState<RelativesScreen>
    with WidgetsBindingObserver {
  RelativesBlock? _data;
  String? _error;
  var _off = false;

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
      final data = await ref.read(relativesApiProvider).get();
      if (!mounted) return;
      setState(() {
        _data = data;
        _off = false;
        _error = null;
      });
    } catch (err) {
      if (!mounted) return;
      final off = err is ApiException && err.code == 'relatives_disabled';
      if (off) ref.invalidate(meProvider);
      setState(() {
        _off = off;
        _error = off ? null : errorText(err);
      });
    }
  }

  void _apply(RelativesBlock data, String messageKey) {
    if (!mounted) return;
    setState(() => _data = data);
    showPaykMessage(context, tr(ref.read(localeProvider), messageKey));
    ref.invalidate(meProvider);
  }

  Future<void> _openForm(RelativesBlock rules, Relative? relative) async {
    HapticFeedback.lightImpact();
    final result = await showModalBottomSheet<Object>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: PaykColors.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RelativeSheet(rules: rules, relative: relative),
    );
    if (!mounted) return;
    if (result is RelativesBlock) {
      _apply(result, 'common.saved');
    } else if (result == _SheetAction.remove && relative != null) {
      await _remove(relative);
    } else if (result is ApiException) {
      // Близкого уже удалили с другого телефона.
      showPaykMessage(context, errorText(result));
      await _load();
    }
  }

  Future<void> _remove(Relative relative) async {
    final locale = ref.read(localeProvider);
    final ok = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: tr(locale, 'relatives.removeTitle', {'name': relative.name}),
      text: tr(
        locale,
        relative.discountStatus == 'issued'
            ? 'relatives.removeTextIssued'
            : 'relatives.removeText',
      ),
      confirmLabel: tr(locale, 'relatives.remove'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      final data = await ref.read(relativesApiProvider).remove(relative.id);
      _apply(data, 'relatives.removed');
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      if (err is ApiException && err.status == 404) await _load();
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
        title: tr(locale, 'relatives.title'),
        backTooltip: tr(locale, 'common.back'),
      ),
      body: _off
          ? EmptyState(
              key: const ValueKey('relatives-off'),
              iconWidget: const Party3dIcon(size: 46),
              title: tr(locale, 'relatives.off'),
              body: '',
            )
          : data != null
          ? _buildList(locale, data)
          : _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  SkeletonBox(height: 96, radius: 20),
                  SizedBox(height: 12),
                  SkeletonBox(height: 84, radius: 20),
                ],
              ),
            ),
    );
  }

  Widget _buildList(String locale, RelativesBlock data) {
    final full = data.items.length >= data.max;
    return RefreshIndicator(
      color: PaykColors.primary,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          28 + MediaQuery.paddingOf(context).bottom,
        ),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        children: [
          SoftPanel(
            child: Text(
              tr(locale, 'relatives.intro', {
                'days': '${data.beforeDays}',
                'p': formatPercentNumber(data.percent),
              }),
              style: _noteStyle.copyWith(
                fontSize: 15,
                color: PaykColors.textPrimary,
              ),
            ),
          ),
          for (final r in data.items) ...[
            const SizedBox(height: 12),
            PaykPressable(
              scaleDown: PaykMotion.scaleSubtle,
              onTap: () => _openForm(data, r),
              child: SoftPanel(
                key: ValueKey('relative-${r.id}'),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: PaykColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${tr(locale, 'relatives.rel.${r.relation}')} · ${formatGiftDate(r.dob)}',
                            style: _noteStyle,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            relativeStatusLine(locale, r),
                            style: r.discountStatus == 'issued'
                                ? _noteStyle.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: PaykColors.primary,
                                  )
                                : _noteStyle,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.edit_outlined,
                      size: 20,
                      color: PaykColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (full)
            Text(
              tr(locale, 'relatives.full', {'max': '${data.max}'}),
              key: const ValueKey('relatives-full'),
              style: _noteStyle.copyWith(fontSize: 14),
            )
          else
            FilledButton.icon(
              key: const ValueKey('relatives-add'),
              onPressed: () => _openForm(data, null),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(tr(locale, 'relatives.add')),
            ),
          const SizedBox(height: 14),
          Text(
            [
              tr(locale, 'relatives.rule1', {'max': '${data.max}'}),
              tr(locale, 'relatives.rule2', {'days': '${data.waitDays}'}),
              tr(locale, 'relatives.rule3'),
            ].map((s) => '• $s').join('\n'),
            style: _noteStyle,
          ),
        ],
      ),
    );
  }
}

enum _SheetAction { remove }

/// Форма близкого. Закрывается с новым разделом, с [_SheetAction.remove] или с
/// ошибкой 404 (близкого уже нет).
class _RelativeSheet extends ConsumerStatefulWidget {
  const _RelativeSheet({required this.rules, required this.relative});

  final RelativesBlock rules;
  final Relative? relative;

  @override
  ConsumerState<_RelativeSheet> createState() => _RelativeSheetState();
}

class _RelativeSheetState extends ConsumerState<_RelativeSheet> {
  late final _name = TextEditingController(text: widget.relative?.name);
  final _day = TextEditingController();
  final _year = TextEditingController();
  int? _month;
  late String? _relation = widget.relative?.relation;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    final parts = widget.relative?.dob.split('-') ?? const [];
    if (parts.length == 3) {
      _year.text = parts[0];
      _month = int.tryParse(parts[1]);
      _day.text = '${int.tryParse(parts[2]) ?? ''}';
    }
    for (final c in [_name, _day, _year]) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    _day.dispose();
    _year.dispose();
    super.dispose();
  }

  String? get _iso => buildValidPassportBirthIso(
    day: _day.text,
    month: _month,
    year: _year.text,
  );

  Future<void> _submit() async {
    final locale = ref.read(localeProvider);
    final iso = _iso;
    final relation = _relation;
    if (_busy || relation == null) return;
    if (iso == null) {
      setState(() => _error = tr(locale, 'bdate.invalid'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await ref
          .read(relativesApiProvider)
          .save(
            id: widget.relative?.id,
            name: _name.text.trim(),
            relation: relation,
            dob: iso,
          );
      if (mounted) Navigator.of(context).pop(data);
    } catch (err) {
      if (!mounted) return;
      if (err is ApiException && err.status == 404) {
        Navigator.of(context).pop(err);
        return;
      }
      setState(() {
        _busy = false;
        _error = errorText(err);
      });
    }
  }

  InputDecoration _decoration(String label) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: PaykColors.border),
    );
    return InputDecoration(
      labelText: label,
      counterText: '',
      filled: true,
      fillColor: PaykColors.sheet,
      border: border,
      enabledBorder: border,
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final relative = widget.relative;
    final locked = relative != null && !relative.canChangeDate;
    final iso = _iso;
    final newDate = relative == null || (iso != null && iso != relative.dob);
    final relations = {...widget.rules.relations, ?_relation};
    final ready =
        !_busy &&
        _name.text.trim().isNotEmpty &&
        _relation != null &&
        _day.text.isNotEmpty &&
        _month != null &&
        _year.text.length == 4;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                locale,
                relative == null ? 'relatives.addTitle' : 'relatives.editTitle',
              ),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('relative-name'),
              controller: _name,
              enabled: !_busy,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              decoration: _decoration(tr(locale, 'relatives.name')),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey('relative-relation'),
              initialValue: _relation,
              isExpanded: true,
              decoration: _decoration(tr(locale, 'relatives.relation')),
              items: [
                for (final key in relations)
                  DropdownMenuItem(
                    value: key,
                    child: Text(tr(locale, 'relatives.rel.$key')),
                  ),
              ],
              onChanged: _busy ? null : (v) => setState(() => _relation = v),
            ),
            const SizedBox(height: 16),
            Text(
              tr(locale, 'relatives.dob'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            BirthDateFields(
              day: _day,
              month: _month,
              year: _year,
              locale: locale,
              onMonth: (v) => setState(() => _month = v),
              dayLabel: tr(locale, 'bdate.day'),
              monthLabel: tr(locale, 'bdate.month'),
              yearLabel: tr(locale, 'bdate.year'),
              enabled: !_busy && !locked,
              decoration: _decoration,
            ),
            const SizedBox(height: 8),
            Text(
              locked && relative.changeFrom != null
                  ? tr(locale, 'relatives.dateLocked', {
                      'date': formatGiftDate(relative.changeFrom!),
                    })
                  : !newDate
                  ? tr(locale, 'relatives.dateRule')
                  : tr(
                      locale,
                      relative == null
                          ? 'relatives.dateNew'
                          : 'relatives.dateChanged',
                      {'days': '${widget.rules.waitDays}'},
                    ),
              key: const ValueKey('relative-date-hint'),
              style: _noteStyle,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(
                error,
                key: const ValueKey('relative-error'),
                style: _noteStyle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              key: const ValueKey('relative-save'),
              onPressed: ready ? _submit : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(tr(locale, 'common.save')),
            ),
            if (relative != null) ...[
              const SizedBox(height: 6),
              TextButton(
                key: const ValueKey('relative-delete'),
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pop(_SheetAction.remove),
                style: TextButton.styleFrom(foregroundColor: PaykColors.danger),
                child: Text(tr(locale, 'relatives.removeLong')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

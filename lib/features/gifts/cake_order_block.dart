import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/i18n/strings.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../jobs/widgets/jobs_widgets.dart';

/// `ГГГГ-ММ-ДД` → «25.12».
String cakeDay(String day) =>
    day.length < 10 ? day : '${day.substring(8, 10)}.${day.substring(5, 7)}';

/// Дни визита: от ближайшего слота до последнего. Дни ресторана, без поясов.
List<String> cakeDays(GiftCake cake) {
  final first = DateTime.tryParse('${cake.first?.substring(0, 10)}T00:00:00Z');
  final last = DateTime.tryParse('${cake.last?.substring(0, 10)}T00:00:00Z');
  if (first == null || last == null) return const [];
  return [
    for (
      var day = first;
      !day.isAfter(last) && day.difference(first).inDays < 62;
      day = day.add(const Duration(days: 1))
    )
      formatIsoDate(day),
  ];
}

int _minutes(String hhmm) =>
    int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(3, 5));

/// Время визита в этот день: часы ресторана с шагом `step`; в первый день — не
/// раньше ближайшего слота, в последний — не позже последнего.
List<String> cakeTimes(GiftCake cake, String day) {
  final first = cake.first;
  final last = cake.last;
  if (first == null || last == null || day.isEmpty) return const [];
  var from = _minutes(cake.hoursFrom);
  var to = _minutes(cake.hoursTo);
  if (day == first.substring(0, 10)) {
    final slot = _minutes(first.substring(11));
    if (slot > from) from = slot;
  }
  if (day == last.substring(0, 10)) {
    final slot = _minutes(last.substring(11));
    if (slot < to) to = slot;
  }
  return [
    for (var m = from; m <= to; m += cake.step)
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}',
  ];
}

const _noteStyle = TextStyle(
  fontFamily: 'Inter',
  fontSize: 13,
  height: 1.35,
  color: PaykColors.textSecondary,
);

/// Заказ торта заранее у выбранного торта: статус последнего заказа и кнопки
/// «Заказать торт» / «Изменить» / «Отменить».
class CakeOrderBlock extends ConsumerStatefulWidget {
  const CakeOrderBlock({
    super.key,
    required this.gift,
    required this.locale,
    required this.onUpdated,
    required this.onReload,
  });

  final GiftView gift;
  final String locale;
  final ValueChanged<GiftView> onUpdated;
  final Future<GiftView?> Function() onReload;

  @override
  ConsumerState<CakeOrderBlock> createState() => _CakeOrderBlockState();
}

class _CakeOrderBlockState extends ConsumerState<CakeOrderBlock> {
  var _busy = false;

  String? _statusText(CakeOrder order) => switch (order.status) {
    'new' => tr(widget.locale, 'cake.stNew'),
    'accepted' => tr(widget.locale, 'cake.stAccepted'),
    'declined' => tr(widget.locale, 'cake.stDeclined', {
      'reason': order.declineReason ?? '',
    }),
    'done' => tr(widget.locale, 'cake.stDone'),
    'missed' => tr(widget.locale, 'cake.stMissed'),
    _ => null,
  };

  Future<void> _openForm(CakeOrder? order) async {
    final cake = widget.gift.cake;
    if (cake == null) return;
    HapticFeedback.lightImpact();
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: PaykColors.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CakeSheet(
        gift: widget.gift,
        cake: cake,
        order: order,
        locale: widget.locale,
        onUpdated: widget.onUpdated,
        onReload: widget.onReload,
      ),
    );
  }

  Future<void> _cancel(CakeOrder order) async {
    final locale = widget.locale;
    final ok = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: tr(locale, 'cake.cancelTitle'),
      text: tr(locale, 'cake.cancelText', {
        'date': cakeDay(order.visitDate),
        'time': order.visitTime,
      }),
      confirmLabel: tr(locale, 'cake.cancelYes'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final view = await ref.read(giftsApiProvider).cancelCake(widget.gift.id);
      if (!mounted) return;
      showPaykMessage(context, tr(locale, 'cake.cancelled'));
      widget.onUpdated(view);
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      await widget.onReload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final cake = widget.gift.cake;
    final last = widget.gift.cakeOrder;
    // Отменённый заказ не показываем — снова «Заказать торт».
    final order = last?.status == 'cancelled' ? null : last;
    if (cake == null || (order == null && !cake.canOrder)) {
      return const SizedBox.shrink();
    }
    final live = order != null && order.isLive;
    final bad = order?.status == 'declined' || order?.status == 'missed';
    final status = order == null ? null : _statusText(order);

    return Container(
      key: const ValueKey('cake-block'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaykColors.surfaceNested,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaykColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.cake_outlined,
                size: 18,
                color: PaykColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr(locale, 'cake.title'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (order != null && status != null) ...[
            const SizedBox(height: 8),
            Text(
              status,
              key: const ValueKey('cake-status'),
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: bad ? PaykColors.danger : PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(locale, 'cake.when', {
                'date': cakeDay(order.visitDate),
                'time': order.visitTime,
                'n': '${order.guests}',
                'unit': plural(order.guests, 'гость', 'гостя', 'гостей'),
              }),
              style: _noteStyle.copyWith(
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (order.comment case final comment?) ...[
              const SizedBox(height: 4),
              Text(
                tr(locale, 'cake.commentLine', {'text': comment}),
                style: _noteStyle,
              ),
            ],
          ],
          if (live && order.canChange) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('cake-change'),
                    onPressed: _busy ? null : () => _openForm(order),
                    child: Text(tr(locale, 'cake.change')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('cake-cancel'),
                    onPressed: _busy ? null : () => _cancel(order),
                    child: Text(tr(locale, 'cake.cancel')),
                  ),
                ),
              ],
            ),
          ] else if (live) ...[
            const SizedBox(height: 8),
            Text(
              tr(locale, 'cake.lateHint', {'h': '${cake.minHours}'}),
              style: _noteStyle,
            ),
          ] else if (cake.canOrder) ...[
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('cake-order-open'),
              onPressed: () => _openForm(null),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                tr(locale, order == null ? 'cake.order' : 'cake.again'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(locale, 'cake.hint', {'h': '${cake.minHours}'}),
              textAlign: TextAlign.center,
              style: _noteStyle,
            ),
          ],
        ],
      ),
    );
  }
}

/// Форма заказа: торт, день, время, гости, комментарий.
class _CakeSheet extends ConsumerStatefulWidget {
  const _CakeSheet({
    required this.gift,
    required this.cake,
    required this.order,
    required this.locale,
    required this.onUpdated,
    required this.onReload,
  });

  final GiftView gift;
  final GiftCake cake;

  /// Действующий заказ, который меняют; `null` — новый.
  final CakeOrder? order;
  final String locale;
  final ValueChanged<GiftView> onUpdated;
  final Future<GiftView?> Function() onReload;

  @override
  ConsumerState<_CakeSheet> createState() => _CakeSheetState();
}

class _CakeSheetState extends ConsumerState<_CakeSheet> {
  late GiftCake _cake = widget.cake;
  late final _comment = TextEditingController(text: widget.order?.comment);
  String? _day;
  String? _time;
  late int? _guests = widget.order?.guests;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _day = widget.order?.visitDate ?? widget.gift.bday;
    _time = widget.order?.visitTime;
    _fitSlots();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  /// День и время, которых уже нет, сменяются на первые доступные.
  void _fitSlots() {
    final days = cakeDays(_cake);
    if (!days.contains(_day)) _day = days.isEmpty ? null : days.first;
    final times = cakeTimes(_cake, _day ?? '');
    if (!times.contains(_time)) _time = times.isEmpty ? null : times.first;
  }

  Future<void> _submit() async {
    final day = _day;
    final time = _time;
    final guests = _guests;
    if (_busy || day == null || time == null || guests == null) return;
    final locale = widget.locale;
    final edit = widget.order != null;
    final comment = _comment.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final view = await ref
          .read(giftsApiProvider)
          .orderCake(
            widget.gift.id,
            date: day,
            time: time,
            guests: guests,
            comment: comment.isEmpty ? null : comment,
            change: edit,
          );
      if (!mounted) return;
      showPaykMessage(context, tr(locale, edit ? 'cake.saved' : 'cake.sent'));
      widget.onUpdated(view);
      Navigator.of(context).pop();
    } catch (err) {
      if (!mounted) return;
      final status = err is ApiException ? err.status : 0;
      // Заказ или подарок уже изменились — форма больше не к месту.
      if (status == 403 || status == 404 || status == 409) {
        showPaykMessage(context, errorText(err));
        Navigator.of(context).pop();
        await widget.onReload();
        return;
      }
      final fresh = status == 422 ? await widget.onReload() : null;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(err);
        _cake = fresh?.cake ?? _cake;
        _fitSlots();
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
      filled: true,
      fillColor: PaykColors.sheet,
      border: border,
      enabledBorder: border,
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final edit = widget.order != null;
    final photo = jobLogoUrl(_cake.photo);
    final desc = giftOptionName(
      nameTj: _cake.descTj,
      nameRu: _cake.descRu,
      locale: locale,
    );
    final maxGuests = _cake.maxGuests < (_guests ?? 1)
        ? _guests!
        : _cake.maxGuests;

    String dayLabel(String day) {
      final weekday = DateTime.parse('${day}T12:00:00Z').weekday % 7;
      return '${cakeDay(day)} · ${tr(locale, 'cake.wd$weekday')}';
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          key: const ValueKey('cake-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(locale, edit ? 'cake.editTitle' : 'cake.order'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: photo.isEmpty
                        ? const Center(child: Gift3dIcon(size: 44))
                        : Image.network(
                            photo,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Center(child: Gift3dIcon(size: 44)),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        giftOptionName(
                          nameTj: _cake.nameTj,
                          nameRu: _cake.nameRu,
                          locale: locale,
                        ),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: PaykColors.textPrimary,
                        ),
                      ),
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(desc, style: _noteStyle),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey('cake-day-$_day-${_cake.first}'),
              initialValue: _day,
              isExpanded: true,
              decoration: _decoration(tr(locale, 'cake.day')),
              items: [
                for (final day in cakeDays(_cake))
                  DropdownMenuItem(value: day, child: Text(dayLabel(day))),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _day = value;
                      _fitSlots();
                    }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('cake-time-$_day-$_time-${_cake.first}'),
              initialValue: _time,
              isExpanded: true,
              decoration: _decoration(tr(locale, 'cake.time')),
              items: [
                for (final time in cakeTimes(_cake, _day ?? ''))
                  DropdownMenuItem(value: time, child: Text(time)),
              ],
              onChanged: _busy ? null : (v) => setState(() => _time = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const ValueKey('cake-guests'),
              initialValue: _guests,
              isExpanded: true,
              hint: Text(tr(locale, 'cake.guestsPick')),
              decoration: _decoration(tr(locale, 'cake.guests')),
              items: [
                for (var n = 1; n <= maxGuests; n++)
                  DropdownMenuItem(value: n, child: Text('$n')),
              ],
              onChanged: _busy ? null : (v) => setState(() => _guests = v),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('cake-comment'),
              controller: _comment,
              enabled: !_busy,
              maxLength: 200,
              minLines: 2,
              maxLines: 3,
              decoration: _decoration(tr(locale, 'cake.comment'))
                  .copyWith(hintText: tr(locale, 'cake.commentPh')),
            ),
            const SizedBox(height: 4),
            Text(
              tr(locale, 'cake.formHint', {'h': '${_cake.minHours}'}),
              style: _noteStyle,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 10),
              Text(
                error,
                key: const ValueKey('cake-error'),
                style: _noteStyle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('cake-submit'),
              onPressed:
                  _busy || _day == null || _time == null || _guests == null
                  ? null
                  : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(tr(locale, edit ? 'cake.save' : 'cake.send')),
            ),
          ],
        ),
      ),
    );
  }
}

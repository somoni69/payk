import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/i18n/strings.dart';
import '../../../core/motion/payk_motion.dart';
import '../../../core/theme/payk_colors.dart';
import '../../../core/widgets/message.dart';
import '../../../data/api/api_exception.dart';
import '../../../data/jobs/jobs_helpers.dart';
import '../../../data/jobs/jobs_models.dart';
import '../../../data/jobs/jobs_providers.dart';

/// Общий AppBar для экранов раздела «Вакансии» в стиле Payk.
PreferredSizeWidget buildJobsAppBar(
  BuildContext context, {
  required String title,
  VoidCallback? onBack,
  List<Widget>? actions,
}) {
  return AppBar(
    backgroundColor: PaykColors.canvas,
    elevation: 0,
    scrolledUnderElevation: 0,
    leading: PaykPressable(
      scaleDown: PaykMotion.scaleIcon,
      child: IconButton(
        icon: const Icon(
          Icons.arrow_back_ios_new_rounded,
          color: PaykColors.textPrimary,
          size: 20,
        ),
        onPressed: () {
          HapticFeedback.lightImpact();
          if (onBack != null) {
            onBack();
          } else {
            Navigator.of(context).maybePop();
          }
        },
      ),
    ),
    centerTitle: true,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: PaykColors.textPrimary,
      ),
    ),
    actions: actions,
  );
}

/// Логотип компании-работодателя с аккуратным fallback.
class CompanyLogo extends StatelessWidget {
  const CompanyLogo({super.key, required this.logo, this.size = 48});

  final String? logo;
  final double size;

  @override
  Widget build(BuildContext context) {
    final src = jobLogoUrl(logo);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: PaykColors.tile,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PaykColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: src.isNotEmpty
          ? Image.network(
              src,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(
                Icons.business_rounded,
                size: size * 0.45,
                color: PaykColors.textMuted,
              ),
            )
          : Icon(
              Icons.business_rounded,
              size: size * 0.45,
              color: PaykColors.textMuted,
            ),
    );
  }
}

/// Текст зарплаты: суммы жирным и табличными цифрами, «По договорённости» — спокойнее.
class JobSalaryText extends StatelessWidget {
  const JobSalaryText({
    super.key,
    required this.text,
    this.kind,
    this.fontSize = 17,
  });

  final String text;
  final String? kind;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final negotiable = kind == 'negotiable';
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: fontSize,
        fontWeight: negotiable ? FontWeight.w600 : FontWeight.w800,
        color: negotiable ? PaykColors.textSecondary : PaykColors.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Карточка вакансии в списке или карусели рекомендаций.
class JobCard extends StatelessWidget {
  const JobCard({
    super.key,
    required this.item,
    required this.locale,
    required this.onTap,
    this.compact = false,
  });

  final JobItem item;
  final String locale;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final place = [
      if (item.city != null && item.city!.isNotEmpty) item.city!,
      if (item.district != null && item.district!.isNotEmpty) item.district!,
    ].join(', ');
    final schedule = item.schedule != null
        ? tr(locale, 'jobs.schedule.${item.schedule}')
        : null;
    final scheduleText = schedule != null
        ? (item.scheduleNote != null && item.scheduleNote!.isNotEmpty
              ? '$schedule · ${item.scheduleNote}'
              : schedule)
        : null;
    final published = jobPublishedLabel(
      item.publishedAt,
      todayLabel: tr(locale, 'jobs.today'),
      yesterdayLabel: tr(locale, 'jobs.yesterday'),
      locale: locale,
    );

    final content = Container(
      width: compact ? 276 : null,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: item.pinned
              ? PaykColors.primary.withValues(alpha: 0.35)
              : PaykColors.border,
          width: item.pinned ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A1D29).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CompanyLogo(logo: item.company.logo, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.company.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: PaykColors.textSecondary,
                            ),
                          ),
                        ),
                        if (item.company.verified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: PaykColors.primary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.pinned)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.push_pin_rounded,
                    size: 16,
                    color: PaykColors.primary,
                  ),
                )
              else if (item.favorite)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.favorite_rounded,
                    size: 18,
                    color: PaykColors.danger,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          JobSalaryText(
            text: item.salaryText,
            kind: item.salaryKind,
            fontSize: 17,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (place.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: PaykColors.textSecondary,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaykColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              if (item.distanceKm != null)
                Text(
                  tr(locale, 'jobs.km', {
                    'n': item.distanceKm!
                        .toStringAsFixed(item.distanceKm! >= 10 ? 0 : 1)
                        .replaceAll('.', ','),
                  }),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.primary,
                  ),
                ),
              if (scheduleText != null)
                Text(
                  scheduleText,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: PaykColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                published,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: PaykColors.textMuted,
                ),
              ),
              const Spacer(),
              if (item.applied)
                Text(
                  tr(locale, 'jobs.youApplied'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.success,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return PaykPressable(
      scaleDown: PaykMotion.scaleSubtle,
      onTap: onTap,
      child: content,
    );
  }
}

/// Плашка «Подходите ли вы?» на карточке вакансии.
class FitBadge extends StatelessWidget {
  const FitBadge({
    super.key,
    required this.rows,
    required this.locale,
    required this.onFillResume,
  });

  final List<FitRow> rows;
  final String locale;
  final VoidCallback onFillResume;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final noResume = rows.length == 1 && rows.first.key == 'resume';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.tile,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PaykColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(locale, 'jobs.v.fit'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: PaykColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  rows[i].ok == true
                      ? Icons.check_circle_rounded
                      : rows[i].ok == false
                      ? Icons.cancel_rounded
                      : Icons.help_outline_rounded,
                  size: 20,
                  color: rows[i].ok == true
                      ? PaykColors.success
                      : rows[i].ok == false
                      ? PaykColors.danger
                      : PaykColors.textMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    rows[i].text,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      height: 1.35,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (noResume) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onFillResume,
              style: FilledButton.styleFrom(
                backgroundColor: PaykColors.brandSoft,
                foregroundColor: PaykColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                tr(locale, 'jobs.v.fillResume'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Чипы выбора языков в резюме (`tj`, `ru`, `en`, `uz`).
class LanguageChips extends StatelessWidget {
  const LanguageChips({
    super.key,
    required this.selected,
    required this.locale,
    required this.onChanged,
  });

  final List<String> selected;
  final String locale;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final lang in jobLanguages)
          FilterChip(
            label: Text(tr(locale, 'jobs.lang.$lang')),
            selected: selected.contains(lang),
            selectedColor: PaykColors.brandSoft,
            checkmarkColor: PaykColors.primary,
            backgroundColor: Colors.white,
            side: BorderSide(
              color: selected.contains(lang)
                  ? PaykColors.primary
                  : PaykColors.border,
            ),
            labelStyle: TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: selected.contains(lang)
                  ? PaykColors.primary
                  : PaykColors.textPrimary,
            ),
            onSelected: (on) {
              final next = List<String>.from(selected);
              if (on) {
                if (!next.contains(lang)) next.add(lang);
              } else {
                next.remove(lang);
              }
              onChanged(next);
            },
          ),
      ],
    );
  }
}

/// Точка на карте вакансий.
class JobsMapPoint {
  const JobsMapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    required this.title,
  });

  final int id;
  final double lat;
  final double lng;
  final String title;
}

/// Карта OpenStreetMap (`flutter_map`) с метками вакансий.
/// Работает без ключа Google Maps (по инструкции: пока ключей Google Maps SDK нет —
/// показываем карту/точки и кнопку «Открыть в Google Картах»).
class JobsMapView extends StatelessWidget {
  const JobsMapView({
    super.key,
    required this.points,
    this.interactive = true,
    this.selectedId,
    this.onSelect,
  });

  static const _dushanbe = LatLng(38.5598, 68.787);

  final List<JobsMapPoint> points;
  final bool interactive;
  final int? selectedId;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final center = points.isNotEmpty
        ? LatLng(points.first.lat, points.first.lng)
        : _dushanbe;
    final initialCameraFit = points.length > 1
        ? CameraFit.bounds(
            bounds: LatLngBounds.fromPoints([
              for (final p in points) LatLng(p.lat, p.lng),
            ]),
            padding: const EdgeInsets.all(42),
          )
        : null;

    return FlutterMap(
      options: MapOptions(
        initialCenter: center,
        initialZoom: points.isNotEmpty ? 14.5 : 12.0,
        initialCameraFit: initialCameraFit,
        interactionOptions: InteractionOptions(
          flags: interactive ? InteractiveFlag.all : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'app.payk.payk',
        ),
        MarkerLayer(
          markers: [
            for (final p in points)
              Marker(
                point: LatLng(p.lat, p.lng),
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: interactive ? () => onSelect?.call(p.id) : null,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: selectedId == p.id ? 28 : 22,
                      height: selectedId == p.id ? 28 : 22,
                      decoration: BoxDecoration(
                        color: selectedId == p.id
                            ? PaykColors.primaryDark
                            : PaykColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Кнопка «Помочь с текстом (ИИ)» с разовым запросом согласия.
class JobsAiHelpButton extends ConsumerStatefulWidget {
  const JobsAiHelpButton({
    super.key,
    required this.locale,
    required this.consented,
    required this.buildInput,
    required this.onResult,
  });

  final String locale;
  final bool consented;
  final QuickResumeIn? Function() buildInput;
  final ValueChanged<ResumeAiOut> onResult;

  @override
  ConsumerState<JobsAiHelpButton> createState() => _JobsAiHelpButtonState();
}

class _JobsAiHelpButtonState extends ConsumerState<JobsAiHelpButton> {
  var _busy = false;
  late var _agreed = widget.consented;

  @override
  void didUpdateWidget(covariant JobsAiHelpButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.consented && !_agreed) _agreed = true;
  }

  Future<void> _run({required bool consent}) async {
    final answers = widget.buildInput();
    if (answers == null) {
      showPaykMessage(context, tr(widget.locale, 'jobs.ai.needPosition'));
      return;
    }
    setState(() => _busy = true);
    try {
      final out = await ref
          .read(jobsApiProvider)
          .resumeAi(answers, consent: consent);
      if (!mounted) return;
      setState(() => _agreed = true);
      widget.onResult(out);
      showPaykMessage(context, tr(widget.locale, 'jobs.ai.done'));
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.code == 'consent') {
        setState(() => _agreed = false);
        await _askConsent();
      } else {
        showPaykMessage(context, errorText(error));
      }
    } catch (error) {
      if (!mounted) return;
      showPaykMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _askConsent() async {
    final answers = widget.buildInput();
    if (answers == null) {
      showPaykMessage(context, tr(widget.locale, 'jobs.ai.needPosition'));
      return;
    }
    final agreed = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: PaykColors.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(widget.locale, 'jobs.ai.consentTitle'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr(widget.locale, 'jobs.ai.consentText'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  height: 1.45,
                  color: PaykColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(tr(widget.locale, 'common.cancel')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: PaykColors.primary,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(tr(widget.locale, 'jobs.ai.agree')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (agreed == true && mounted) {
      await _run(consent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.tonalIcon(
        onPressed: _busy
            ? null
            : () => (_agreed || widget.consented)
                  ? _run(consent: false)
                  : _askConsent(),
        style: FilledButton.styleFrom(
          backgroundColor: PaykColors.brandSoft,
          foregroundColor: PaykColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome_rounded, size: 18),
        label: Text(
          tr(widget.locale, 'jobs.ai.button'),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Универсальное окно подтверждения действия (удаление, блокировка, отзыв отклика).
Future<bool> showJobsConfirmSheet(
  BuildContext context, {
  required String locale,
  required String title,
  String? text,
  required String confirmLabel,
  bool danger = false,
}) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    backgroundColor: PaykColors.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
              ),
            ),
            if (text != null && text.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                text,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  height: 1.4,
                  color: PaykColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(tr(locale, 'common.cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          danger ? PaykColors.danger : PaykColors.primary,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return res == true;
}

/// Модалка жалобы на вакансию или чат (3..1000 символов).
Future<void> showJobsComplaintSheet(
  BuildContext context, {
  required String locale,
  required String title,
  required Future<void> Function(String reason) onSubmit,
}) async {
  final controller = TextEditingController();
  String? error;
  var busy = false;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: PaykColors.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + inset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(locale, 'jobs.chat.complainText'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    height: 1.4,
                    color: PaykColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: tr(locale, 'jobs.chat.complainReason'),
                    errorText: error,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onChanged: (_) {
                    if (error != null) setModalState(() => error = null);
                  },
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final value = controller.text.trim();
                          if (value.length < 3) {
                            setModalState(
                              () => error = tr(
                                locale,
                                'jobs.chat.complainShort',
                              ),
                            );
                            return;
                          }
                          setModalState(() => busy = true);
                          try {
                            await onSubmit(value);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              showPaykMessage(
                                context,
                                tr(locale, 'jobs.chat.complainSent'),
                              );
                            }
                          } catch (err) {
                            if (ctx.mounted) {
                              setModalState(() {
                                busy = false;
                                error = errorText(err);
                              });
                            }
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: PaykColors.primary,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(tr(locale, 'jobs.chat.complainSend')),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  controller.dispose();
}

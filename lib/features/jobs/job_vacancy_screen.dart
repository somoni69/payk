import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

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
import 'widgets/jobs_widgets.dart';

/// Полная карточка вакансии: условия, обязанности, требования, «Подходите ли вы?»,
/// звонок (с нерабочими часами и долгим нажатием), чат, отклик, избранное, шаринг и жалоба.
class JobVacancyScreen extends ConsumerStatefulWidget {
  const JobVacancyScreen({super.key, required this.vacancyId});

  final int vacancyId;

  @override
  ConsumerState<JobVacancyScreen> createState() => _JobVacancyScreenState();
}

class _JobVacancyScreenState extends ConsumerState<JobVacancyScreen> {
  JobVacancy? _v;
  String? _error;
  JobPhone? _phone;
  String? _busy; // 'call' | 'write' | 'fav'

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final v = await ref.read(jobsApiProvider).vacancy(widget.vacancyId);
      if (!mounted) return;
      setState(() => _v = v);
    } on ApiException catch (err) {
      if (!mounted) return;
      final locale = ref.read(localeProvider);
      setState(
        () => _error = err.status == 404
            ? tr(locale, 'jobs.v.notFound')
            : errorText(err),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  Future<JobPhone?> _revealPhone(String locale) async {
    if (_phone != null) return _phone;
    try {
      final p = await ref.read(jobsApiProvider).phone(widget.vacancyId);
      if (!mounted) return null;
      setState(() => _phone = p);
      return p;
    } on ApiException catch (err) {
      if (!mounted) return null;
      if (err.code == 'no_phone' || err.status == 404) {
        setState(() => _v = _v?.copyWith(hasPhone: false));
      }
      showPaykMessage(context, errorText(err));
      return null;
    } catch (err) {
      if (!mounted) return null;
      showPaykMessage(context, errorText(err));
      return null;
    }
  }

  void _dial(JobPhone phone) {
    ref.read(jobsApiProvider).call(widget.vacancyId).catchError((_) {});
    launchPhoneDialer(phone.phone);
  }

  Future<void> _onCall(String locale) async {
    if (_busy != null) return;
    setState(() => _busy = 'call');
    final phone = await _revealPhone(locale);
    if (!mounted) return;
    setState(() => _busy = null);
    if (phone == null) return;
    if (phone.inHours) {
      _dial(phone);
    } else {
      await _showOffHoursSheet(locale, phone);
    }
  }

  Future<void> _onCallLongPress(String locale) async {
    if (_busy != null) return;
    HapticFeedback.mediumImpact();
    setState(() => _busy = 'call');
    final phone = await _revealPhone(locale);
    if (!mounted) return;
    setState(() => _busy = null);
    if (phone == null) return;
    await _showCallMenuSheet(locale, phone);
  }

  Future<void> _showOffHoursSheet(String locale, JobPhone phone) async {
    await showModalBottomSheet<void>(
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
                tr(locale, 'jobs.offhoursTitle'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textPrimary,
                ),
              ),
              if (phone.callFrom != null && phone.callTo != null) ...[
                const SizedBox(height: 8),
                Text(
                  tr(locale, 'jobs.offhoursText', {
                    'from': phone.callFrom!,
                    'to': phone.callTo!,
                  }),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    height: 1.4,
                    color: PaykColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _dial(phone);
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(tr(locale, 'jobs.callAnyway')),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _onWrite();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: PaykColors.primary,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(tr(locale, 'jobs.writeChat')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCallMenuSheet(String locale, JobPhone phone) async {
    final v = _v;
    if (v == null) return;
    await showModalBottomSheet<void>(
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
                tr(locale, 'jobs.callMenu'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  color: PaykColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formatJobPhone(phone.phone),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: PaykColors.textPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _dial(phone);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: PaykColors.primary,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.phone_outlined, size: 19),
                label: Text(tr(locale, 'jobs.call')),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: phone.phone));
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    showPaykMessage(context, tr(locale, 'jobs.copied'));
                  }
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(tr(locale, 'jobs.copy')),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await shareJobVcard(
                    company: v.company.name,
                    title: v.title,
                    phone: phone.phone,
                  );
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 19),
                label: Text(tr(locale, 'jobs.saveContact')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onWrite() async {
    final v = _v;
    if (v == null || _busy != null) return;
    if (v.threadId != null) {
      context.push('/jobs/chat/${v.threadId}');
      return;
    }
    setState(() => _busy = 'write');
    try {
      final thread = await ref.read(jobsApiProvider).openChat(v.id);
      if (!mounted) return;
      setState(() => _v = v.copyWith(threadId: thread.id));
      context.push('/jobs/chat/${thread.id}');
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _onFavorite(String locale) async {
    final v = _v;
    if (v == null || _busy != null) return;
    final next = !v.favorite;
    setState(() => _busy = 'fav');
    try {
      await ref.read(jobsApiProvider).setFavorite(v.id, on: next);
      if (!mounted) return;
      setState(() => _v = v.copyWith(favorite: next));
      showPaykMessage(context, tr(locale, next ? 'jobs.favOn' : 'jobs.favOff'));
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _onShare(String locale) async {
    final v = _v;
    if (v == null) return;
    final refCode = ref.read(meProvider).asData?.value.member.referralCode;
    final url = vacancyShareUrl(v.id, refCode);
    final text =
        '${tr(locale, 'jobs.shareText', {'title': v.title, 'company': v.company.name})}\n$url';
    try {
      final res = await SharePlus.instance.share(
        ShareParams(text: text, title: tr(locale, 'jobs.shareTitle')),
      );
      if (res.status == ShareResultStatus.unavailable && mounted) {
        await Clipboard.setData(ClipboardData(text: text));
        if (mounted) showPaykMessage(context, tr(locale, 'jobs.shareCopied'));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) showPaykMessage(context, tr(locale, 'jobs.shareCopied'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final v = _v;

    if (v == null) {
      return Scaffold(
        backgroundColor: PaykColors.canvas,
        appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.title')),
        body: _error != null
            ? ErrorState(message: _error!, onRetry: _load)
            : const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    SkeletonBox(height: 180, radius: 18),
                    SizedBox(height: 14),
                    SkeletonBox(height: 220, radius: 18),
                  ],
                ),
              ),
      );
    }

    final place = [
      if (v.city != null && v.city!.isNotEmpty) v.city!,
      if (v.district != null && v.district!.isNotEmpty) v.district!,
      if (v.address != null && v.address!.isNotEmpty) v.address!,
    ].join(', ');
    final schedule = v.schedule != null
        ? tr(locale, 'jobs.schedule.${v.schedule}')
        : null;
    final scheduleVal = schedule != null
        ? [
            schedule,
            if (v.scheduleNote != null && v.scheduleNote!.isNotEmpty)
              v.scheduleNote!,
          ].join(' · ')
        : null;
    final age = (v.reqAgeMin != null && v.reqAgeMax != null)
        ? tr(locale, 'jobs.v.ageRange', {
            'from': '${v.reqAgeMin}',
            'to': '${v.reqAgeMax}',
          })
        : v.reqAgeMin != null
        ? tr(locale, 'jobs.v.ageFrom', {'n': '${v.reqAgeMin}'})
        : v.reqAgeMax != null
        ? tr(locale, 'jobs.v.ageTo', {'n': '${v.reqAgeMax}'})
        : null;

    final canAct = !v.closed;
    final showCall = canAct && v.hasPhone;
    final showWrite = canAct || v.threadId != null;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(
        context,
        title: tr(locale, 'jobs.title'),
        actions: [
          IconButton(
            tooltip: tr(locale, v.favorite ? 'jobs.unfav' : 'jobs.fav'),
            onPressed: _busy == 'fav' ? null : () => _onFavorite(locale),
            icon: Icon(
              v.favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: v.favorite ? PaykColors.danger : PaykColors.textPrimary,
            ),
          ),
          IconButton(
            tooltip: tr(locale, 'jobs.share'),
            onPressed: () => _onShare(locale),
            icon: const Icon(
              Icons.share_outlined,
              color: PaykColors.textPrimary,
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert_rounded,
              color: PaykColors.textPrimary,
            ),
            onSelected: (value) {
              if (value == 'complain') {
                showJobsComplaintSheet(
                  context,
                  locale: locale,
                  title: tr(locale, 'jobs.v.complainTitle'),
                  onSubmit: (reason) =>
                      ref.read(jobsApiProvider).complainVacancy(v.id, reason),
                );
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'complain',
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined, size: 18),
                    const SizedBox(width: 8),
                    Text(tr(locale, 'jobs.chat.complain')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            if (v.closed) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: PaykColors.amberSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  tr(locale, 'jobs.v.closed'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF7A4F12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Шапка вакансии
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v.title,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  JobSalaryText(
                    text: v.salaryText,
                    kind: v.salaryKind,
                    fontSize: 20,
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        context.push('/jobs/company/${v.company.storeId}'),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PaykColors.tile,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          CompanyLogo(logo: v.company.logo, size: 42),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        v.company.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: PaykColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (v.company.verified) ...[
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 16,
                                        color: PaykColors.primary,
                                      ),
                                    ],
                                  ],
                                ),
                                if (v.company.verified)
                                  Text(
                                    tr(locale, 'jobs.verified'),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: PaykColors.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: PaykColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 19,
                          color: PaykColors.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            place,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14.5,
                              color: PaykColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (v.lat != null && v.lng != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PaykColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 150,
                            width: double.infinity,
                            child: JobsMapView(
                              interactive: false,
                              points: [
                                JobsMapPoint(
                                  id: v.id,
                                  lat: v.lat!,
                                  lng: v.lng!,
                                  title: v.title,
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            onTap: () => launchExternalUrl(
                              googleMapsUrl(v.lat!, v.lng!),
                            ),
                            child: Container(
                              height: 44,
                              decoration: const BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: PaykColors.border),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 16,
                                    color: PaykColors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    tr(locale, 'jobs.v.openMap'),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: PaykColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),
            // Условия
            _SectionCard(
              title: tr(locale, 'jobs.v.conditions'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailRows(
                    rows: [
                      (tr(locale, 'jobs.v.schedule'), scheduleVal),
                      (tr(locale, 'jobs.v.hours'), v.hoursText),
                      (tr(locale, 'jobs.v.employment'), v.employment),
                    ],
                  ),
                  if (v.perks.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in v.perks)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: PaykColors.incomeSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tr(locale, 'jobs.perk.$p'),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PaykColors.success,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (v.places > 1) ...[
                    const SizedBox(height: 8),
                    Text(
                      tr(locale, 'jobs.v.places', {'n': '${v.places}'}),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        color: PaykColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (v.duties.isNotEmpty) ...[
              const SizedBox(height: 14),
              _SectionCard(
                title: tr(locale, 'jobs.v.duties'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final d in v.duties)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '•  ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: PaykColors.primary,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                d,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14.5,
                                  height: 1.4,
                                  color: PaykColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            _SectionCard(
              title: tr(locale, 'jobs.v.requirements'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DetailRows(
                    rows: [
                      (
                        tr(locale, 'jobs.v.experience'),
                        v.reqExperience != null
                            ? tr(locale, 'jobs.exp.${v.reqExperience}')
                            : null,
                      ),
                      (tr(locale, 'jobs.v.age'), age),
                      (
                        tr(locale, 'jobs.v.languages'),
                        v.reqLanguages.isNotEmpty
                            ? [
                                for (final l in v.reqLanguages)
                                  tr(locale, 'jobs.lang.$l'),
                              ].join(', ')
                            : null,
                      ),
                      (tr(locale, 'jobs.v.documents'), v.reqDocuments),
                    ],
                  ),
                  if (v.requirementsText.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      v.requirementsText,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14.5,
                        height: 1.45,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (v.fit.isNotEmpty) ...[
              const SizedBox(height: 14),
              FitBadge(
                rows: v.fit,
                locale: locale,
                onFillResume: () => context.push('/jobs/resume'),
              ),
            ],

            const SizedBox(height: 12),
            Center(
              child: TextButton.icon(
                onPressed: () =>
                    context.push('/jobs/company/${v.company.storeId}'),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                label: Text(
                  tr(locale, 'jobs.v.companyAll'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: (showCall || showWrite || canAct)
          ? Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: PaykColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: [
                      if (showCall) ...[
                        SizedBox(
                          width: 82,
                          height: 54,
                          child: OutlinedButton(
                            onPressed: _busy == 'call'
                                ? null
                                : () => _onCall(locale),
                            onLongPress: _busy == 'call'
                                ? null
                                : () => _onCallLongPress(locale),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              side: const BorderSide(color: PaykColors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _busy == 'call'
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.phone_outlined,
                                        size: 19,
                                        color: PaykColors.textPrimary,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tr(locale, 'jobs.call'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: PaykColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (showWrite) ...[
                        SizedBox(
                          width: 82,
                          height: 54,
                          child: FilledButton.tonal(
                            onPressed: _busy == 'write' ? null : _onWrite,
                            style: FilledButton.styleFrom(
                              backgroundColor: PaykColors.brandSoft,
                              foregroundColor: PaykColors.primary,
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _busy == 'write'
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 19,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tr(locale, 'jobs.write'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (canAct)
                        Expanded(
                          child: SizedBox(
                            height: 54,
                            child: v.applied
                                ? OutlinedButton(
                                    onPressed: () =>
                                        context.push('/jobs/applications'),
                                    style: OutlinedButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: Text(
                                      tr(locale, 'jobs.appliedStatus', {
                                        'status': tr(
                                          locale,
                                          'jobs.st.${v.applicationStatus ?? 'sent'}',
                                        ),
                                      }),
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  )
                                : FilledButton(
                                    onPressed: () async {
                                      await context.push('/jobs/apply/${v.id}');
                                      if (mounted) _load();
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: PaykColors.primary,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: Text(
                                      tr(locale, 'jobs.apply'),
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child, this.title});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PaykColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
          ],
          child,
        ],
      ),
    );
  }
}

class _DetailRows extends StatelessWidget {
  const _DetailRows({required this.rows});

  final List<(String, String?)> rows;

  @override
  Widget build(BuildContext context) {
    final visible = [
      for (final r in rows)
        if (r.$2 != null && r.$2!.trim().isNotEmpty) r,
    ];
    if (visible.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 128,
                child: Text(
                  visible[i].$1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaykColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  visible[i].$2!,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: PaykColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

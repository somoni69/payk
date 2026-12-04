import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// «Мои отклики»: статусы, подтверждение собеседования, отзыв и повторный отклик.
class JobsApplicationsScreen extends ConsumerStatefulWidget {
  const JobsApplicationsScreen({super.key});

  @override
  ConsumerState<JobsApplicationsScreen> createState() =>
      _JobsApplicationsScreenState();
}

class _JobsApplicationsScreenState
    extends ConsumerState<JobsApplicationsScreen>
    with WidgetsBindingObserver {
  List<JobApplication>? _items;
  String? _error;
  int? _busyId;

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
      final items = await ref.read(jobsApiProvider).applications();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  Future<void> _confirmInterview(JobApplication app, String locale) async {
    setState(() => _busyId = app.id);
    try {
      await ref.read(jobsApiProvider).confirmInterview(app.id);
      if (!mounted) return;
      showPaykMessage(context, tr(locale, 'jobs.app.confirmedToast'));
      await _load();
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      await _load();
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _withdraw(JobApplication app, String locale) async {
    final ok = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: tr(locale, 'jobs.app.withdrawTitle'),
      text: tr(locale, 'jobs.app.withdrawText'),
      confirmLabel: tr(locale, 'jobs.app.withdraw'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busyId = app.id);
    try {
      await ref.read(jobsApiProvider).withdraw(app.id);
      if (!mounted) return;
      showPaykMessage(context, tr(locale, 'jobs.app.withdrawn'));
      await _load();
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  (Color bg, Color fg) _statusColors(String status) => switch (status) {
    'viewed' => (PaykColors.brandSoft, PaykColors.primary),
    'invited' => (PaykColors.primary, Colors.white),
    'rejected' => (PaykColors.expenseSoft, PaykColors.danger),
    'hired' => (PaykColors.incomeSoft, PaykColors.success),
    'withdrawn' || 'closed' => (PaykColors.tile, PaykColors.textMuted),
    _ => (PaykColors.tile, PaykColors.textSecondary),
  };

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(
        context,
        title: tr(locale, 'jobs.myApplications'),
      ),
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
                  SkeletonBox(height: 150, radius: 18),
                  SizedBox(height: 12),
                  SkeletonBox(height: 150, radius: 18),
                ],
              )
            else if (_items!.isEmpty)
              EmptyState(
                icon: Icons.send_outlined,
                title: tr(locale, 'jobs.app.empty'),
                body: tr(locale, 'jobs.app.emptyText'),
                actionLabel: tr(locale, 'jobs.all'),
                onAction: () => context.push('/jobs/list'),
              )
            else
              for (var i = 0; i < _items!.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                _buildCard(_items![i], locale),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildCard(JobApplication app, String locale) {
    final colors = _statusColors(app.status);
    final createdDate = DateTime.tryParse(app.createdAt);
    final dateText = createdDate != null ? formatShortDate(createdDate) : '';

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
          InkWell(
            onTap: () => context.push('/jobs/${app.vacancyId}'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CompanyLogo(logo: app.company.logo, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.title,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PaykColors.textPrimary,
                        ),
                      ),
                      Text(
                        app.company.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          color: PaykColors.textSecondary,
                        ),
                      ),
                      if (app.salaryText.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        JobSalaryText(text: app.salaryText, fontSize: 14.5),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.$1,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  tr(locale, 'jobs.st.${app.status}'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.$2,
                  ),
                ),
              ),
              if (dateText.isNotEmpty)
                Text(
                  tr(locale, 'jobs.app.sentAt', {'date': dateText}),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    color: PaykColors.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),

          if (app.status == 'invited' && app.interview != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PaykColors.brandSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.event_available_rounded,
                        size: 20,
                        color: PaykColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(locale, 'jobs.app.interview', {
                            'date': app.interview!.date,
                            'time': app.interview!.time,
                          }),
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
                  if (app.interview!.address != null &&
                      app.interview!.address!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: PaykColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            app.interview!.address!,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13.5,
                              color: PaykColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (app.interview!.confirmed)
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: PaykColors.success,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          tr(locale, 'jobs.app.confirmed'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.success,
                          ),
                        ),
                      ],
                    )
                  else
                    FilledButton(
                      onPressed: _busyId == app.id
                          ? null
                          : () => _confirmInterview(app, locale),
                      style: FilledButton.styleFrom(
                        backgroundColor: PaykColors.primary,
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _busyId == app.id
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(tr(locale, 'jobs.app.confirm')),
                    ),
                ],
              ),
            ),
          ],

          if (app.status == 'rejected') ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PaykColors.tile,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                (app.rejectText != null && app.rejectText!.trim().isNotEmpty)
                    ? app.rejectText!
                    : tr(locale, 'jobs.app.rejectedText'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  height: 1.4,
                  color: PaykColors.textSecondary,
                ),
              ),
            ),
          ],

          if (app.status == 'hired') ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PaykColors.incomeSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                tr(locale, 'jobs.app.hiredText'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.success,
                ),
              ),
            ),
          ],

          if (app.canWithdraw || app.canReapply) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (app.canWithdraw)
                  OutlinedButton(
                    onPressed: _busyId == app.id
                        ? null
                        : () => _withdraw(app, locale),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: PaykColors.danger,
                      side: const BorderSide(color: PaykColors.danger),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.app.withdraw')),
                  ),
                if (app.canReapply)
                  FilledButton.tonal(
                    onPressed: () async {
                      await context.push('/jobs/apply/${app.vacancyId}');
                      if (mounted) _load();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: PaykColors.brandSoft,
                      foregroundColor: PaykColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.app.reapply')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

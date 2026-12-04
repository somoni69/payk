import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/job_ref_storage.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import '../../data/providers.dart';
import 'widgets/jobs_widgets.dart';

/// Превью вакансии по ссылке «Поделиться» (`/v/{id}?r={code}`) без входа и без телефона компании.
/// Сохраняет `r` на 30 дней; если пользователь уже вошёл — сразу открывает полную карточку.
class VacancyPreviewScreen extends ConsumerStatefulWidget {
  const VacancyPreviewScreen({
    super.key,
    required this.vacancyId,
    this.referralCode,
  });

  final int vacancyId;
  final String? referralCode;

  @override
  ConsumerState<VacancyPreviewScreen> createState() =>
      _VacancyPreviewScreenState();
}

class _VacancyPreviewScreenState extends ConsumerState<VacancyPreviewScreen> {
  JobVacancy? _v;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final code = normalizeReferralCode(widget.referralCode);
    await JobRefStorage.save(widget.vacancyId, code ?? '');
    if (code != null) {
      await ref.read(referralServiceProvider).captureCode(code);
    }
    if (!mounted) return;
    final session = ref.read(sessionProvider);
    if (session.loggedIn) {
      if (code != null) {
        ref.read(jobsApiProvider).sendRef(widget.vacancyId, code).catchError((_) {});
      }
      await JobRefStorage.clear();
      if (mounted) context.go('/jobs/${widget.vacancyId}');
      return;
    }
    await _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final v = await ref.read(jobsApiProvider).share(widget.vacancyId);
      if (!mounted) return;
      setState(() => _v = v);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final v = _v;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(
        context,
        title: tr(locale, 'jobs.title'),
        onBack: () => context.go('/auth/phone'),
      ),
      body: _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : v == null
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  SkeletonBox(height: 190, radius: 18),
                  SizedBox(height: 14),
                  SkeletonBox(height: 120, radius: 18),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                if (v.closed)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: PaykColors.border),
                    ),
                    child: Column(
                      children: [
                        Text(
                          v.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr(locale, 'jobs.preview.closed'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14.5,
                            color: PaykColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => context.go('/auth/phone'),
                            style: FilledButton.styleFrom(
                              backgroundColor: PaykColors.primary,
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(tr(locale, 'jobs.preview.more')),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: PaykColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CompanyLogo(logo: v.company.logo, size: 46),
                            const SizedBox(width: 12),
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
                                        color: PaykColors.primary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          v.title,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        JobSalaryText(
                          text: v.salaryText,
                          kind: v.salaryKind,
                          fontSize: 20,
                        ),
                      ],
                    ),
                  ),
                  if (v.duties.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PaykColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(locale, 'jobs.v.duties'),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final d in v.duties)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text('•  $d'),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (v.requirementsText.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PaykColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(locale, 'jobs.v.requirements'),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(v.requirementsText),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: PaykColors.tile,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          tr(locale, 'jobs.preview.text'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14.5,
                            height: 1.4,
                            color: PaykColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => context.go('/auth/phone'),
                          style: FilledButton.styleFrom(
                            backgroundColor: PaykColors.primary,
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(tr(locale, 'jobs.preview.login')),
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// Профиль компании-работодателя: логотип, статус проверенного партнёра, описание и открытые вакансии.
class JobCompanyScreen extends ConsumerStatefulWidget {
  const JobCompanyScreen({super.key, required this.storeId});

  final int storeId;

  @override
  ConsumerState<JobCompanyScreen> createState() => _JobCompanyScreenState();
}

class _JobCompanyScreenState extends ConsumerState<JobCompanyScreen> {
  JobCompany? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await ref.read(jobsApiProvider).company(widget.storeId);
      if (!mounted) return;
      setState(() => _data = data);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final data = _data;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(
        context,
        title: data?.company.name ?? tr(locale, 'jobs.title'),
      ),
      body: data == null
          ? (_error != null
                ? ErrorState(message: _error!, onRetry: _load)
                : const Padding(
                    padding: EdgeInsets.all(16),
                    child: SkeletonBox(height: 180, radius: 18),
                  ))
          : RefreshIndicator(
              color: PaykColors.primary,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                children: [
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
                            CompanyLogo(logo: data.company.logo, size: 60),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    data.company.name,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: PaykColors.textPrimary,
                                    ),
                                  ),
                                  if (data.company.verified) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.verified_rounded,
                                          size: 15,
                                          color: PaykColors.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            tr(locale, 'jobs.verified'),
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: PaykColors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  if (data.company.city != null &&
                                      data.company.city!.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.location_on_outlined,
                                          size: 14,
                                          color: PaykColors.textSecondary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          data.company.city!,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 13,
                                            color: PaykColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (data.company.about.trim().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            data.company.about,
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
                  const SizedBox(height: 20),
                  Text(
                    tr(locale, 'jobs.company.vacancies'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (data.vacancies.isEmpty)
                    EmptyState(
                      icon: Icons.work_outline_rounded,
                      title: tr(locale, 'jobs.company.empty'),
                      body: '',
                    )
                  else
                    for (var i = 0; i < data.vacancies.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      JobCard(
                        item: data.vacancies[i],
                        locale: locale,
                        onTap: () =>
                            context.push('/jobs/${data.vacancies[i].id}'),
                      ),
                    ],
                ],
              ),
            ),
    );
  }
}

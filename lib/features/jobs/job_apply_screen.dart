import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../profile/profile_screen.dart';
import 'widgets/jobs_widgets.dart';

/// Отклик на вакансию: проверка даты рождения и 18+, выбор файлов/видео,
/// сопроводительное письмо и обязательное согласие на передачу данных работодателю.
class JobApplyScreen extends ConsumerStatefulWidget {
  const JobApplyScreen({super.key, required this.vacancyId});

  final int vacancyId;

  @override
  ConsumerState<JobApplyScreen> createState() => _JobApplyScreenState();
}

class _JobApplyScreenState extends ConsumerState<JobApplyScreen> {
  static const _minAge = 18;
  static const _maxFiles = 4;
  static const _liveStatuses = {'sent', 'viewed', 'invited', 'hired'};

  final _coverCtrl = TextEditingController();
  JobVacancy? _vacancy;
  JobResume? _resume;
  String? _error;
  List<int> _selectedFileIds = [];
  var _withVideo = true;
  var _consent = false;
  var _busy = false;
  var _sent = false;
  var _duplicateError = false;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _coverCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final api = ref.read(jobsApiProvider);
      final results = await Future.wait([
        api.vacancy(widget.vacancyId),
        api.resume(),
      ]);
      if (!mounted) return;
      final v = results[0] as JobVacancy;
      final r = results[1] as JobResume;
      setState(() {
        _vacancy = v;
        _resume = r;
        _selectedFileIds = [
          for (final f in r.files.take(_maxFiles)) f.id,
        ];
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  Future<void> _editBirthDate() async {
    final member = ref.read(meProvider).asData?.value.member;
    if (member != null) {
      await showEditProfileSheet(context, ref, member);
      if (mounted) {
        ref.invalidate(meProvider);
        try {
          await ref.read(meProvider.future);
        } catch (_) {}
        await _load();
      }
    } else {
      await context.push('/profile/details');
      if (mounted) {
        ref.invalidate(meProvider);
        await _load();
      }
    }
  }

  Future<void> _openChat() async {
    final v = _vacancy;
    if (v == null) return;
    if (v.threadId != null) {
      context.push('/jobs/chat/${v.threadId}');
      return;
    }
    try {
      final thread = await ref.read(jobsApiProvider).openChat(v.id);
      if (mounted) context.push('/jobs/chat/${thread.id}');
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    }
  }

  Future<void> _submit(String locale) async {
    final v = _vacancy;
    if (v == null || !_consent || _busy) return;
    setState(() {
      _busy = true;
      _sendError = null;
      _duplicateError = false;
    });
    try {
      await ref.read(jobsApiProvider).apply(
        v.id,
        ApplyIn(
          fileIds: _selectedFileIds,
          withVideo: _resume?.video != null && _withVideo,
          cover: _coverCtrl.text.trim().isEmpty ? null : _coverCtrl.text.trim(),
          consent: true,
          consentVersion: jobsConsentVersion,
        ),
      );
      if (!mounted) return;
      setState(() => _sent = true);
    } on ApiException catch (err) {
      if (!mounted) return;
      if (err.code == 'birth_date') {
        await _editBirthDate();
      } else if (err.code == 'age') {
        setState(() => _sendError = tr(locale, 'jobs.err.age'));
      } else if (err.code == 'duplicate' || err.status == 409) {
        setState(() {
          _duplicateError = true;
          _sendError = errorText(err);
        });
      } else {
        setState(() => _sendError = errorText(err));
      }
    } catch (err) {
      if (!mounted) return;
      setState(() => _sendError = errorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final me = ref.watch(meProvider).asData?.value;
    final v = _vacancy;
    final r = _resume;

    if (v == null || r == null) {
      return Scaffold(
        backgroundColor: PaykColors.canvas,
        appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.apply')),
        body: _error != null
            ? ErrorState(message: _error!, onRetry: _load)
            : const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    SkeletonBox(height: 96, radius: 18),
                    SizedBox(height: 14),
                    SkeletonBox(height: 220, radius: 18),
                  ],
                ),
              ),
      );
    }

    final company = v.company.name;

    if (_sent) {
      return Scaffold(
        backgroundColor: PaykColors.canvas,
        appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.apply')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 78,
                  height: 78,
                  decoration: const BoxDecoration(
                    color: PaykColors.incomeSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    size: 46,
                    color: PaykColors.success,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  tr(locale, 'jobs.a.sent', {'company': company}),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: PaykColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(locale, 'jobs.a.sentText'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    height: 1.4,
                    color: PaykColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => context.go('/jobs/applications'),
                    style: FilledButton.styleFrom(
                      backgroundColor: PaykColors.primary,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.myApplications')),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => context.go('/jobs'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.a.more')),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final birth = me?.member.birthDate ?? r.birthDate;
    final age = ageInYears(birth);
    final already = v.applied &&
        v.applicationStatus != null &&
        _liveStatuses.contains(v.applicationStatus);
    final filled = r.isFilled;
    final empty = !filled && _selectedFileIds.isEmpty;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.apply')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: PaykColors.border),
            ),
            child: Row(
              children: [
                CompanyLogo(logo: v.company.logo, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: PaykColors.textPrimary,
                        ),
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              company,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13.5,
                                color: PaykColors.textSecondary,
                              ),
                            ),
                          ),
                          if (v.company.verified) ...[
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
                      JobSalaryText(
                        text: v.salaryText,
                        kind: v.salaryKind,
                        fontSize: 15,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (v.closed)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PaykColors.tile,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                tr(locale, 'jobs.v.closed'),
                textAlign: TextAlign.center,
              ),
            )
          else if (already)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PaykColors.tile,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    tr(locale, 'jobs.a.already'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 14.5),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => context.push('/jobs/applications'),
                        child: Text(tr(locale, 'jobs.myApplications')),
                      ),
                      TextButton(
                        onPressed: _openChat,
                        child: Text(tr(locale, 'jobs.writeChat')),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else if (birth == null || birth.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PaykColors.brandSoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: PaykColors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.cake_outlined,
                        color: PaykColors.primary,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(locale, 'jobs.a.birthTitle'),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: PaykColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr(locale, 'jobs.a.birthText'),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13.5,
                                height: 1.4,
                                color: PaykColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _editBirthDate,
                    style: FilledButton.styleFrom(
                      backgroundColor: PaykColors.primary,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(tr(locale, 'jobs.a.birthButton')),
                  ),
                ],
              ),
            )
          else if (age != null && age < _minAge)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PaykColors.expenseSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                tr(locale, 'jobs.err.age'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.danger,
                ),
              ),
            )
          else ...[
            Text(
              tr(locale, 'jobs.a.what'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: PaykColors.border),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.assignment_outlined,
                          size: 20,
                          color: PaykColors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(locale, 'jobs.a.form'),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                filled
                                    ? (r.position ??
                                          tr(locale, 'jobs.a.formFilled'))
                                    : tr(locale, 'jobs.a.formEmpty'),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12.5,
                                  color: PaykColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            await context.push('/jobs/resume');
                            if (mounted) _load();
                          },
                          child: Text(
                            tr(locale, filled ? 'jobs.a.edit' : 'jobs.a.fill'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final f in r.files) ...[
                    const Divider(height: 1, color: PaykColors.border),
                    CheckboxListTile(
                      value: _selectedFileIds.contains(f.id),
                      secondary: const Icon(
                        Icons.attach_file_rounded,
                        size: 20,
                        color: PaykColors.textMuted,
                      ),
                      title: Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14.5,
                        ),
                      ),
                      onChanged: (on) {
                        setState(() {
                          if (on == true) {
                            if (!_selectedFileIds.contains(f.id) &&
                                _selectedFileIds.length < _maxFiles) {
                              _selectedFileIds.add(f.id);
                            }
                          } else {
                            _selectedFileIds.remove(f.id);
                          }
                        });
                      },
                    ),
                  ],
                  if (r.video != null) ...[
                    const Divider(height: 1, color: PaykColors.border),
                    CheckboxListTile(
                      value: _withVideo,
                      secondary: const Icon(
                        Icons.videocam_outlined,
                        size: 20,
                        color: PaykColors.textMuted,
                      ),
                      title: Text(
                        tr(locale, 'jobs.video.title'),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14.5,
                        ),
                      ),
                      onChanged: (on) =>
                          setState(() => _withVideo = on == true),
                    ),
                  ],
                ],
              ),
            ),

            if (empty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PaykColors.expenseSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(locale, 'jobs.a.empty'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: PaykColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () async {
                              await context.push('/jobs/resume/quick');
                              if (mounted) _load();
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: PaykColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              tr(locale, 'jobs.quick.title'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              await context.push('/jobs/resume');
                              if (mounted) _load();
                            },
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              tr(locale, 'jobs.myResume'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),
            TextField(
              controller: _coverCtrl,
              maxLines: 4,
              maxLength: 1000,
              decoration: InputDecoration(
                labelText: tr(locale, 'jobs.a.cover'),
                hintText: tr(locale, 'jobs.a.coverPh'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: PaykColors.tile,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: CheckboxListTile(
                value: _consent,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  tr(locale, 'jobs.consent', {'company': company}),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    height: 1.4,
                    color: PaykColors.textPrimary,
                  ),
                ),
                onChanged: (on) => setState(() => _consent = on == true),
              ),
            ),
            if (_sendError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PaykColors.expenseSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _sendError!,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: PaykColors.danger,
                      ),
                    ),
                    if (_duplicateError) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: _openChat,
                        child: Text(tr(locale, 'jobs.writeChat')),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: (_busy || !_consent || empty)
                  ? null
                  : () => _submit(locale),
              style: FilledButton.styleFrom(
                backgroundColor: PaykColors.primary,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      tr(locale, 'jobs.a.send'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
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

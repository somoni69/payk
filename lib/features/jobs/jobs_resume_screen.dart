import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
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
import 'widgets/jobs_video_picker.dart';
import 'widgets/jobs_widgets.dart';

/// «Моё резюме»: анкета, файлы (до 3), фото, видео-визитка, «Резюме за 2 минуты» и ИИ-помощник.
class JobsResumeScreen extends ConsumerStatefulWidget {
  const JobsResumeScreen({super.key});

  @override
  ConsumerState<JobsResumeScreen> createState() => _JobsResumeScreenState();
}

class _JobsResumeScreenState extends ConsumerState<JobsResumeScreen> {
  static const _maxFiles = 3;
  static const _maxFileBytes = 10 * 1024 * 1024;
  static const _allowedExts = [
    'pdf',
    'doc',
    'docx',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
  ];

  final _imagePicker = ImagePicker();
  final _positionCtrl = TextEditingController();
  final _salaryCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _aboutCtrl = TextEditingController();

  JobResume? _resume;
  String? _error;
  String? _formError;
  List<String> _languages = [];
  List<ResumeExperience> _experience = [];
  List<ResumeEducation> _education = [];
  var _saving = false;
  var _deleting = false;
  String? _uploading; // 'file' | 'photo'

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _positionCtrl.dispose();
    _salaryCtrl.dispose();
    _cityCtrl.dispose();
    _aboutCtrl.dispose();
    super.dispose();
  }

  void _fill(JobResume r) {
    _resume = r;
    _positionCtrl.text = r.position ?? '';
    _salaryCtrl.text = r.salary != null ? '${r.salary}' : '';
    _cityCtrl.text = r.city ?? '';
    _aboutCtrl.text = r.about;
    _languages = List<String>.from(r.languages);
    _experience = List<ResumeExperience>.from(r.experience);
    _education = List<ResumeEducation>.from(r.education);
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await ref.read(jobsApiProvider).resume();
      if (!mounted) return;
      setState(() => _fill(r));
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  Future<void> _refreshFiles() async {
    try {
      final fresh = await ref.read(jobsApiProvider).resume();
      if (!mounted) return;
      setState(() {
        _resume = _resume?.copyWith(
          exists: fresh.exists,
          files: fresh.files,
          photo: fresh.photo,
          clearPhoto: fresh.photo == null,
          video: fresh.video,
          clearVideo: fresh.video == null,
        ) ??
            fresh;
      });
    } catch (_) {}
  }

  ResumeIn? _buildBody(String locale) {
    final exp = <ResumeExperience>[];
    for (final e in _experience) {
      final item = e.copyWith(
        company: e.company.trim(),
        position: e.position.trim(),
        description: e.description.trim(),
        from: e.from?.trim(),
        to: e.current ? null : e.to?.trim(),
        clearTo: e.current,
      );
      final any = item.company.isNotEmpty ||
          item.position.isNotEmpty ||
          item.description.isNotEmpty ||
          (item.from != null && item.from!.isNotEmpty) ||
          (item.to != null && item.to!.isNotEmpty);
      if (!any) continue;
      if (item.company.isEmpty) {
        setState(() => _formError = tr(locale, 'jobs.r.needCompany'));
        return null;
      }
      exp.add(item);
    }

    final edu = <ResumeEducation>[];
    for (final e in _education) {
      final item = e.copyWith(
        place: e.place.trim(),
        specialty: e.specialty.trim(),
      );
      final any =
          item.place.isNotEmpty || item.specialty.isNotEmpty || item.year != null;
      if (!any) continue;
      if (item.place.isEmpty) {
        setState(() => _formError = tr(locale, 'jobs.r.needPlace'));
        return null;
      }
      edu.add(item);
    }

    final digits = _salaryCtrl.text.replaceAll(RegExp(r'\D'), '');
    final parsedSalary = digits.isEmpty ? null : int.tryParse(digits);
    return ResumeIn(
      position:
          _positionCtrl.text.trim().isEmpty ? null : _positionCtrl.text.trim(),
      salary: parsedSalary?.clamp(0, 10000000),
      city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
      about: _aboutCtrl.text.trim(),
      experience: exp,
      education: edu,
      languages: _languages,
    );
  }

  Future<void> _save(String locale) async {
    setState(() => _formError = null);
    final body = _buildBody(locale);
    if (body == null) return;
    setState(() => _saving = true);
    try {
      final saved = await ref.read(jobsApiProvider).saveResume(body);
      if (!mounted) return;
      setState(() => _fill(saved));
      showPaykMessage(context, tr(locale, 'jobs.r.saved'));
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  QuickResumeIn? _buildAiInput(String locale) {
    final p = _positionCtrl.text.trim();
    if (p.isEmpty) return null;
    final expLines = <String>[];
    for (final e in _experience) {
      final range = [
        if (e.from != null && e.from!.isNotEmpty) e.from!,
        if (e.current)
          tr(locale, 'jobs.r.now')
        else if (e.to != null && e.to!.isNotEmpty)
          e.to!,
      ].join('–');
      final parts = [
        if (e.position.trim().isNotEmpty) e.position.trim(),
        if (e.company.trim().isNotEmpty) e.company.trim(),
        if (range.isNotEmpty) range,
      ].join(', ');
      if (parts.isNotEmpty) expLines.add(parts);
      if (expLines.length >= 10) break;
    }
    final about = _aboutCtrl.text.trim();
    return QuickResumeIn(
      position: p,
      city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
      experience: expLines,
      languages: _languages,
      about: about.length > 1000 ? about.substring(0, 1000) : about,
    );
  }

  void _applyAiResult(ResumeAiOut out) {
    setState(() {
      if (out.about.isNotEmpty) {
        _aboutCtrl.text =
            out.about.length > 2000 ? out.about.substring(0, 2000) : out.about;
      }
      for (var i = 0; i < _experience.length && i < out.experience.length; i++) {
        if (_experience[i].description.trim().isEmpty &&
            out.experience[i].trim().isNotEmpty) {
          _experience[i] = _experience[i].copyWith(
            description: out.experience[i].trim(),
          );
        }
      }
    });
  }

  Future<void> _pickFile(String locale) async {
    if (_uploading != null) return;
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _allowedExts,
      );
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
      return;
    }
    if (picked == null || picked.path == null || !mounted) return;
    final file = File(picked.path!);
    final size = await file.length();
    if (!mounted) return;
    if (size > _maxFileBytes) {
      showPaykMessage(context, tr(locale, 'jobs.r.fileTooBig'));
      return;
    }
    setState(() => _uploading = 'file');
    try {
      await ref.read(jobsApiProvider).uploadResumeFile(
        picked.path!,
        kind: 'resume_file',
        filename: picked.name,
      );
      await _refreshFiles();
      if (mounted) showPaykMessage(context, tr(locale, 'jobs.r.fileAdded'));
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _pickPhoto(String locale) async {
    if (_uploading != null) return;
    XFile? picked;
    try {
      picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
      );
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
      return;
    }
    if (picked == null || !mounted) return;
    final size = await File(picked.path).length();
    if (!mounted) return;
    if (size > _maxFileBytes) {
      showPaykMessage(context, tr(locale, 'jobs.r.fileTooBig'));
      return;
    }
    setState(() => _uploading = 'photo');
    try {
      await ref.read(jobsApiProvider).uploadResumeFile(
        picked.path,
        kind: 'photo',
        filename: picked.name.isNotEmpty ? picked.name : 'photo.jpg',
      );
      await _refreshFiles();
      if (mounted) showPaykMessage(context, tr(locale, 'jobs.r.photoSaved'));
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _removeFile(JobFileRow file, String locale) async {
    final ok = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: file.kind == 'photo'
          ? tr(locale, 'jobs.r.photoRemoveTitle')
          : tr(locale, 'jobs.r.removeFileTitle'),
      text: file.kind == 'photo' ? null : file.name,
      confirmLabel: tr(locale, 'jobs.r.remove'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(jobsApiProvider).deleteResumeFile(file.id);
      await _refreshFiles();
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    }
  }

  Future<void> _deleteAll(String locale) async {
    final ok = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: tr(locale, 'jobs.r.deleteTitle'),
      text: tr(locale, 'jobs.r.deleteText'),
      confirmLabel: tr(locale, 'jobs.r.delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref.read(jobsApiProvider).deleteResume();
      if (!mounted) return;
      showPaykMessage(context, tr(locale, 'jobs.r.deleted'));
      context.pop();
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _editProfile() async {
    final member = ref.read(meProvider).asData?.value.member;
    if (member != null) {
      await showEditProfileSheet(context, ref, member);
      if (mounted) {
        ref.invalidate(meProvider);
        await _load();
      }
    } else {
      await context.push('/profile/details');
      if (mounted) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final resume = _resume;

    if (resume == null) {
      return Scaffold(
        backgroundColor: PaykColors.canvas,
        appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.myResume')),
        body: _error != null
            ? ErrorState(message: _error!, onRetry: _load)
            : const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    SkeletonBox(height: 110, radius: 18),
                    SizedBox(height: 14),
                    SkeletonBox(height: 200, radius: 18),
                  ],
                ),
              ),
      );
    }

    final ownFiles =
        resume.files.where((f) => f.kind == 'resume_file').length;
    final birthDate = resume.birthDate != null
        ? DateTime.tryParse('${resume.birthDate}T12:00:00Z')
        : null;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.myResume')),
      body: RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            // Данные из профиля (не редактируются здесь)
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
                      Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          color: PaykColors.brandSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          color: PaykColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              resume.name,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: PaykColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${formatJobPhone(resume.phone)}'
                              '${birthDate != null ? ' · ${formatShortDate(birthDate)}' : ''}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13.5,
                                color: PaykColors.textSecondary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        tr(
                          locale,
                          resume.birthDate != null
                              ? 'jobs.r.fromProfile'
                              : 'jobs.r.noBirth',
                        ),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          color: PaykColors.textMuted,
                        ),
                      ),
                      GestureDetector(
                        onTap: _editProfile,
                        child: Text(
                          tr(locale, 'jobs.r.toProfile'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: PaykColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),
            // Баннер «Резюме за 2 минуты»
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () async {
                await context.push('/jobs/resume/quick');
                if (mounted) _load();
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: PaykColors.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      size: 28,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(locale, 'jobs.quick.title'),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr(locale, 'jobs.quick.cta'),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 22),
            // Файлы резюме
            Text(
              tr(locale, 'jobs.r.files'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(locale, 'jobs.r.filesHint'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: PaykColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            if (resume.files.isNotEmpty) ...[
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: PaykColors.border),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < resume.files.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: PaykColors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: PaykColors.tile,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.attach_file_rounded,
                                size: 20,
                                color: PaykColors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    resume.files[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: PaykColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    resume.files[i].kind == 'generated_pdf'
                                        ? tr(locale, 'jobs.r.generated')
                                        : formatFileSize(resume.files[i].size),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      color: PaykColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: tr(locale, 'jobs.r.open'),
                              onPressed: () => launchExternalUrl(
                                jobFileUrl(resume.files[i].url),
                              ),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 20,
                                color: PaykColors.primary,
                              ),
                            ),
                            IconButton(
                              tooltip: tr(locale, 'jobs.r.removeFile'),
                              onPressed: () =>
                                  _removeFile(resume.files[i], locale),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: PaykColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (ownFiles < _maxFiles)
              OutlinedButton.icon(
                onPressed: _uploading == 'file' ? null : () => _pickFile(locale),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _uploading == 'file'
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.attach_file_rounded, size: 18),
                label: Text(
                  tr(locale, 'jobs.r.addFile', {'n': '${_maxFiles - ownFiles}'}),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PaykColors.tile,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  tr(locale, 'jobs.r.filesFull'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: PaykColors.textSecondary,
                  ),
                ),
              ),

            const SizedBox(height: 22),
            // Фото
            Text(
              tr(locale, 'jobs.r.photo'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: PaykColors.tile,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: PaykColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: resume.photo != null
                      ? Image.network(
                          jobFileUrl(resume.photo!.url),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.person_outline_rounded,
                            size: 36,
                            color: PaykColors.textMuted,
                          ),
                        )
                      : const Icon(
                          Icons.person_outline_rounded,
                          size: 36,
                          color: PaykColors.textMuted,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _uploading == 'photo'
                            ? null
                            : () => _pickPhoto(locale),
                        style: FilledButton.styleFrom(
                          backgroundColor: PaykColors.brandSoft,
                          foregroundColor: PaykColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: _uploading == 'photo'
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.add_a_photo_outlined, size: 18),
                        label: Text(
                          tr(
                            locale,
                            resume.photo != null
                                ? 'jobs.r.photoReplace'
                                : 'jobs.r.photoAdd',
                          ),
                        ),
                      ),
                      if (resume.photo != null)
                        TextButton(
                          onPressed: () => _removeFile(resume.photo!, locale),
                          style: TextButton.styleFrom(
                            foregroundColor: PaykColors.danger,
                          ),
                          child: Text(tr(locale, 'jobs.r.photoRemove')),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 22),
            // Видео-визитка
            Text(
              tr(locale, 'jobs.video.title'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            JobsVideoPicker(
              video: resume.video,
              locale: locale,
              onChanged: (video) {
                setState(() {
                  _resume = resume.copyWith(
                    video: video,
                    clearVideo: video == null,
                  );
                });
              },
            ),

            const SizedBox(height: 24),
            // Анкета
            Text(
              tr(locale, 'jobs.r.form'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _positionCtrl,
              maxLength: 128,
              decoration: InputDecoration(
                counterText: '',
                labelText: tr(locale, 'jobs.r.position'),
                hintText: tr(locale, 'jobs.r.positionPh'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _salaryCtrl,
              keyboardType: TextInputType.number,
              maxLength: 9,
              decoration: InputDecoration(
                counterText: '',
                labelText: tr(locale, 'jobs.r.salary'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _cityCtrl,
              maxLength: 64,
              decoration: InputDecoration(
                counterText: '',
                labelText: tr(locale, 'jobs.r.city'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              tr(locale, 'jobs.v.languages'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: PaykColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            LanguageChips(
              selected: _languages,
              locale: locale,
              onChanged: (next) => setState(() => _languages = next),
            ),

            const SizedBox(height: 18),
            // Опыт работы
            Text(
              tr(locale, 'jobs.r.experience'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: PaykColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _experience.length; i++) ...[
              _ExperienceCard(
                key: ValueKey('exp-$i-${_experience.length}'),
                index: i,
                value: _experience[i],
                locale: locale,
                onChanged: (v) => setState(() => _experience[i] = v),
                onRemove: () => setState(() => _experience.removeAt(i)),
              ),
              const SizedBox(height: 10),
            ],
            if (_experience.length < 20)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(
                    () => _experience.add(const ResumeExperience()),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr(locale, 'jobs.r.addJob')),
                ),
              ),

            const SizedBox(height: 14),
            // Образование
            Text(
              tr(locale, 'jobs.r.education'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: PaykColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _education.length; i++) ...[
              _EducationCard(
                key: ValueKey('edu-$i-${_education.length}'),
                index: i,
                value: _education[i],
                locale: locale,
                onChanged: (v) => setState(() => _education[i] = v),
                onRemove: () => setState(() => _education.removeAt(i)),
              ),
              const SizedBox(height: 10),
            ],
            if (_education.length < 10)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(
                    () => _education.add(const ResumeEducation()),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr(locale, 'jobs.r.addSchool')),
                ),
              ),

            const SizedBox(height: 14),
            TextField(
              controller: _aboutCtrl,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(
                labelText: tr(locale, 'jobs.r.about'),
                hintText: tr(locale, 'jobs.r.aboutPh'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            JobsAiHelpButton(
              locale: locale,
              consented: resume.aiConsent,
              buildInput: () => _buildAiInput(locale),
              onResult: _applyAiResult,
            ),
            if (_formError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PaykColors.expenseSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _formError!,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: PaykColors.danger,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : () => _save(locale),
              style: FilledButton.styleFrom(
                backgroundColor: PaykColors.primary,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      tr(locale, 'jobs.r.save'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            if (resume.exists) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _deleting ? null : () => _deleteAll(locale),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PaykColors.danger,
                  side: const BorderSide(color: PaykColors.danger),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(tr(locale, 'jobs.r.delete')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExperienceCard extends StatelessWidget {
  const _ExperienceCard({
    super.key,
    required this.index,
    required this.value,
    required this.locale,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final ResumeExperience value;
  final String locale;
  final ValueChanged<ResumeExperience> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PaykColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                tr(locale, 'jobs.r.job', {'n': '${index + 1}'}),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.textMuted,
                ),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
            ],
          ),
          TextFormField(
            initialValue: value.company,
            maxLength: 128,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.company'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) => onChanged(value.copyWith(company: v)),
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: value.position,
            maxLength: 128,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.jobPosition'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) => onChanged(value.copyWith(position: v)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: value.from ?? '',
                  maxLength: 7,
                  decoration: InputDecoration(
                    counterText: '',
                    labelText: tr(locale, 'jobs.r.from'),
                    hintText: '2023-05',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) => onChanged(
                    v.trim().isEmpty
                        ? value.copyWith(clearFrom: true)
                        : value.copyWith(from: v.trim()),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  initialValue: value.current ? '' : (value.to ?? ''),
                  enabled: !value.current,
                  maxLength: 7,
                  decoration: InputDecoration(
                    counterText: '',
                    labelText: tr(locale, 'jobs.r.to'),
                    hintText: '2025-11',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) => onChanged(
                    v.trim().isEmpty
                        ? value.copyWith(clearTo: true)
                        : value.copyWith(to: v.trim()),
                  ),
                ),
              ),
            ],
          ),
          CheckboxListTile(
            value: value.current,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              tr(locale, 'jobs.r.current'),
              style: const TextStyle(fontFamily: 'Inter', fontSize: 14),
            ),
            onChanged: (v) => onChanged(
              value.copyWith(current: v == true, clearTo: v == true),
            ),
          ),
          TextFormField(
            initialValue: value.description,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.duties'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) => onChanged(value.copyWith(description: v)),
          ),
        ],
        ),
      ),
    );
  }
}

class _EducationCard extends StatelessWidget {
  const _EducationCard({
    super.key,
    required this.index,
    required this.value,
    required this.locale,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final ResumeEducation value;
  final String locale;
  final ValueChanged<ResumeEducation> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PaykColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                tr(locale, 'jobs.r.school', {'n': '${index + 1}'}),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.textMuted,
                ),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
            ],
          ),
          TextFormField(
            initialValue: value.place,
            maxLength: 160,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.place'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) => onChanged(value.copyWith(place: v)),
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: value.specialty,
            maxLength: 160,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.specialty'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) => onChanged(value.copyWith(specialty: v)),
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: value.year != null ? '${value.year}' : '',
            keyboardType: TextInputType.number,
            maxLength: 4,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.year'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) {
              final digits = v.replaceAll(RegExp(r'\D'), '');
              final year = int.tryParse(digits);
              onChanged(
                year == null
                    ? value.copyWith(clearYear: true)
                    : value.copyWith(year: year),
              );
            },
          ),
        ],
        ),
      ),
    );
  }
}

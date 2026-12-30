import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// «Резюме за 2 минуты»: короткая анкета → сервер собирает PDF и кладёт в файлы резюме.
class JobsQuickResumeScreen extends ConsumerStatefulWidget {
  const JobsQuickResumeScreen({super.key});

  @override
  ConsumerState<JobsQuickResumeScreen> createState() =>
      _JobsQuickResumeScreenState();
}

class _JobsQuickResumeScreenState
    extends ConsumerState<JobsQuickResumeScreen> {
  static const _maxLines = 10;

  final _positionCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _linesCtrl = TextEditingController();
  final _aboutCtrl = TextEditingController();
  List<String> _languages = [];
  var _consented = false;
  var _busy = false;
  String? _positionError;

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    _positionCtrl.dispose();
    _cityCtrl.dispose();
    _linesCtrl.dispose();
    _aboutCtrl.dispose();
    super.dispose();
  }

  Future<void> _prefill() async {
    try {
      final r = await ref.read(jobsApiProvider).resume();
      if (!mounted) return;
      setState(() {
        if (_positionCtrl.text.isEmpty && r.position != null) {
          _positionCtrl.text = r.position!;
        }
        if (_cityCtrl.text.isEmpty && r.city != null) {
          _cityCtrl.text = r.city!;
        }
        if (_languages.isEmpty && r.languages.isNotEmpty) {
          _languages = List<String>.from(r.languages);
        }
        if (_aboutCtrl.text.isEmpty && r.about.isNotEmpty) {
          _aboutCtrl.text = r.about.length > 1000
              ? r.about.substring(0, 1000)
              : r.about;
        }
        // Прежний опыт не теряем: анкета сохраняет резюме заново.
        if (_linesCtrl.text.isEmpty) {
          final now = tr(ref.read(localeProvider), 'jobs.r.now');
          _linesCtrl.text = [
            for (final e in r.experience)
              [
                e.position,
                e.company,
                [
                  e.from ?? '',
                  e.current ? now : e.to ?? '',
                ].where((s) => s.isNotEmpty).join('–'),
              ].where((s) => s.isNotEmpty).join(', '),
          ].where((s) => s.isNotEmpty).take(_maxLines).join('\n');
        }
        _consented = r.aiConsent;
      });
    } catch (_) {}
  }

  QuickResumeIn? _buildInput() {
    final pos = _positionCtrl.text.trim();
    if (pos.isEmpty) return null;
    final exp = _linesCtrl.text
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(_maxLines)
        .toList();
    return QuickResumeIn(
      position: pos,
      city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
      experience: exp,
      languages: _languages,
      about: _aboutCtrl.text.trim(),
    );
  }

  Future<void> _submit(String locale) async {
    final body = _buildInput();
    if (body == null) {
      setState(() => _positionError = tr(locale, 'jobs.quick.needPosition'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(jobsApiProvider).quickResume(body);
      if (!mounted) return;
      showPaykMessage(context, tr(locale, 'jobs.quick.done'));
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/jobs/resume');
      }
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(context, title: tr(locale, 'jobs.quick.title')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PaykColors.brandSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 22,
                  color: PaykColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(locale, 'jobs.quick.intro'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      height: 1.4,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _positionCtrl,
            maxLength: 128,
            onChanged: (_) {
              if (_positionError != null) setState(() => _positionError = null);
            },
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.r.position'),
              hintText: tr(locale, 'jobs.r.positionPh'),
              errorText: _positionError,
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
          const SizedBox(height: 12),
          TextField(
            controller: _linesCtrl,
            maxLines: 4,
            maxLength: 2000,
            decoration: InputDecoration(
              counterText: '',
              labelText: tr(locale, 'jobs.quick.experience'),
              helperText: tr(locale, 'jobs.quick.experienceHint'),
              hintText: tr(locale, 'jobs.quick.experiencePh'),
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
          const SizedBox(height: 14),
          TextField(
            controller: _aboutCtrl,
            maxLines: 4,
            maxLength: 1000,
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
            consented: _consented,
            buildInput: _buildInput,
            onResult: (out) {
              if (out.about.isNotEmpty) {
                setState(() {
                  _aboutCtrl.text = out.about.length > 1000
                      ? out.about.substring(0, 1000)
                      : out.about;
                });
              }
            },
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : () => _submit(locale),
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
                    tr(locale, 'jobs.quick.submit'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../../core/i18n/strings.dart';
import '../../../core/theme/payk_colors.dart';
import '../../../core/widgets/message.dart';
import '../../../data/api/api_exception.dart';
import '../../../data/jobs/jobs_helpers.dart';
import '../../../data/jobs/jobs_models.dart';
import '../../../data/jobs/jobs_providers.dart';
import 'jobs_widgets.dart';

/// Видео-визитка до 60 секунд и 50 МБ: запись с камеры или выбор из галереи,
/// проверка длительности локально до загрузки и встроенный предпросмотр.
class JobsVideoPicker extends ConsumerStatefulWidget {
  const JobsVideoPicker({
    super.key,
    required this.video,
    required this.locale,
    required this.onChanged,
  });

  final JobFileRow? video;
  final String locale;
  final ValueChanged<JobFileRow?> onChanged;

  @override
  ConsumerState<JobsVideoPicker> createState() => _JobsVideoPickerState();
}

class _JobsVideoPickerState extends ConsumerState<JobsVideoPicker> {
  static const _maxSeconds = 60;
  static const _maxBytes = 50 * 1024 * 1024;

  final _picker = ImagePicker();
  VideoPlayerController? _player;
  String? _playerUrl;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _syncPlayer();
  }

  @override
  void didUpdateWidget(covariant JobsVideoPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video?.url != widget.video?.url) {
      _syncPlayer();
    }
  }

  @override
  void dispose() {
    _disposePlayer();
    super.dispose();
  }

  void _disposePlayer() {
    final p = _player;
    _player = null;
    _playerUrl = null;
    p?.dispose();
  }

  Future<void> _syncPlayer() async {
    final url = jobFileUrl(widget.video?.url);
    if (url.isEmpty) {
      _disposePlayer();
      if (mounted) setState(() {});
      return;
    }
    if (url == _playerUrl && _player != null) return;
    _disposePlayer();
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ctrl = VideoPlayerController.networkUrl(uri);
    _player = ctrl;
    _playerUrl = url;
    try {
      await ctrl.initialize();
      if (!mounted || _player != ctrl) return;
      setState(() {});
    } catch (_) {
      // Если плеер не инициализировался (например, в тестах), дадим открыть внешне.
    }
  }

  Future<Duration?> _probeLocalDuration(String path) async {
    VideoPlayerController? probe;
    try {
      probe = VideoPlayerController.file(File(path));
      await probe.initialize().timeout(const Duration(seconds: 8));
      return probe.value.duration;
    } catch (_) {
      return null;
    } finally {
      await probe?.dispose();
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_busy) return;
    setState(() => _error = null);
    XFile? picked;
    try {
      picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: _maxSeconds),
        preferredCameraDevice: CameraDevice.front,
      );
    } catch (err) {
      if (mounted) setState(() => _error = errorText(err));
      return;
    }
    if (picked == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final file = File(picked.path);
      final size = await file.length();
      if (size > _maxBytes) {
        if (mounted) setState(() => _error = tr(widget.locale, 'jobs.video.tooBig'));
        return;
      }
      final duration = await _probeLocalDuration(picked.path);
      if (duration != null && duration.inMilliseconds > (_maxSeconds * 1000) + 500) {
        if (mounted) setState(() => _error = tr(widget.locale, 'jobs.video.tooLong'));
        return;
      }
      final name = picked.name.isNotEmpty ? picked.name : 'video.mp4';
      final row = await ref
          .read(jobsApiProvider)
          .uploadResumeFile(picked.path, kind: 'video', filename: name);
      if (!mounted) return;
      widget.onChanged(row);
      showPaykMessage(context, tr(widget.locale, 'jobs.video.saved'));
    } catch (err) {
      if (mounted) setState(() => _error = errorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final video = widget.video;
    if (video == null || _busy) return;
    final ok = await showJobsConfirmSheet(
      context,
      locale: widget.locale,
      title: tr(widget.locale, 'jobs.video.removeTitle'),
      confirmLabel: tr(widget.locale, 'jobs.video.remove'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(jobsApiProvider).deleteResumeFile(video.id);
      if (!mounted) return;
      widget.onChanged(null);
    } catch (err) {
      if (mounted) showPaykMessage(context, errorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final video = widget.video;
    final player = _player;
    final ready = player != null && player.value.isInitialized;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (video != null)
          Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: PaykColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: AspectRatio(
              aspectRatio: ready ? player.value.aspectRatio : 16 / 9,
              child: ready
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        VideoPlayer(player),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              if (player.value.isPlaying) {
                                player.pause();
                              } else {
                                if (player.value.position >=
                                    player.value.duration) {
                                  player.seekTo(Duration.zero);
                                }
                                player.play();
                              }
                            });
                          },
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              player.value.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                        ),
                      ],
                    )
                  : InkWell(
                      onTap: () => launchExternalUrl(jobFileUrl(video.url)),
                      child: const Center(
                        child: Icon(
                          Icons.play_circle_outline_rounded,
                          size: 48,
                          color: Colors.white70,
                        ),
                      ),
                    ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PaykColors.tile,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.videocam_outlined,
                  size: 24,
                  color: PaykColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(locale, 'jobs.video.hint'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      height: 1.35,
                      color: PaykColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: PaykColors.danger,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: _busy ? null : () => _pick(ImageSource.camera),
                style: FilledButton.styleFrom(
                  backgroundColor: PaykColors.brandSoft,
                  foregroundColor: PaykColors.primary,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(tr(locale, 'jobs.video.record')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  tr(
                    locale,
                    video != null ? 'jobs.video.replace' : 'jobs.video.pick',
                  ),
                ),
              ),
            ),
          ],
        ),
        if (video != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : _remove,
              style: TextButton.styleFrom(foregroundColor: PaykColors.danger),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: Text(tr(locale, 'jobs.video.remove')),
            ),
          ),
        ],
      ],
    );
  }
}

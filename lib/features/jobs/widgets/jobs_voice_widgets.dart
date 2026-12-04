import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../core/i18n/strings.dart';
import '../../../core/theme/payk_colors.dart';
import '../../../data/jobs/jobs_helpers.dart';
import '../../../data/jobs/jobs_models.dart';

/// Запись голосового сообщения в AAC `.m4a` до 120 секунд (автостоп на 120-й секунде,
/// защита от случайных нажатий < 1 сек и лимит 5 МБ).
class JobsVoiceRecorder extends StatefulWidget {
  const JobsVoiceRecorder({
    super.key,
    required this.locale,
    required this.disabled,
    required this.onRecorded,
    required this.onError,
    this.onRecordingChanged,
  });

  final String locale;
  final bool disabled;
  final Future<void> Function(String path, String filename) onRecorded;
  final ValueChanged<String> onError;
  final ValueChanged<bool>? onRecordingChanged;

  @override
  State<JobsVoiceRecorder> createState() => _JobsVoiceRecorderState();
}

class _JobsVoiceRecorderState extends State<JobsVoiceRecorder> {
  static const _maxSeconds = 120;
  static const _minMs = 1000;
  static const _maxBytes = 5 * 1024 * 1024;

  final AudioRecorder _recorder = AudioRecorder();
  Timer? _timer;
  DateTime? _startedAt;
  String? _activePath;
  var _recording = false;
  var _elapsedSec = 0;

  @override
  void dispose() {
    _timer?.cancel();
    if (_recording) {
      _recorder.cancel().catchError((_) {});
    }
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (widget.disabled || _recording) return;
    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        widget.onError(tr(widget.locale, 'jobs.voice.denied'));
        return;
      }
      final dir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final path = '${dir.path}/payk_voice_$ts.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      _activePath = path;
      _startedAt = DateTime.now();
      setState(() {
        _recording = true;
        _elapsedSec = 0;
      });
      widget.onRecordingChanged?.call(true);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!_recording || _startedAt == null) return;
        final sec = DateTime.now().difference(_startedAt!).inSeconds;
        if (mounted && sec != _elapsedSec) {
          setState(() => _elapsedSec = sec);
        }
        if (sec >= _maxSeconds) {
          _stop(send: true);
        }
      });
    } catch (_) {
      widget.onError(tr(widget.locale, 'jobs.voice.unsupported'));
    }
  }

  Future<void> _stop({required bool send}) async {
    if (!_recording) return;
    _timer?.cancel();
    _timer = null;
    final elapsedMs = _startedAt != null
        ? DateTime.now().difference(_startedAt!).inMilliseconds
        : 0;
    final fallbackPath = _activePath;
    setState(() => _recording = false);
    widget.onRecordingChanged?.call(false);

    if (!send) {
      try {
        await _recorder.cancel();
      } catch (_) {}
      _cleanupFile(fallbackPath);
      return;
    }

    String? outputPath;
    try {
      outputPath = await _recorder.stop();
    } catch (_) {
      outputPath = fallbackPath;
    }

    if (elapsedMs < _minMs) {
      _cleanupFile(outputPath);
      widget.onError(tr(widget.locale, 'jobs.voice.tooShort'));
      return;
    }

    if (outputPath == null || outputPath.isEmpty) {
      widget.onError(tr(widget.locale, 'jobs.voice.unsupported'));
      return;
    }

    final file = File(outputPath);
    if (!await file.exists()) {
      widget.onError(tr(widget.locale, 'jobs.voice.unsupported'));
      return;
    }
    final size = await file.length();
    if (size > _maxBytes) {
      _cleanupFile(outputPath);
      widget.onError(tr(widget.locale, 'jobs.r.fileTooBig'));
      return;
    }

    await widget.onRecorded(outputPath, 'voice.m4a');
    _cleanupFile(outputPath);
  }

  void _cleanupFile(String? path) {
    if (path == null || path.isEmpty) return;
    File(path).delete().catchError((_) => File(path));
  }

  @override
  Widget build(BuildContext context) {
    if (!_recording) {
      return IconButton.filledTonal(
        tooltip: tr(widget.locale, 'jobs.voice.record'),
        onPressed: widget.disabled ? null : _start,
        style: IconButton.styleFrom(
          backgroundColor: PaykColors.brandSoft,
          foregroundColor: PaykColors.primary,
          fixedSize: const Size(46, 46),
        ),
        icon: const Icon(Icons.mic_none_rounded, size: 22),
      );
    }

    return Expanded(
      child: Row(
        children: [
          IconButton(
            tooltip: tr(widget.locale, 'jobs.voice.cancel'),
            onPressed: () => _stop(send: false),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: PaykColors.danger,
            ),
          ),
          Expanded(
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: PaykColors.tile,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: PaykColors.danger,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatSeconds(_elapsedSec),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: PaykColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(widget.locale, 'jobs.voice.limit', {
                        'max': formatSeconds(_maxSeconds),
                      }),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        color: PaykColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: tr(widget.locale, 'jobs.voice.send'),
            onPressed: () => _stop(send: true),
            style: IconButton.styleFrom(
              backgroundColor: PaykColors.primary,
              foregroundColor: Colors.white,
              fixedSize: const Size(46, 46),
            ),
            icon: const Icon(Icons.send_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

/// Встроенный плеер голосового сообщения внутри пузырька чата.
class JobsVoicePlayerBubble extends StatefulWidget {
  const JobsVoicePlayerBubble({
    super.key,
    required this.file,
    required this.mine,
    required this.onPlayingChanged,
  });

  final JobChatFile file;
  final bool mine;
  final ValueChanged<bool> onPlayingChanged;

  @override
  State<JobsVoicePlayerBubble> createState() => _JobsVoicePlayerBubbleState();
}

class _JobsVoicePlayerBubbleState extends State<JobsVoicePlayerBubble> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  var _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    if (widget.file.seconds != null && widget.file.seconds! > 0) {
      _duration = Duration(seconds: widget.file.seconds!);
    }
    _stateSub = _player.onPlayerStateChanged.listen((state) {
      final isPlaying = state == PlayerState.playing;
      if (isPlaying != _playing) {
        if (mounted) setState(() => _playing = isPlaying);
        widget.onPlayingChanged(isPlaying);
      }
      if (state == PlayerState.completed && mounted) {
        setState(() => _position = Duration.zero);
      }
    });
    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted && dur > Duration.zero) setState(() => _duration = dur);
    });
  }

  @override
  void dispose() {
    if (_playing) widget.onPlayingChanged(false);
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (_playing) {
        await _player.pause();
      } else {
        final url = jobFileUrl(widget.file.url);
        if (url.isEmpty) return;
        await _player.play(UrlSource(url));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : PaykColors.textPrimary;
    final accent = widget.mine ? Colors.white : PaykColors.primary;
    final totalMs = _duration.inMilliseconds;
    final progress = totalMs > 0
        ? (_position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final shownSec = _playing
        ? _position.inSeconds
        : (_duration.inSeconds > 0
              ? _duration.inSeconds
              : (widget.file.seconds ?? 0));

    return SizedBox(
      width: 224,
      child: Row(
        children: [
          InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: widget.mine
                    ? Colors.white.withValues(alpha: 0.2)
                    : PaykColors.brandSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: accent,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: fg.withValues(alpha: 0.22),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatSeconds(shownSec),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11.5,
                    color: fg.withValues(alpha: 0.8),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

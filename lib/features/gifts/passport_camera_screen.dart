import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/photo_resize.dart';
import '../../core/theme/payk_colors.dart';

enum _CameraMode { starting, live, denied }

/// Полноэкранная камера для съёмки паспорта:
/// - задняя камера + рамка документа 1,42 : 1 (подсказка, отправляется весь кадр);
/// - «Снять» → предпросмотр → «Переснять» / «Отправить» (JPEG, длинная сторона ≤ 2000 px);
/// - при отказе в доступе или отсутствии камеры — системная камера через `ImagePicker`;
/// - останавливает поток камеры при закрытии и уходе в фон.
class PassportCameraScreen extends ConsumerStatefulWidget {
  const PassportCameraScreen({super.key, required this.onSend});

  /// Возвращает `true`, если сервер принял фото (тогда экран камеры закрывается).
  final Future<bool> Function(String filePath) onSend;

  @override
  ConsumerState<PassportCameraScreen> createState() =>
      _PassportCameraScreenState();
}

class _PassportCameraScreenState extends ConsumerState<PassportCameraScreen>
    with WidgetsBindingObserver {
  static const double _frameRatio = 1.42;

  final _imagePicker = ImagePicker();
  CameraController? _controller;
  _CameraMode _mode = _CameraMode.starting;
  String? _shotPath;
  var _capturing = false;
  var _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed && _shotPath == null) {
      _initCamera();
    }
  }

  void _disposeCamera() {
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      unawaited(ctrl.dispose().catchError((_) {}));
    }
  }

  Future<void> _initCamera() async {
    if (kIsWeb) {
      if (mounted) setState(() => _mode = _CameraMode.denied);
      return;
    }
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() => _mode = _CameraMode.denied);
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _controller = ctrl;
      await ctrl.initialize();
      if (!mounted || _controller != ctrl) {
        await ctrl.dispose();
        return;
      }
      setState(() => _mode = _CameraMode.live);
    } catch (_) {
      _disposeCamera();
      if (mounted) setState(() => _mode = _CameraMode.denied);
    }
  }

  Future<void> _shoot() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;
    HapticFeedback.mediumImpact();
    setState(() => _capturing = true);
    try {
      final raw = await ctrl.takePicture();
      final prepared = await preparePassportPhotoFile(raw.path);
      if (!mounted) return;
      setState(() {
        _shotPath = prepared;
        _capturing = false;
      });
    } catch (_) {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _openSystemCamera() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: passportMaxLongSide.toDouble(),
        maxHeight: passportMaxLongSide.toDouble(),
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final prepared = await preparePassportPhotoFile(picked.path);
      if (!mounted) return;
      setState(() => _shotPath = prepared);
    } catch (_) {}
  }

  Future<void> _send() async {
    final path = _shotPath;
    if (path == null || _sending) return;
    setState(() => _sending = true);
    final ok = await widget.onSend(path);
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _disposeCamera();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final shot = _shotPath;
    final ctrl = _controller;
    final isLive =
        _mode == _CameraMode.live && ctrl != null && ctrl.value.isInitialized;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(locale, 'passport.title'),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('passport-camera-close'),
                      tooltip: tr(locale, 'passport.close'),
                      onPressed: () {
                        _disposeCamera();
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (shot != null)
                        Image.file(
                          File(shot),
                          key: const ValueKey('passport-preview'),
                          fit: BoxFit.contain,
                        )
                      else if (isLive) ...[
                        _FullCameraPreview(controller: ctrl),
                        _PassportFrameOverlay(
                          hint: tr(locale, 'passport.hint'),
                          aspectRatio: _frameRatio,
                        ),
                      ] else if (_mode == _CameraMode.starting)
                        const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      else
                        Padding(
                          key: const ValueKey('passport-no-camera'),
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                tr(locale, 'passport.noCamera'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  height: 1.45,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                tr(locale, 'passport.hint'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                              ),
                              const SizedBox(height: 22),
                              FilledButton.icon(
                                key: const ValueKey('passport-system-camera'),
                                onPressed: _openSystemCamera,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(220, 48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.camera_alt_outlined),
                                label: Text(tr(locale, 'passport.openCamera')),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: shot != null
                    ? Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const ValueKey('passport-retake'),
                              onPressed: _sending
                                  ? null
                                  : () => setState(() => _shotPath = null),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.45),
                                ),
                                minimumSize: const Size.fromHeight(50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 20),
                              label: Text(tr(locale, 'passport.retake')),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.icon(
                              key: const ValueKey('passport-send'),
                              onPressed: _sending ? null : _send,
                              style: FilledButton.styleFrom(
                                backgroundColor: PaykColors.primary,
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: _sending
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.send_rounded, size: 19),
                              label: Text(tr(locale, 'passport.send')),
                            ),
                          ),
                        ],
                      )
                    : isLive
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            key: const ValueKey('passport-shoot'),
                            onTap: _capturing ? null : _shoot,
                            child: Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.2),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 4,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: _capturing
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.camera_alt_rounded,
                                      color: Colors.white,
                                      size: 30,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr(locale, 'passport.shoot'),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                          ),
                        ],
                      )
                    : const SizedBox(height: 72),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullCameraPreview extends StatelessWidget {
  const _FullCameraPreview({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: previewSize.height,
        height: previewSize.width,
        child: CameraPreview(controller),
      ),
    );
  }
}

class _PassportFrameOverlay extends StatelessWidget {
  const _PassportFrameOverlay({
    required this.hint,
    required this.aspectRatio,
  });

  final String hint;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = (constraints.maxWidth - 40).clamp(180.0, 440.0);
        final maxH = (constraints.maxHeight - 120).clamp(140.0, 340.0);
        var frameW = maxW;
        var frameH = frameW / aspectRatio;
        if (frameH > maxH) {
          frameH = maxH;
          frameW = frameH * aspectRatio;
        }
        final frameRect = Rect.fromCenter(
          center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
          width: frameW,
          height: frameH,
        );

        return IgnorePointer(
          child: Stack(
            children: [
              CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: _FrameCutoutPainter(frameRect: frameRect),
              ),
              Positioned(
                left: 20,
                right: 20,
                top: (frameRect.top - 52).clamp(12.0, constraints.maxHeight),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      hint,
                      key: const ValueKey('passport-hint'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FrameCutoutPainter extends CustomPainter {
  const _FrameCutoutPainter({required this.frameRect});

  final Rect frameRect;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(frameRect, const Radius.circular(18));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.52),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _FrameCutoutPainter oldDelegate) =>
      oldDelegate.frameRect != frameRect;
}

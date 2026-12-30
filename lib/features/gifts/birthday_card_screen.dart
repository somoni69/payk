import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import 'birthday_card_art.dart';

/// Экран «Открытка» (`/birthday/card`): картинка для сторис с алмазом,
/// логотипами ПАЙК и компании, именем и поздравлением.
class BirthdayCardScreen extends ConsumerStatefulWidget {
  const BirthdayCardScreen({super.key});

  @override
  ConsumerState<BirthdayCardScreen> createState() => _BirthdayCardScreenState();
}

class _BirthdayCardScreenState extends ConsumerState<BirthdayCardScreen>
    with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: birthdayCardLoop,
    value: birthdayCardPosterPhase,
  );
  ui.Picture? _scene;
  ui.Image? _logo;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _loop.dispose();
    _scene?.dispose();
    _logo?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final BirthdayCardData data;
    try {
      data = await ref.read(birthdayApiProvider).card();
    } catch (err) {
      if (mounted) setState(() => _error = errorText(err));
      return;
    }
    if (!mounted) return;
    final logo = await _loadLogo(data.company.logo);
    if (!mounted) {
      logo?.dispose();
      return;
    }
    setState(() {
      _logo = logo;
      _scene = buildBirthdayScene(
        name: data.name,
        text: data.text(ref.read(localeProvider)),
        company: data.company.name,
        logo: logo,
      );
    });
    if (!PaykMotion.shouldReduceMotion(context)) unawaited(_loop.repeat());
  }

  /// Не загрузился — на открытке одно название компании.
  Future<ui.Image?> _loadLogo(String? path) async {
    final url = jobLogoUrl(path);
    if (url.isEmpty) return null;
    final done = Completer<ui.Image?>();
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image.clone());
        info.dispose();
      },
      onError: (_, _) {
        if (!done.isCompleted) done.complete(null);
      },
    );
    stream.addListener(listener);
    try {
      return await done.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          done.complete(null);
          return null;
        },
      );
    } finally {
      stream.removeListener(listener);
    }
  }

  Future<void> _run(Future<void> Function(Uint8List png) action) async {
    final scene = _scene;
    if (scene == null || _busy) return;
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    try {
      await action(await birthdayPosterPng(scene));
    } catch (_) {
      if (mounted) {
        showPaykMessage(context, tr(ref.read(localeProvider), 'card.fail'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _run((png) async {
    // Статистика магазина: ответа не ждём.
    ref.read(birthdayApiProvider).cardShared().ignore();
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(png, name: 'payk-otkrytka.png', mimeType: 'image/png'),
        ],
        fileNameOverrides: const ['payk-otkrytka.png'],
        // iPad открывает меню рядом с этой областью.
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  });

  Future<void> _save() => _run((png) async {
    await Gal.putImageBytes(png, name: 'payk-otkrytka');
    if (mounted) {
      showPaykMessage(context, tr(ref.read(localeProvider), 'card.saved'));
    }
  });

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final scene = _scene;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildPaykAppBar(
        context,
        title: tr(locale, 'card.title'),
        backTooltip: tr(locale, 'common.back'),
      ),
      body: _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: birthdayCardSize.aspectRatio,
                          child: scene == null
                              ? const SkeletonBox(
                                  height: double.infinity,
                                  radius: 24,
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(24),
                                  child: RepaintBoundary(
                                    child: CustomPaint(
                                      key: const ValueKey('birthday-card'),
                                      painter: _CardPainter(scene, _loop),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const ValueKey('card-share'),
                      onPressed: scene == null || _busy ? null : _share,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: shape,
                      ),
                      icon: const Icon(Icons.ios_share_rounded, size: 19),
                      label: Text(
                        tr(
                          locale,
                          scene == null ? 'card.preparing' : 'card.share',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const ValueKey('card-save'),
                      onPressed: scene == null || _busy ? null : _save,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        shape: shape,
                      ),
                      icon: const Icon(Icons.download_rounded, size: 19),
                      label: Text(tr(locale, 'card.save')),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.scene, this.phase) : super(repaint: phase);

  final ui.Picture scene;
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / birthdayCardSize.width);
    drawBirthdayFrame(canvas, scene, phase.value);
  }

  @override
  bool shouldRepaint(covariant _CardPainter old) => old.scene != scene;
}

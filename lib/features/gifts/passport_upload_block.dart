import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/motion/payk_motion.dart';
import '../../core/photo_resize.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_providers.dart';
import '../legal/legal_screen.dart';
import '../profile/profile_screen.dart';
import 'passport_camera_screen.dart';

/// Блок загрузки фото паспорта под последней карточкой ДР (`bday_ask`, `bday_photo_bad`,
/// `bday_doc_type`, `bday_rejected`), пока подарок скрыт:
/// - галочка согласия + ссылка «Подробнее» (`/legal/passport`);
/// - кнопки «Сфотографировать» и «Из галереи» друг под другом (неактивны без галочки);
/// - при `422 name_required` — подсказка со ссылкой на профиль.
class PassportUploadBlock extends ConsumerStatefulWidget {
  const PassportUploadBlock({
    super.key,
    required this.onSent,
    this.pickGalleryPhoto,
  });

  final VoidCallback onSent;

  /// Переопределение выбора фото из галереи (удобно в виджет-тестах).
  final Future<String?> Function()? pickGalleryPhoto;

  @override
  ConsumerState<PassportUploadBlock> createState() =>
      _PassportUploadBlockState();
}

class _PassportUploadBlockState extends ConsumerState<PassportUploadBlock> {
  final _imagePicker = ImagePicker();
  var _consent = false;
  var _busy = false;
  var _needName = false;
  late final TapGestureRecognizer _legalTap;

  @override
  void initState() {
    super.initState();
    _legalTap = TapGestureRecognizer()..onTap = _openLegal;
  }

  @override
  void dispose() {
    _legalTap.dispose();
    super.dispose();
  }

  void _openLegal() {
    HapticFeedback.lightImpact();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/legal/passport');
    } else {
      PaykMotion.push<void>(
        context,
        '/legal/passport',
        fallback: () => const LegalScreen(kind: LegalDocKind.passport),
      );
    }
  }

  void _openProfile() {
    HapticFeedback.lightImpact();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/profile/details');
    } else {
      PaykMotion.push<void>(
        context,
        '/profile/details',
        fallback: () => const ProfileDetailsScreen(),
      );
    }
  }

  Future<bool> _sendPhoto(String filePath) async {
    final locale = ref.read(localeProvider);
    setState(() {
      _busy = true;
      _needName = false;
    });
    try {
      await ref
          .read(birthdayApiProvider)
          .passport(filePath, consent: _consent);
      if (!mounted) return true;
      showPaykMessage(context, tr(locale, 'passport.sent'));
      widget.onSent();
      return true;
    } on ApiException catch (err) {
      if (!mounted) return false;
      if (err.code == 'name_required') {
        setState(() => _needName = true);
      } else {
        showPaykMessage(context, errorText(err));
      }
      return false;
    } catch (err) {
      if (!mounted) return false;
      showPaykMessage(context, errorText(err));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCamera() async {
    if (!_consent || _busy) return;
    HapticFeedback.lightImpact();
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PassportCameraScreen(onSend: _sendPhoto),
      ),
    );
  }

  Future<void> _pickFromGallery() async {
    if (!_consent || _busy) return;
    HapticFeedback.lightImpact();
    String? path;
    if (widget.pickGalleryPhoto != null) {
      path = await widget.pickGalleryPhoto!();
    } else {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: passportMaxLongSide.toDouble(),
        maxHeight: passportMaxLongSide.toDouble(),
        imageQuality: 90,
      );
      if (picked != null) {
        path = await preparePassportPhotoFile(picked.path);
      }
    }
    if (path == null || !mounted) return;
    await _sendPhoto(path);
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);

    return Container(
      key: const ValueKey('passport-upload-block'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: PaykColors.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: Checkbox(
                  key: const ValueKey('passport-consent-checkbox'),
                  value: _consent,
                  activeColor: PaykColors.primary,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: _busy
                      ? null
                      : (v) {
                          HapticFeedback.selectionClick();
                          setState(() => _consent = v ?? false);
                        },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text.rich(
                    TextSpan(
                      text: '${tr(locale, 'passport.consent')} ',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        height: 1.35,
                        color: PaykColors.textPrimary,
                      ),
                      children: [
                        TextSpan(
                          text: tr(locale, 'passport.more'),
                          recognizer: _legalTap,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: PaykColors.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Кнопки строго друг под другом: подписи ru/tj не обрезаются в пузыре чата.
          FilledButton.icon(
            key: const ValueKey('passport-camera-btn'),
            onPressed: (_consent && !_busy) ? _openCamera : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.camera_alt_outlined, size: 19),
            label: Text(tr(locale, 'passport.camera')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('passport-gallery-btn'),
            onPressed: (_consent && !_busy) ? _pickFromGallery : null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.photo_library_outlined, size: 19),
            label: Text(tr(locale, 'passport.gallery')),
          ),
          if (_needName) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('passport-name-required'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PaykColors.expenseSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(locale, 'passport.nameRequired'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: PaykColors.danger,
                    ),
                  ),
                  const SizedBox(height: 6),
                  GestureDetector(
                    key: const ValueKey('passport-to-profile'),
                    onTap: _openProfile,
                    child: Text(
                      tr(locale, 'passport.toProfile'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: PaykColors.danger,
                        decoration: TextDecoration.underline,
                      ),
                    ),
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

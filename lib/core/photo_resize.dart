import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Максимальная длина длинной стороны фото паспорта (ТЗ 07.12.2026: ≤ 2000 px).
const int passportMaxLongSide = 2000;

/// Уменьшает изображение в памяти (с учётом EXIF-поворота) так, чтобы длинная сторона
/// была не больше [maxLongSide], и кодирует в JPEG с качеством [quality].
/// Возвращает `null`, если формат не удалось декодировать.
Uint8List? resizeImageBytesToJpeg(
  Uint8List bytes, {
  int maxLongSide = passportMaxLongSide,
  int quality = 90,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final oriented = img.bakeOrientation(decoded);
  final longest = math.max(oriented.width, oriented.height);
  final img.Image target;
  if (longest > maxLongSide && maxLongSide > 0) {
    final scale = maxLongSide / longest;
    final w = math.max(1, (oriented.width * scale).round());
    final h = math.max(1, (oriented.height * scale).round());
    target = img.copyResize(
      oriented,
      width: w,
      height: h,
      interpolation: img.Interpolation.linear,
    );
  } else {
    target = oriented;
  }
  return Uint8List.fromList(img.encodeJpg(target, quality: quality));
}

/// Приводит фото паспорта к JPEG с длинной стороной не больше [maxLongSide] в фоновом изоляте.
/// Если формат не поддерживается декодером (например, уже обработанный системным пикером),
/// возвращает исходный путь.
Future<String> preparePassportPhotoFile(
  String inputPath, {
  int maxLongSide = passportMaxLongSide,
}) async {
  try {
    final bytes = await File(inputPath).readAsBytes();
    final resized = await Isolate.run(
      () => resizeImageBytesToJpeg(bytes, maxLongSide: maxLongSide),
    );
    if (resized == null) return inputPath;
    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/passport_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File(outPath).writeAsBytes(resized, flush: true);
    return outPath;
  } catch (_) {
    return inputPath;
  }
}

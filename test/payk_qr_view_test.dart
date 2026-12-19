import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk/core/widgets/payk_qr_view.dart';
import 'package:qr_flutter/qr_flutter.dart';

const _white = Color(0xFFFFFFFF);

/// Эталон внешнего вида: так код рисовался раньше.
Widget _reference(String data, double size) {
  return QrImageView(
    data: data,
    size: size,
    backgroundColor: _white,
    padding: EdgeInsets.zero,
  );
}

/// Строки того же вида, что приходят с сервера, и несколько длинных:
/// от самого маленького кода (21×21 модуль) до кода с блоком версии (49×49).
const _payloads = <String>[
  'PAYK:482915',
  'payk://code/424796',
  'PAYK-L:tok_9f2c71d0a4b84e1c',
  'PAYK-L:3q2-7wEAAQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHw',
  'PAYK-G:cert_7b1e2c9a-52d4-4f0a-9d53-0c6f1a2b3c4d/5e6f7a8b-9c0d-4e1f-a2b3-c4d5e6f7a8b9',
  'https://payk.example/redeem?offer=winter-sale&store=almosi-dushanbe-central&category=outerwear&size=XL&colour=dark-blue&member=test-member-0001&source=qr-screen&lang=ru&page=12',
];

/// 240 и 210 — размеры на экранах кода и подарка; 173 проверяет дробные отступы.
const _sizes = <double>[240, 210, 173];

/// Поле вокруг кода, как на экране: модуль округляется до половины пикселя,
/// и код может выступать за свой квадрат на несколько пикселей.
const double _margin = 16;

/// `flutter test` по умолчанию рисует через Skia, а телефоны — через Impeller.
/// С флагом `--enable-impeller` картинки обязаны совпадать байт в байт.
final bool _impeller = ui.ImageFilter.isShaderFilterSupported;

typedef _Shot = ({Uint8List bytes, int width, int height});

Widget _frame(Key key, Widget child) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: _white,
          child: Padding(padding: const EdgeInsets.all(_margin), child: child),
        ),
      ),
    ),
  );
}

Future<_Shot> _capture(WidgetTester tester, Key key, double pixelRatio) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final shot = await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final _Shot out = (
      bytes: data!.buffer.asUint8List(),
      width: image.width,
      height: image.height,
    );
    image.dispose();
    return out;
  });
  return shot!;
}

typedef _Diff = ({int pixels, int dark, int differing, int over32, int max});

/// Рисует эталон и [PaykQrView] с одними данными и сравнивает их по пикселям.
Future<_Diff> _compare(
  WidgetTester tester, {
  required String data,
  required double size,
  required double pixelRatio,
}) async {
  const key = ValueKey('qr-under-test');
  await tester.pumpWidget(_frame(key, _reference(data, size)));
  final expected = await _capture(tester, key, pixelRatio);
  await tester.pumpWidget(_frame(key, PaykQrView(data: data, size: size)));
  final actual = await _capture(tester, key, pixelRatio);
  expect(actual.width, expected.width);
  expect(actual.height, expected.height);

  var dark = 0;
  var differing = 0;
  var over32 = 0;
  var max = 0;
  for (var i = 0; i < expected.bytes.length; i += 4) {
    if (expected.bytes[i] < 128) dark++;
    var diff = 0;
    for (var c = 0; c < 4; c++) {
      final d = (actual.bytes[i + c] - expected.bytes[i + c]).abs();
      if (d > diff) diff = d;
    }
    if (diff > 0) differing++;
    if (diff > 32) over32++;
    if (diff > max) max = diff;
  }
  return (
    pixels: expected.bytes.length ~/ 4,
    dark: dark,
    differing: differing,
    over32: over32,
    max: max,
  );
}

void main() {
  testWidgets(
    'PaykQrView matches QrImageView pixel for pixel when edges land on whole pixels',
    (tester) async {
      // Все координаты кода кратны четверти логического пикселя. При плотности 4
      // каждая граница попадает ровно на край пикселя, сглаживания нет, и любая
      // ошибка в геометрии (сдвиг, размер модуля, рамка, нахлёст) меняет пиксели.
      for (final size in _sizes) {
        for (final data in _payloads) {
          final diff = await _compare(tester, data: data, size: size, pixelRatio: 4);
          final reason = 'size $size, "$data"';
          expect(diff.dark, greaterThan(diff.pixels ~/ 10), reason: 'эталон не нарисован: $reason');
          expect(diff.differing, 0, reason: reason);
        }
      }
    },
  );

  testWidgets(
    'PaykQrView differs from QrImageView only in edge smoothing at fractional scales',
    (tester) async {
      // 3.0 и 2.625 — плотности большинства Android-телефонов: границы модулей
      // попадают внутрь пикселей и сглаживаются.
      for (final pixelRatio in const [3.0, 2.625]) {
        for (final size in _sizes) {
          for (final data in _payloads) {
            final diff = await _compare(tester, data: data, size: size, pixelRatio: pixelRatio);
            final reason = 'scale $pixelRatio, size $size, "$data"';
            expect(diff.dark, greaterThan(diff.pixels ~/ 10), reason: 'эталон не нарисован: $reason');
            if (_impeller) {
              expect(diff.differing, 0, reason: reason);
              continue;
            }
            // Skia сглаживает каждый прямоугольник эталона отдельно, и там, где
            // соседние модули заходят друг на друга, край закрашивается дважды.
            // Контур закрашивается один раз, поэтому полутона на краях чуть
            // другие. Тёмный пиксель при этом не становится светлым и наоборот,
            // а заметно отличающихся полутонов — доли процента.
            expect(diff.max, lessThan(128), reason: reason);
            expect(diff.over32, lessThan(diff.pixels ~/ 100), reason: reason);
          }
        }
      }
    },
  );

  testWidgets('PaykQrView paints the whole code with a single draw call', (tester) async {
    const key = ValueKey('qr-under-test');
    for (final data in _payloads) {
      await tester.pumpWidget(_frame(key, PaykQrView(data: data, size: 240)));

      final code = find.descendant(
        of: find.byType(PaykQrView),
        matching: find.byType(CustomPaint),
      );
      expect(code, paintsExactlyCountTimes(#drawPath, 1), reason: data);
      expect(code, paintsExactlyCountTimes(#drawRect, 0), reason: data);
      // Вместе с фоном: один прямоугольник и один контур, без слоёв.
      expect(find.byType(PaykQrView), paintsExactlyCountTimes(#drawRect, 1), reason: data);
      expect(find.byType(PaykQrView), paintsExactlyCountTimes(#saveLayer, 0), reason: data);
    }
  });

  testWidgets('PaykQrView is repainted only when its data changes', (tester) async {
    const key = ValueKey('qr-under-test');

    ui.Picture recorded() {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      return (boundary.debugLayer!.firstChild! as PictureLayer).picture!;
    }

    await tester.pumpWidget(_frame(key, PaykQrView(data: _payloads[2], size: 240)));
    final first = recorded();

    // Экран с кодом перестраивается каждую секунду с теми же данными:
    // ни пересчёта матрицы, ни перерисовки быть не должно.
    await tester.pumpWidget(_frame(key, PaykQrView(data: _payloads[2], size: 240)));
    expect(identical(recorded(), first), isTrue);

    await tester.pumpWidget(_frame(key, PaykQrView(data: _payloads[3], size: 240)));
    expect(identical(recorded(), first), isFalse);
  });

  testWidgets('PaykQrView keeps its box, label and an empty face for unencodable data', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const key = ValueKey('qr-under-test');

    await tester.pumpWidget(_frame(key, const PaykQrView(data: 'PAYK:482915', size: 210)));
    expect(tester.getSize(find.byType(PaykQrView)), const Size(210, 210));
    expect(find.bySemanticsLabel('qr code'), findsOneWidget);

    // В QR-код помещается не больше 2953 байт: такая строка не кодируется.
    // Ошибка уходит в журнал, а на месте кода остаётся пустой квадрат того же
    // размера. Перестройка с теми же данными не кодирует строку заново.
    final tooLong = 'x' * 4000;
    await tester.pumpWidget(_frame(key, PaykQrView(data: tooLong, size: 210)));
    expect(tester.takeException(), isA<InputTooLongException>());
    await tester.pumpWidget(_frame(key, PaykQrView(data: tooLong, size: 210)));
    expect(tester.takeException(), isNull);

    expect(tester.getSize(find.byType(PaykQrView)), const Size(210, 210));
    expect(find.bySemanticsLabel('qr code'), findsOneWidget);
    expect(find.byType(PaykQrView), paintsExactlyCountTimes(#drawPath, 0));
    expect(find.byType(PaykQrView), paintsExactlyCountTimes(#drawRect, 1));

    // Следующая нормальная строка снова рисуется.
    await tester.pumpWidget(_frame(key, const PaykQrView(data: 'PAYK:482915', size: 210)));
    expect(find.byType(PaykQrView), paintsExactlyCountTimes(#drawPath, 1));

    semantics.dispose();
  });
}

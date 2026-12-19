import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk/core/widgets/payk_nav_icons.dart';

/// Разметка иконок в том виде, в каком панель рисовала их раньше (SVG + цветовой фильтр).
/// Это эталон внешнего вида: прямая отрисовка обязана давать ту же картинку.
const _referenceMarkup = <PaykNavIconType, String>{
  PaykNavIconType.home:
      '<path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"/><path d="M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
  PaykNavIconType.history:
      '<path d="M21 6H3"/><path d="M10 12H3"/><path d="M10 18H3"/><circle cx="17" cy="15" r="3"/><path d="m21 19-1.9-1.9"/>',
  PaykNavIconType.friends:
      '<path d="M4.4 13.3C2.1 9.9 3.5 5.2 7.5 5.2c1.6 0 2.9.2 4 .4"/><path d="M19.3 11.9C21.6 9.1 20.3 4.8 16.3 4.8c-2.5 0-5.3.9-7.3 1.7-1 .4-1.1 1.7-.2 2.3.8.5 1.8.2 3.1-.6.5-.3 1-.2 1.5.1l5.9 3.6"/><path d="M19.3 11.9c1 .7.8 2.3-.7 3 .5.9-.3 2.1-1.7 2.1 0 1-1.1 1.6-2.4 1.3-.5.8-1.9.8-2.8.1"/><path d="M18.6 14.9 17 13.4M16.9 17l-1.6-1.5M14.5 18.3l-3.3-2.7"/><path d="M6 14.6 7.1 13.5a1.2 1.2 0 0 0-1.7-1.7L4.3 12.9a1.2 1.2 0 0 0 1.7 1.7Z"/><path d="M7.45 16.05 8.55 14.95a1.2 1.2 0 0 0-1.7-1.7l-1.1 1.1a1.2 1.2 0 0 0 1.7 1.7Z"/><path d="M8.9 17.5 9.95 16.45a1.2 1.2 0 0 0-1.7-1.7L7.2 15.8a1.2 1.2 0 0 0 1.7 1.7Z"/><path d="M10.3 18.85 11.15 18a1.15 1.15 0 0 0-1.63-1.63l-.85.85a1.15 1.15 0 0 0 1.63 1.63Z"/>',
  PaykNavIconType.profile:
      '<circle cx="12" cy="12" r="10"/><path d="M8 14s1.5 2 4 2 4-2 4-2"/><line x1="9" x2="9.01" y1="9" y2="9"/><line x1="15" x2="15.01" y1="9" y2="9"/>',
};

Widget _referenceIcon({
  required PaykNavIconType type,
  required Color color,
  required double size,
  required double strokeWidth,
}) {
  return SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="$strokeWidth" stroke-linecap="round" stroke-linejoin="round">${_referenceMarkup[type]!}</svg>',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// Состояния иконок в панели: активная, обычная и два цветных слоя линзы
/// (полупрозрачные: на них видно, если пересечения штрихов закрасились дважды).
const _styles = <({String name, Color color, double strokeWidth, bool translucent})>[
  (name: 'active', color: Color(0xFF6248EE), strokeWidth: 2.1, translucent: false),
  (name: 'inactive', color: Color(0xFF8C8AA3), strokeWidth: 1.8, translucent: false),
  (name: 'lens cyan', color: Color(0x3800E5FF), strokeWidth: 2.1, translucent: true),
  (name: 'lens pink', color: Color(0x2EFF007A), strokeWidth: 2.1, translucent: true),
];

const double _cell = 40;
const double _iconSize = 26;
const double _pixelRatio = 3;

Widget _sheet({
  required Key key,
  required bool reference,
  required Color background,
}) {
  return RepaintBoundary(
    key: key,
    child: ColoredBox(
      color: background,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final style in _styles)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final type in PaykNavIconType.values)
                  SizedBox(
                    width: _cell,
                    height: _cell,
                    child: Center(
                      child: reference
                          ? _referenceIcon(
                              type: type,
                              color: style.color,
                              size: _iconSize,
                              strokeWidth: style.strokeWidth,
                            )
                          : PaykNavIcon(
                              type: type,
                              color: style.color,
                              size: _iconSize,
                              strokeWidth: style.strokeWidth,
                            ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

typedef _Shot = ({Uint8List bytes, int width, int height});

Future<_Shot> _capture(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final shot = await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: _pixelRatio);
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

/// Сколько пикселей ячейки отличается от фона, то есть занято иконкой.
int _inked(_Shot shot, int row, int col, Color background) {
  final cellPx = (_cell * _pixelRatio).round();
  final r = (background.r * 255).round();
  final g = (background.g * 255).round();
  final b = (background.b * 255).round();
  var count = 0;
  for (var y = row * cellPx; y < (row + 1) * cellPx; y++) {
    for (var x = col * cellPx; x < (col + 1) * cellPx; x++) {
      final i = (y * shot.width + x) * 4;
      if ((shot.bytes[i] - r).abs() > 2 ||
          (shot.bytes[i + 1] - g).abs() > 2 ||
          (shot.bytes[i + 2] - b).abs() > 2) {
        count++;
      }
    }
  }
  return count;
}

void main() {
  testWidgets('PaykNavIcon renders all 4 icons without error', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              PaykNavIcon(type: PaykNavIconType.home, color: Colors.blue),
              PaykNavIcon(type: PaykNavIconType.history, color: Colors.blue),
              PaykNavIcon(type: PaykNavIconType.friends, color: Colors.blue),
              PaykNavIcon(type: PaykNavIconType.profile, color: Colors.blue),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PaykNavIcon), findsNWidgets(4));
  });

  testWidgets('PaykNavIcon keeps the layout box of the requested size', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: PaykNavIcon(
            type: PaykNavIconType.home,
            color: Color(0xFF6248EE),
            size: 26,
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(PaykNavIcon)), const Size(26, 26));
  });

  testWidgets(
    'PaykNavIcon is one draw call with no offscreen layer, even when translucent',
    (tester) async {
      for (final style in _styles) {
        for (final type in PaykNavIconType.values) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: PaykNavIcon(
                  type: type,
                  color: style.color,
                  size: _iconSize,
                  strokeWidth: style.strokeWidth,
                ),
              ),
            ),
          );

          final paint = find.descendant(
            of: find.byType(PaykNavIcon),
            matching: find.byType(CustomPaint),
          );
          final reason = '${type.name}, ${style.name}';
          expect(paint, paintsExactlyCountTimes(#drawPath, 1), reason: reason);
          expect(paint, paintsExactlyCountTimes(#saveLayer, 0), reason: reason);
        }
      }
    },
  );

  testWidgets('PaykNavIcon is on screen in the very first frame', (tester) async {
    const key = ValueKey('first-frame');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: _sheet(key: key, reference: false, background: Colors.white),
        ),
      ),
    );

    final shot = await _capture(tester, key);
    for (var row = 0; row < _styles.length; row++) {
      for (var col = 0; col < PaykNavIconType.values.length; col++) {
        expect(
          _inked(shot, row, col, Colors.white),
          greaterThan(300),
          reason: '${PaykNavIconType.values[col].name}, ${_styles[row].name}',
        );
      }
    }
  });

  testWidgets('PaykNavIcon looks the same as the SVG rendering it replaced', (
    tester,
  ) async {
    const backgrounds = [Colors.white, Color(0xFFEFEBFF), Color(0xFF1C1C1E)];
    for (final background in backgrounds) {
      const actualKey = ValueKey('actual-sheet');
      const referenceKey = ValueKey('reference-sheet');
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _sheet(key: actualKey, reference: false, background: background),
                _sheet(key: referenceKey, reference: true, background: background),
              ],
            ),
          ),
        ),
      );

      // SVG-эталон разбирается в изоляте: ждём настоящим временем, пока все
      // шестнадцать картинок появятся на листе.
      late _Shot expected;
      for (var attempt = 0; attempt < 100; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expected = await _capture(tester, referenceKey);
        var ready = true;
        for (var row = 0; row < _styles.length && ready; row++) {
          for (var col = 0; col < PaykNavIconType.values.length && ready; col++) {
            ready = _inked(expected, row, col, background) > 300;
          }
        }
        if (ready) break;
      }

      final actual = await _capture(tester, actualKey);
      expect(actual.width, expected.width);
      expect(actual.height, expected.height);

      final cellPx = (_cell * _pixelRatio).round();
      for (var row = 0; row < _styles.length; row++) {
        for (var col = 0; col < PaykNavIconType.values.length; col++) {
          final style = _styles[row];
          final reason =
              '${PaykNavIconType.values[col].name}, ${style.name}, background $background';

          var sum = 0;
          var over8 = 0;
          var over32 = 0;
          for (var y = row * cellPx; y < (row + 1) * cellPx; y++) {
            for (var x = col * cellPx; x < (col + 1) * cellPx; x++) {
              final i = (y * actual.width + x) * 4;
              var diff = 0;
              for (var c = 0; c < 4; c++) {
                diff = math.max(
                  diff,
                  (actual.bytes[i + c] - expected.bytes[i + c]).abs(),
                );
              }
              sum += diff;
              if (diff > 8) over8++;
              if (diff > 32) over32++;
            }
          }

          final inkedExpected = _inked(expected, row, col, background);
          final inkedActual = _inked(actual, row, col, background);
          expect(inkedExpected, greaterThan(300), reason: 'эталон не нарисован: $reason');
          expect((inkedActual - inkedExpected).abs(), lessThanOrEqualTo(30), reason: reason);

          // Отличаться могут только единичные сглаженные пиксели там, где штрихи
          // пересекаются: эталон складывал их по одному, иконка красит контур целиком.
          // Сдвиг контура, другая толщина или цвет дают сотни таких пикселей.
          expect(sum / (cellPx * cellPx), lessThan(0.25), reason: reason);
          expect(over8, lessThanOrEqualTo(style.translucent ? 20 : 80), reason: reason);
          expect(over32, lessThanOrEqualTo(style.translucent ? 0 : 12), reason: reason);
        }
      }
    }
  });
}

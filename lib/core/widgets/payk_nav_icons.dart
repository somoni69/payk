import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_parsing/path_parsing.dart';

enum PaykNavIconType {
  home,
  history,
  friends,
  profile,
}

/// Контурная иконка нижней панели на сетке 24×24 со скруглёнными концами и стыками.
///
/// Рисуется одним штрихом прямо на холсте. Раньше это был SVG с цветовым
/// фильтром: каждая иконка в каждом кадре требовала отдельный offscreen-слой,
/// а разбор SVG при первом показе запускал по изоляту на иконку.
class PaykNavIcon extends StatelessWidget {
  const PaykNavIcon({
    super.key,
    required this.type,
    required this.color,
    this.size = 25.0,
    this.strokeWidth = 2.0,
  });

  final PaykNavIconType type;
  final Color color;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _PaykNavIconPainter(
          path: _iconPath(type),
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

/// Сторона сетки, в которой заданы контуры.
const double _viewBox = 24.0;

/// Коэффициент кривой Безье для четверти окружности (тот же, что у разборщика SVG).
const double _arcMagic = 0.551915024494;

sealed class _Shape {
  const _Shape();
}

/// `<path d="…"/>`
class _PathData extends _Shape {
  const _PathData(this.d);

  final String d;
}

/// `<circle cx cy r/>`
class _Circle extends _Shape {
  const _Circle(this.cx, this.cy, this.r);

  final double cx;
  final double cy;
  final double r;
}

/// `<line x1 y1 x2 y2/>`
class _Line extends _Shape {
  const _Line(this.x1, this.y1, this.x2, this.y2);

  final double x1;
  final double y1;
  final double x2;
  final double y2;
}

const _shapes = <PaykNavIconType, List<_Shape>>{
  PaykNavIconType.home: [
    _PathData('M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8'),
    _PathData(
      'M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
    ),
  ],
  PaykNavIconType.history: [
    _PathData('M21 6H3'),
    _PathData('M10 12H3'),
    _PathData('M10 18H3'),
    _Circle(17, 15, 3),
    _PathData('m21 19-1.9-1.9'),
  ],
  PaykNavIconType.friends: [
    _PathData('M4.4 13.3C2.1 9.9 3.5 5.2 7.5 5.2c1.6 0 2.9.2 4 .4'),
    _PathData(
      'M19.3 11.9C21.6 9.1 20.3 4.8 16.3 4.8c-2.5 0-5.3.9-7.3 1.7-1 .4-1.1 1.7-.2 2.3.8.5 1.8.2 3.1-.6.5-.3 1-.2 1.5.1l5.9 3.6',
    ),
    _PathData(
      'M19.3 11.9c1 .7.8 2.3-.7 3 .5.9-.3 2.1-1.7 2.1 0 1-1.1 1.6-2.4 1.3-.5.8-1.9.8-2.8.1',
    ),
    _PathData('M18.6 14.9 17 13.4M16.9 17l-1.6-1.5M14.5 18.3l-3.3-2.7'),
    _PathData('M6 14.6 7.1 13.5a1.2 1.2 0 0 0-1.7-1.7L4.3 12.9a1.2 1.2 0 0 0 1.7 1.7Z'),
    _PathData(
      'M7.45 16.05 8.55 14.95a1.2 1.2 0 0 0-1.7-1.7l-1.1 1.1a1.2 1.2 0 0 0 1.7 1.7Z',
    ),
    _PathData('M8.9 17.5 9.95 16.45a1.2 1.2 0 0 0-1.7-1.7L7.2 15.8a1.2 1.2 0 0 0 1.7 1.7Z'),
    _PathData(
      'M10.3 18.85 11.15 18a1.15 1.15 0 0 0-1.63-1.63l-.85.85a1.15 1.15 0 0 0 1.63 1.63Z',
    ),
  ],
  PaykNavIconType.profile: [
    _Circle(12, 12, 10),
    _PathData('M8 14s1.5 2 4 2 4-2 4-2'),
    _Line(9, 9, 9.01, 9),
    _Line(15, 9, 15.01, 9),
  ],
};

final Map<PaykNavIconType, Path> _pathCache = {};

/// Контур иконки одним путём: собирается один раз и дальше только читается.
Path _iconPath(PaykNavIconType type) {
  return _pathCache.putIfAbsent(type, () {
    final path = Path();
    final sink = _PathSink(path);
    for (final shape in _shapes[type]!) {
      switch (shape) {
        case _PathData(:final d):
          writeSvgPathDataToPath(d, sink);
        case _Circle(:final cx, :final cy, :final r):
          final m = _arcMagic * r;
          path
            ..moveTo(cx, cy - r)
            ..cubicTo(cx + m, cy - r, cx + r, cy - m, cx + r, cy)
            ..cubicTo(cx + r, cy + m, cx + m, cy + r, cx, cy + r)
            ..cubicTo(cx - m, cy + r, cx - r, cy + m, cx - r, cy)
            ..cubicTo(cx - r, cy - m, cx - m, cy - r, cx, cy - r)
            ..close();
        case _Line(:final x1, :final y1, :final x2, :final y2):
          path
            ..moveTo(x1, y1)
            ..lineTo(x2, y2);
      }
    }
    return path;
  });
}

class _PathSink implements PathProxy {
  _PathSink(this.path);

  final Path path;

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}

class _PaykNavIconPainter extends CustomPainter {
  const _PaykNavIconPainter({
    required this.path,
    required this.color,
    required this.strokeWidth,
  });

  final Path path;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Сетка вписывается в отведённое место целиком и по центру.
    final scale = math.min(size.width, size.height) / _viewBox;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas
      ..save()
      ..translate(
        (size.width - _viewBox * scale) / 2,
        (size.height - _viewBox * scale) / 2,
      )
      ..scale(scale)
      // Весь контур одним вызовом: пересечения штрихов закрашиваются один раз,
      // поэтому полупрозрачный цвет ложится ровно и слой для этого не нужен.
      ..drawPath(path, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _PaykNavIconPainter oldDelegate) {
    return !identical(oldDelegate.path, path) ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

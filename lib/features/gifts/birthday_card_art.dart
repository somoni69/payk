import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../core/widgets/payk_mark.dart';

/// Рисунок открытки ко дню рождения: вращающийся алмаз, логотипы ПАЙК и
/// компании, имя клиента и текст поздравления. Повторяет `card-art.ts` веба.
/// Сумм и вида подарка здесь нет — их не присылает и сервер.
const birthdayCardSize = Size(1080, 1920);

/// Анимация замкнута: огранка повторяется через 45°, поэтому четверть оборота
/// возвращает первый кадр.
const birthdayCardLoop = Duration(seconds: 5);

/// Кадр для картинки: грани ловят свет, блики видны.
const birthdayCardPosterPhase = 0.2;

const _cx = 540.0;
const _gemY = 740.0;
const _gemR = 335.0;
const _white = Color(0xFFFFFFFF);

TextPainter _text(
  String text,
  double size,
  FontWeight weight, {
  Color color = _white,
  double height = 1,
  int? maxLines,
  required double width,
}) => TextPainter(
  text: TextSpan(
    text: text,
    style: TextStyle(
      fontFamily: 'Inter',
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
    ),
  ),
  textAlign: TextAlign.center,
  textDirection: TextDirection.ltr,
  maxLines: maxLines,
  ellipsis: maxLines == null ? null : '…',
)..layout(maxWidth: width);

/// Самый крупный кегль, при котором текст помещается в [maxLines] строк.
TextPainter _fit(
  String text, {
  required double from,
  required double to,
  required FontWeight weight,
  required double width,
  required int maxLines,
  double height = 1,
  Color color = _white,
}) {
  for (var size = from; ; size -= 2) {
    final painter = _text(
      text,
      size,
      weight,
      width: width,
      maxLines: maxLines,
      height: height,
      color: color,
    );
    if (!painter.didExceedMaxLines || size <= to) return painter;
    painter.dispose();
  }
}

/// ПАЙК | логотип и название компании — одной строкой по центру.
void _drawLogos(Canvas canvas, String company, ui.Image? logo) {
  const y = 290.0;
  const mark = 96.0;
  const gap = 24.0;
  const split = 44.0;
  final payk = _text('ПАЙК', 54, FontWeight.w800, width: 960);
  final paykW = mark + gap + payk.width;
  final logoW = logo == null ? 0.0 : mark + gap;
  final name = _fit(
    company,
    from: 46,
    to: 26,
    weight: FontWeight.w700,
    width: 960 - paykW - split * 2 - logoW,
    maxLines: 1,
  );
  var x = _cx - (paykW + split * 2 + logoW + name.width) / 2;

  canvas
    ..save()
    ..translate(x, y - mark / 2)
    ..scale(mark / paykMarkBounds.width)
    ..translate(-paykMarkBounds.left, -paykMarkBounds.top)
    ..drawPath(paykMarkPath(), Paint()..color = _white)
    ..restore();
  payk.paint(canvas, Offset(x + mark + gap, y - payk.height / 2));
  x += paykW + split;

  canvas.drawRect(
    Rect.fromLTWH(x - 1, y - 36, 2, 72),
    Paint()..color = _white.withValues(alpha: 0.35),
  );
  x += split;

  if (logo != null) {
    final box = Rect.fromLTWH(x, y - mark / 2, mark, mark);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(box, const Radius.circular(24)))
      ..drawRect(box, Paint()..color = _white);
    paintImage(canvas: canvas, rect: box, image: logo, fit: BoxFit.contain);
    canvas.restore();
    x += logoW;
  }
  name.paint(canvas, Offset(x, y - name.height / 2));
  payk.dispose();
  name.dispose();
}

/// Фон, логотипы, имя и текст: рисуются один раз, кадры кладут поверх алмаз.
ui.Picture buildBirthdayScene({
  required String name,
  required String text,
  required String company,
  ui.Image? logo,
}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final all = Offset.zero & birthdayCardSize;
  canvas
    ..drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A21A5), Color(0xFF372CD2), Color(0xFF150F52)],
          stops: [0, 0.45, 1],
        ).createShader(all),
    )
    ..drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(_cx, _gemY),
          720,
          const [Color(0x9EB0A8FF), Color(0x477A6FF6), Color(0x007A6FF6)],
          const [0, 0.45, 1],
        ),
    );
  _drawLogos(canvas, company, logo);

  final title = _fit(
    name,
    from: 116,
    to: 56,
    weight: FontWeight.w800,
    width: 920,
    maxLines: 1,
  );
  // Базовая линия имени — на 1272, как в вебе.
  final top =
      1272 - title.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  title.paint(canvas, Offset(_cx - title.width / 2, top));
  final body = _fit(
    text,
    from: 50,
    to: 34,
    weight: FontWeight.w500,
    width: 860,
    maxLines: 6,
    height: 1.42,
    color: _white.withValues(alpha: 0.92),
  );
  body.paint(canvas, Offset(_cx - body.width / 2, top + title.height + 30));
  title.dispose();
  body.dispose();
  return recorder.endRecording();
}

// ------------------------------------------------------------------- алмаз

typedef _P3 = (double, double, double);

const _eighth = math.pi / 4;

_P3 _ring(double r, double y, num i, [double shift = 0]) {
  final a = (i + shift) * _eighth;
  return (r * math.sin(a), y, r * math.cos(a));
}

/// Грани круглой огранки: площадка, корона и павильон. Повторяются через 45°.
final List<List<_P3>> _facets = () {
  _P3 table(int i) => _ring(0.55, 0.4, i);
  _P3 crown(int i) => _ring(0.8, 0.24, i, 0.5);
  _P3 girdle(int i) => _ring(1, 0, i / 2);
  _P3 pavilion(int i) => _ring(0.44, -0.5, i, 0.5);
  const culet = (0.0, -0.92, 0.0);
  return [
    [for (var i = 0; i < 8; i++) table(i)],
    for (var i = 0; i < 8; i++) ...[
      [table(i), table(i + 1), crown(i)],
      [table(i), crown(i), girdle(2 * i), crown(i - 1)],
      [crown(i), girdle(2 * i), girdle(2 * i + 1)],
      [crown(i), girdle(2 * i + 1), girdle(2 * i + 2)],
      [pavilion(i), girdle(2 * i), girdle(2 * i + 1)],
      [pavilion(i), girdle(2 * i + 1), girdle(2 * i + 2)],
      [girdle(2 * i), pavilion(i), culet, pavilion(i - 1)],
    ],
  ];
}();

_P3 _unit(_P3 v) {
  final l = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
  return l == 0 ? v : (v.$1 / l, v.$2 / l, v.$3 / l);
}

/// Источники света: направление, «острота» блика и сила.
final List<(_P3, double, double)> _lights = [
  (_unit((-0.45, 0.75, 0.55)), 9, 1.1),
  (_unit((0.6, 0.55, 0.58)), 14, 0.95),
  (_unit((0.9, -0.1, 0.42)), 18, 0.8),
  (_unit((-0.75, -0.3, 0.6)), 14, 0.95),
  (_unit((0.3, -0.55, 0.78)), 26, 1.15),
];
const _deep = Color(0xFF4638CC);
const _ice = Color(0xFFBCCBFF);
final double _cosT = math.cos(0.34);
final double _sinT = math.sin(0.34);

void _drawGem(Canvas canvas, double phase) {
  final angle = phase * 2 * _eighth;
  final c = math.cos(angle);
  final s = math.sin(angle);
  final top = _gemY + 62 + math.sin(phase * math.pi * 2) * 12;
  _P3 turn(_P3 p) {
    final rx = p.$1 * c + p.$3 * s;
    final rz = p.$3 * c - p.$1 * s;
    // Наклон к зрителю: видна площадка.
    return (rx, p.$2 * _cosT - rz * _sinT, p.$2 * _sinT + rz * _cosT);
  }

  final faces = <(List<_P3>, _P3)>[];
  for (final facet in _facets) {
    final pts = [for (final p in facet) turn(p)];
    final (a, b, d) = (pts[0], pts[1], pts[2]);
    final (ux, uy, uz) = (b.$1 - a.$1, b.$2 - a.$2, b.$3 - a.$3);
    final (vx, vy, vz) = (d.$1 - a.$1, d.$2 - a.$2, d.$3 - a.$3);
    var n = _unit((uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx));
    var (mx, my, mz) = (0.0, 0.0, 0.0);
    for (final p in pts) {
      mx += p.$1 / pts.length;
      my += p.$2 / pts.length;
      mz += p.$3 / pts.length;
    }
    // Наружу — от середины камня.
    if (n.$1 * mx + n.$2 * (my + 0.15 * _cosT) + n.$3 * mz < 0) {
      n = (-n.$1, -n.$2, -n.$3);
    }
    faces.add((pts, n));
  }

  void paint({required bool front}) {
    final fill = Paint();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..color = _white.withValues(alpha: front ? 0.55 : 0.18);
    for (final (pts, normal) in faces) {
      if ((normal.$3 > 0) != front) continue;
      final k = front ? 1 : -1;
      var light = 0.0;
      for (final (dir, sharp, power) in _lights) {
        final dot =
            k * (normal.$1 * dir.$1 + normal.$2 * dir.$2 + normal.$3 * dir.$3);
        light += power * math.pow(dot.clamp(0.0, 1.0), sharp);
      }
      final cold = Color.lerp(_deep, _ice, (0.1 + light * 1.5).clamp(0, 1))!;
      final color = Color.lerp(
        cold,
        _white,
        ((light - 0.42) * 1.9).clamp(0, 1),
      )!;
      fill.color = color.withValues(alpha: front ? 0.84 : 1);
      final path = Path()
        ..addPolygon([
          for (final p in pts) Offset(_cx + p.$1 * _gemR, top - p.$2 * _gemR),
        ], true);
      canvas
        ..drawPath(path, fill)
        ..drawPath(path, stroke);
    }
  }

  // Дальние грани просвечивают сквозь ближние.
  paint(front: false);
  paint(front: true);
}

/// Блики вокруг камня: место, размер, начало и сколько раз вспыхивают за круг.
const _sparks = <(double, double, double, double, int)>[
  (-0.62, -0.62, 74, 0.02, 1),
  (0.98, -0.78, 46, 0.35, 1),
  (0.7, 0.42, 58, 0.6, 1),
  (-1.16, 0.1, 40, 0.75, 1),
  (-0.78, 0.86, 34, 0.2, 2),
  (1.34, 0.06, 30, 0.12, 2),
  (0.2, -0.88, 32, 0.48, 2),
];

void _drawSparks(Canvas canvas, double phase) {
  for (final (dx, dy, size, start, times) in _sparks) {
    final wave = math.sin(((phase - start) * times + 1) * math.pi * 2);
    if (wave <= 0) continue;
    final k = wave * wave;
    final r = size * (0.55 + 0.45 * k);
    final x = _cx + dx * _gemR;
    final y = _gemY + dy * _gemR;
    canvas.drawPath(
      Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r),
      Paint()..color = _white.withValues(alpha: k),
    );
  }
}

/// Кадр открытки 1080×1920; [phase] — доля круга 0…1.
void drawBirthdayFrame(Canvas canvas, ui.Picture scene, double phase) {
  canvas.drawPicture(scene);
  _drawGem(canvas, phase);
  _drawSparks(canvas, phase);
}

/// Картинка открытки (PNG 1080×1920).
Future<Uint8List> birthdayPosterPng(ui.Picture scene) async {
  final recorder = ui.PictureRecorder();
  drawBirthdayFrame(Canvas(recorder), scene, birthdayCardPosterPhase);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    birthdayCardSize.width.toInt(),
    birthdayCardSize.height.toInt(),
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

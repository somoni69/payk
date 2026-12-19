import 'package:flutter/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// QR-код из чёрных квадратных модулей на сплошном фоне.
///
/// Геометрия повторяет `QrImageView` из qr_flutter один в один, отличается
/// только способ отрисовки:
/// - матрица кода считается один раз на строку данных, а не при каждой
///   перестройке (экран с кодом перестраивается каждую секунду);
/// - весь код рисуется одним контуром. qr_flutter рисует каждый тёмный модуль
///   отдельным прямоугольником, их несколько сотен, и видеокарта получает
///   столько же команд в каждом кадре, пока на экране что-то движется.
class PaykQrView extends StatefulWidget {
  const PaykQrView({
    super.key,
    required this.data,
    required this.size,
    this.backgroundColor = const Color(0xFFFFFFFF),
    this.semanticsLabel = 'qr code',
  });

  /// Строка, зашитая в код.
  final String data;

  /// Сторона квадрата, в который вписан код.
  final double size;

  final Color backgroundColor;

  /// Подпись для экранного диктора.
  final String semanticsLabel;

  @override
  State<PaykQrView> createState() => _PaykQrViewState();
}

class _PaykQrViewState extends State<PaykQrView> {
  /// `null`, если строку нельзя закодировать: тогда остаётся пустой квадрат.
  _QrShape? _shape;

  @override
  void initState() {
    super.initState();
    _shape = _QrShape.tryEncode(widget.data);
  }

  @override
  void didUpdateWidget(covariant PaykQrView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _shape = _QrShape.tryEncode(widget.data);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shape = _shape;
    return Semantics(
      label: widget.semanticsLabel,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: ColoredBox(
          color: widget.backgroundColor,
          child: shape == null ? null : CustomPaint(painter: _QrPainter(shape)),
        ),
      ),
    );
  }
}

/// Сторона опорного квадрата в модулях.
const int _finderModules = 7;

/// Матрица кода и собранный по ней контур.
class _QrShape {
  _QrShape._(this._image);

  /// Кодирует строку так же, как `QrImageView`: версия подбирается сама,
  /// уровень коррекции L. Возвращает `null`, если строка в код не помещается.
  static _QrShape? tryEncode(String data) {
    final result = QrValidator.validate(
      data: data,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.L,
    );
    final code = result.qrCode;
    if (!result.isValid || code == null) return null;
    try {
      return _QrShape._(QrImage(code));
    } on Exception catch (error, stack) {
      // Слишком длинную строку проверка выше пропускает: данные кода
      // собираются только при построении матрицы. Раньше такая ошибка вылетала
      // прямо при сборке экрана; теперь она так же попадает в журнал, но
      // вместо кода остаётся пустой квадрат, а экран цел.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'payk',
          context: ErrorDescription('while encoding a QR code'),
        ),
      );
      return null;
    }
  }

  final QrImage _image;

  double? _side;
  Path? _path;

  /// Контур кода, вписанного в квадрат со стороной [side].
  /// Собирается один раз и дальше только читается.
  Path pathFor(double side) {
    final cached = _path;
    if (cached != null && _side == side) return cached;
    _side = side;
    return _path = _build(side);
  }

  Path _build(double side) {
    final image = _image;
    final count = image.moduleCount;
    // Модуль округляется до половины логического пикселя, поэтому код может
    // оказаться чуть больше или меньше отведённого квадрата; он ставится по центру.
    final module = (side / count * 2).roundToDouble() / 2;
    final inset = (side - module * count) / 2;
    final far = inset + (count - _finderModules) * module;

    final path = Path();
    _addFinder(path, inset, inset, module);
    _addFinder(path, inset, far, module);
    _addFinder(path, far, inset, module);

    for (var x = 0; x < count; x++) {
      for (var y = 0; y < count; y++) {
        if (_isFinder(x, y, count) || !image.isDark(y, x)) continue;
        // Модуль на полпикселя заходит на тёмных соседей справа и снизу:
        // так между ними не остаётся светлых волосков.
        final overlapRight = x + 1 < count && image.isDark(y, x + 1) ? 0.5 : 0.0;
        final overlapBottom = y + 1 < count && image.isDark(y + 1, x) ? 0.5 : 0.0;
        path.addRect(
          Rect.fromLTWH(
            inset + x * module,
            inset + y * module,
            module + overlapRight,
            module + overlapBottom,
          ),
        );
      }
    }
    return path;
  }

  /// Три угла кода заняты опорными квадратами, модули там не рисуются.
  static bool _isFinder(int x, int y, int count) {
    final nearX = x < _finderModules;
    final nearY = y < _finderModules;
    final farX = x >= count - _finderModules;
    final farY = y >= count - _finderModules;
    return (nearX && nearY) || (farX && nearY) || (nearX && farY);
  }

  /// Опорный квадрат: рамка толщиной в модуль и точка 3×3 модуля по центру.
  static void _addFinder(Path path, double left, double top, double module) {
    final right = left + _finderModules * module;
    final bottom = top + _finderModules * module;
    path
      ..addRect(Rect.fromLTRB(left, top, right, bottom))
      // Вырез обходится в обратную сторону, поэтому внутри рамки остаётся пусто.
      ..moveTo(left + module, top + module)
      ..lineTo(left + module, bottom - module)
      ..lineTo(right - module, bottom - module)
      ..lineTo(right - module, top + module)
      ..close()
      ..addRect(
        Rect.fromLTWH(left + 2 * module, top + 2 * module, 3 * module, 3 * module),
      );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.shape);

  final _QrShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (side <= 0) return;
    canvas.drawPath(shape.pathFor(side), Paint()..color = const Color(0xFF000000));
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      !identical(oldDelegate.shape, shape);
}

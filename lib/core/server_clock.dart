import '../data/api/json_parse.dart';
import '../data/chats/chats_models.dart';
import 'format.dart';
import 'i18n/strings.dart';

/// Синхронизация часов с сервером (`server - device`), чтобы «подарок уже работает»
/// (`starts_at`) и остаток срока (`ends_at`) не зависели от неверных часов телефона.
class ServerClock {
  ServerClock._();

  static int _offsetMs = 0;

  /// Разбирает ISO-строку сервера в миллисекунды UTC (поддерживает строки без пояса как UTC).
  static int? parseServerDateMs(String? value) {
    if (value == null) return null;
    var text = value.trim().replaceFirst(' ', 'T');
    if (text.isEmpty) return null;
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) {
      text = '${text}T00:00:00Z';
    } else if (!RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false)
        .hasMatch(text)) {
      text = '${text}Z';
    }
    final dt = DateTime.tryParse(text);
    return dt?.toUtc().millisecondsSinceEpoch;
  }

  /// Запоминает сдвиг между временем сервера и часами устройства.
  static void noteServerTime(String? serverIso, {DateTime? receivedAt}) {
    final serverMs = parseServerDateMs(serverIso);
    if (serverMs == null) return;
    final localMs = (receivedAt ?? DateTime.now()).millisecondsSinceEpoch;
    final diff = serverMs - localMs;
    if (diff.abs() < 24 * 60 * 60 * 1000) {
      _offsetMs = diff;
    }
  }

  /// Запоминает сдвиг из уже распарсенного `DateTime` (например, `issued_at`).
  static void noteServerDateTime(DateTime? serverTime, {DateTime? receivedAt}) {
    if (serverTime == null) return;
    final localMs = (receivedAt ?? DateTime.now()).millisecondsSinceEpoch;
    final diff = serverTime.toUtc().millisecondsSinceEpoch - localMs;
    if (diff.abs() < 24 * 60 * 60 * 1000) {
      _offsetMs = diff;
    }
  }

  /// Текущее время по часам сервера (мс UTC).
  static int nowMs({DateTime? deviceNow}) {
    final localMs = (deviceNow ?? DateTime.now()).millisecondsSinceEpoch;
    return localMs + _offsetMs;
  }

  /// Текущее смещение (для тестов).
  static int get offsetMs => _offsetMs;

  /// Сброс смещения (для тестов).
  static void reset() {
    _offsetMs = 0;
  }
}

/// `ГГГГ-ММ-ДД` или ISO → `ДД.ММ.ГГГГ`.
String formatGiftDate(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.length == 10 && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) {
    final parts = trimmed.split('-');
    return '${parts[2]}.${parts[1]}.${parts[0]}';
  }
  final parsed = DateTime.tryParse(trimmed)?.toLocal();
  if (parsed == null) return trimmed;
  return formatShortDate(parsed);
}

/// `ГГГГ-ММ-ДД` → следующий день `ДД.ММ.ГГГГ` (день автобонуса после конца выбора).
String formatGiftNextDay(String value) {
  final day = DateTime.tryParse('${value.trim()}T12:00:00Z');
  if (day == null) return formatGiftDate(value);
  return formatShortDate(day.add(const Duration(days: 1)));
}

/// Проценты без лишних нулей: 20 → «20», 12.5 → «12,5».
String formatPercentNumber(double value) =>
    value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString().replaceAll('.', ',');

/// Подарок уже начал действовать (`now >= starts_at`).
bool isGiftStarted(GiftView gift, {int? nowMs}) {
  final startMs = ServerClock.parseServerDateMs(gift.startsAt) ?? 0;
  return (nowMs ?? ServerClock.nowMs()) >= startMs;
}

/// «2 дн. 5 ч» или «3 ч 12 мин» до `ends_at`.
String giftLeftText(String locale, GiftView gift, {int? nowMs}) {
  final endMs = ServerClock.parseServerDateMs(gift.endsAt) ?? 0;
  final current = nowMs ?? ServerClock.nowMs();
  final ms = endMs > current ? endMs - current : 0;
  final days = ms ~/ 86400000;
  final hours = (ms % 86400000) ~/ 3600000;
  final minutes = (ms % 3600000) ~/ 60000;
  if (days > 0) {
    return tr(locale, 'gifts.leftDays', {'d': '$days', 'h': '$hours'});
  }
  return tr(locale, 'gifts.leftHours', {'h': '$hours', 'm': '$minutes'});
}

/// Локализованное название варианта подарка (если нет на выбранном языке — запасной язык).
String giftOptionName({
  required String? nameTj,
  required String? nameRu,
  required String locale,
}) {
  final preferred = locale == 'tj' ? nameTj : nameRu;
  final fallback = locale == 'tj' ? nameRu : nameTj;
  final p = (preferred ?? '').trim();
  if (p.isNotEmpty) return p;
  return (fallback ?? '').trim();
}

/// Условие варианта подарка: «−300 смн при чеке от 400 смн», «При заказе от 150 смн», «Бесплатно».
String giftOptionTerms(String locale, GiftOption option) {
  if (option.type == 'item') {
    return option.minBill > 0
        ? tr(locale, 'gifts.optItem', {'min': formatMoneyAuto(option.minBill)})
        : tr(locale, 'gifts.optItemFree');
  }
  if (option.type == 'percent') {
    final p = formatPercentNumber(option.percent ?? 0);
    return option.minBill > 0
        ? tr(locale, 'gifts.optPercent', {
            'p': p,
            'min': formatMoneyAuto(option.minBill),
          })
        : tr(locale, 'gifts.optPercentAny', {'p': p});
  }
  return option.minBill > 0
      ? tr(locale, 'gifts.optAmount', {
          'amount': formatMoneyAuto(option.amount),
          'min': formatMoneyAuto(option.minBill),
        })
      : tr(locale, 'gifts.optAmountAny', {
          'amount': formatMoneyAuto(option.amount),
        });
}

/// Локализованная подпись статуса личного подарка.
/// Если [pickedAt] передан, для `picked` показывает «Получен ДД.ММ.ГГГГ», иначе «Получен».
String personalGiftStatusText(
  String locale,
  String status, {
  String? pickedAt,
}) {
  switch (status) {
    case 'picked':
      if (pickedAt != null && pickedAt.trim().isNotEmpty) {
        final dt = asDate(pickedAt).toLocal();
        return tr(locale, 'pgift.picked', {'date': formatShortDate(dt)});
      }
      return tr(locale, 'pgift.pickedShort');
    case 'expired':
      return tr(locale, 'pgift.expired');
    case 'cancelled':
      return tr(locale, 'pgift.cancelled');
    default:
      return tr(locale, 'pgift.sent');
  }
}

/// «Футболка белая, размер L» или «Футболка белая».
String personalGiftTitle(String locale, String name, String? size) {
  final trimmedSize = size?.trim() ?? '';
  if (trimmedSize.isEmpty) return name;
  return '$name, ${tr(locale, 'pgift.size', {'size': trimmedSize})}';
}

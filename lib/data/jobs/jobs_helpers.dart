import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../api/api_config.dart';

/// Иконка для каждой из 11 категорий вакансий.
IconData jobCategoryIcon(String code) => switch (code) {
  'seller' => Icons.shopping_bag_outlined,
  'cashier' => Icons.point_of_sale_rounded,
  'cook' => Icons.restaurant_rounded,
  'waiter' => Icons.room_service_outlined,
  'driver' => Icons.local_shipping_outlined,
  'warehouse' => Icons.inventory_2_outlined,
  'accountant' => Icons.calculate_outlined,
  'security' => Icons.verified_user_outlined,
  'cleaning' => Icons.cleaning_services_outlined,
  'admin' => Icons.manage_accounts_outlined,
  _ => Icons.work_outline_rounded,
};

/// Логотип компании: внешняя ссылка как есть, относительный путь — через `ApiConfig.url`.
String jobLogoUrl(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return '';
  return ApiConfig.url(value);
}

/// Подписанная ссылка на файл раздела (`/api/jobs-files/{id}?v=...&e=...&s=...`).
/// Дописывается к origin API без токена авторизации (действует 5 минут).
String jobFileUrl(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return '';
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  final apiUri = Uri.tryParse(ApiConfig.root);
  if (apiUri == null || !apiUri.hasScheme || apiUri.host.isEmpty) {
    return ApiConfig.url(value);
  }
  return apiUri.resolve(value).toString();
}

/// Ссылка Google Карт для перехода к точке вакансии.
String googleMapsUrl(double lat, double lng) {
  return 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
}

/// Ссылка «Поделиться» / «Приведи друга на работу».
String vacancyShareUrl(int vacancyId, String? referralCode) {
  final base = ApiConfig.loyaltyWebUrl.replaceAll(RegExp(r'/+$'), '');
  final code = referralCode?.trim().toUpperCase() ?? '';
  if (code.isEmpty) return '$base/v/$vacancyId';
  return '$base/v/$vacancyId?r=${Uri.encodeQueryComponent(code)}';
}

/// «Сегодня», «Вчера» или короткая дата (для карточек вакансий).
String jobPublishedLabel(
  String? rawIso, {
  required String todayLabel,
  required String yesterdayLabel,
  required String locale,
  DateTime? now,
}) {
  if (rawIso == null || rawIso.trim().isEmpty) return '';
  final dt = DateTime.tryParse(rawIso)?.toLocal();
  if (dt == null) return '';
  final ref = (now ?? DateTime.now()).toLocal();
  final d = dayKeyOf(dt);
  final t = dayKeyOf(ref);
  if (isSameCalendarDay(d, t)) return todayLabel;
  if (isSameCalendarDay(d, t.subtract(const Duration(days: 1)))) {
    return yesterdayLabel;
  }
  return formatShortDate(dt);
}

/// Время для списка чатов: сегодня — ЧЧ:ММ, раньше — короткая дата.
String jobChatWhen(String? rawIso, {required String locale, DateTime? now}) {
  if (rawIso == null || rawIso.trim().isEmpty) return '';
  final dt = DateTime.tryParse(rawIso)?.toLocal();
  if (dt == null) return '';
  final ref = (now ?? DateTime.now()).toLocal();
  if (isSameCalendarDay(dayKeyOf(dt), dayKeyOf(ref))) {
    return formatTimeOfDay(dt);
  }
  return formatShortDate(dt);
}

/// Формат ЧЧ:ММ для времени сообщения.
String formatTimeOfDay(DateTime dt) {
  final local = dt.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// Формат размера файла (`1,4 МБ` / `240 КБ`).
String formatFileSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} МБ';
  }
  final kb = (bytes / 1024).round().clamp(1, 999999);
  return '$kb КБ';
}

/// Формат секунд (`0:05`, `1:59`) для голосового.
String formatSeconds(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final m = safe ~/ 60;
  final s = (safe % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Формат телефона `+992 XX XXX XX XX` (для показа номера компании и своего номера).
String formatJobPhone(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 12 && digits.startsWith('992')) {
    return '+992 ${digits.substring(3, 5)} ${digits.substring(5, 8)} ${digits.substring(8, 10)} ${digits.substring(10, 12)}';
  }
  return raw.trim();
}

/// Возраст полных лет по дате `YYYY-MM-DD`. `null` при невалидной строке.
int? ageInYears(String? birthIso, {DateTime? today}) {
  if (birthIso == null || birthIso.trim().isEmpty) return null;
  final parts = birthIso.trim().split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  final now = today ?? DateTime.now();
  var age = now.year - y;
  if (now.month < m || (now.month == m && now.day < d)) age--;
  return age;
}

/// Сборка содержимого vCard 3.0 для «Сохранить в контакты».
String buildJobVcard({
  required String company,
  required String title,
  required String phone,
}) {
  String esc(String s) => s
      .replaceAll('\\', r'\\')
      .replaceAll('\n', r'\n')
      .replaceAll(',', r'\,')
      .replaceAll(';', r'\;');
  final name = '$company — $title';
  final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
  return [
    'BEGIN:VCARD',
    'VERSION:3.0',
    'FN:${esc(name)}',
    'N:${esc(name)};;;;',
    'ORG:${esc(company)}',
    'TITLE:${esc(title)}',
    'TEL;TYPE=WORK,VOICE:$cleanPhone',
    'END:VCARD',
    '',
  ].join('\r\n');
}

/// Сохраняет временный `.vcf` и открывает системное меню, чтобы сохранить контакт.
Future<bool> shareJobVcard({
  required String company,
  required String title,
  required String phone,
}) async {
  try {
    final dir = await getTemporaryDirectory();
    final safeName = '$company - $title'
        .replaceAll(RegExp(r'[\\/:*?"<>|]+'), ' ')
        .trim();
    final clipped = safeName.length > 60 ? safeName.substring(0, 60) : safeName;
    final file = File('${dir.path}/$clipped.vcf');
    await file.writeAsString(
      buildJobVcard(company: company, title: title, phone: phone),
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/vcard', name: '$clipped.vcf')],
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// Открыть звонилку (`tel:`).
Future<bool> launchPhoneDialer(String phone) async {
  final clean = phone.replaceAll(RegExp(r'[^\d+]'), '');
  if (clean.isEmpty) return false;
  final uri = Uri(scheme: 'tel', path: clean);
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Открыть внешнюю ссылку (Google Карты, PDF/файл).
Future<bool> launchExternalUrl(String rawUrl) async {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Запрос координат клиента — только по нажатию «Рядом со мной».
Future<({double lat, double lng})?> requestUserLocation() async {
  try {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 10),
      ),
    );
    return (lat: pos.latitude, lng: pos.longitude);
  } catch (_) {
    return null;
  }
}

/// Проверка, является ли файл изображением по расширению/MIME.
bool isImageFileName(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.heic') ||
      lower.endsWith('.heif');
}

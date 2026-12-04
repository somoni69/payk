import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'jobs_models.dart';

/// Хранилище перехода по ссылке «Приведи друга на работу» (`/v/{id}?r={code}`):
/// код помним 30 дней и отправляем на сервер (`POST /jobs/ref`) после входа или регистрации.
class JobRefStorage {
  JobRefStorage._();

  static const _storageKey = 'payk.jobRef';
  static const Duration ttl = Duration(days: 30);
  static const Duration redirectWindow = Duration(hours: 24);

  /// Первый переход по ссылке на эту вакансию с тем же кодом не продлевает TTL.
  static Future<void> save(
    int vacancyId,
    String code, {
    DateTime? now,
  }) async {
    final trimmed = code.trim().toUpperCase();
    final prev = await read(now: now);
    if (prev != null && prev.vacancyId == vacancyId && prev.code == trimmed) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final item = JobRef(
        vacancyId: vacancyId,
        code: trimmed,
        atMs: (now ?? DateTime.now()).millisecondsSinceEpoch,
      );
      await prefs.setString(_storageKey, jsonEncode(item.toJson()));
    } catch (_) {}
  }

  static Future<JobRef?> read({DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final ref = JobRef.fromJson(
        decoded.map((k, v) => MapEntry(k.toString(), v)),
      );
      if (ref.vacancyId <= 0) return null;
      final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
      if (currentMs - ref.atMs > ttl.inMilliseconds) {
        await prefs.remove(_storageKey);
        return null;
      }
      return ref;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey);
    } catch (_) {}
  }

  static bool shouldRedirect(JobRef ref, {DateTime? now}) {
    final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return currentMs - ref.atMs < redirectWindow.inMilliseconds;
  }
}

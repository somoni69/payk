import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

Future<void>? _startup;

/// Начинает готовить Firebase при запуске приложения и сразу возвращает
/// управление: первый кадр его не ждёт.
void startFirebase() {
  _startup ??= _initialize();
}

/// Завершается, когда попытка из [startFirebase] закончилась, успехом или
/// ошибкой. Если её не начинали, завершается сразу.
Future<void> firebaseStartupSettled() => _startup ?? Future<void>.value();

Future<void> _initialize() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('[Firebase] Init error or skipped on this platform: $e');
  }
}

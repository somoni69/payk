import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/payk_app.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ориентация и Firebase готовятся параллельно, чтобы первый кадр появился раньше.
  await Future.wait<void>([
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    _initFirebase(),
  ]);

  runApp(const ProviderScope(child: PaykApp()));
}

Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('[Firebase] Init error or skipped on this platform: $e');
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/payk_app.dart';
import 'core/firebase_bootstrap.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final orientation = SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  // Firebase нужен только пуш-уведомлениям. Они настраиваются после первого
  // кадра и сами дожидаются его готовности, поэтому первый кадр его не ждёт.
  startFirebase();
  await orientation;

  runApp(const ProviderScope(child: PaykApp()));
}

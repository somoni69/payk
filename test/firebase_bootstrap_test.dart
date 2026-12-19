import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk/core/firebase_bootstrap.dart';
import 'package:payk/core/notifications/push_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('push setup waits for the Firebase attempt started at launch', () async {
    // Запросы к платформе за готовностью Firebase остаются без ответа,
    // пока тест их не отпустит.
    final requests = <Completer<ByteData?>>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.allMessagesHandler = (channel, handler, message) {
      if (!channel.contains('FirebaseCoreHostApi.initializeCore')) {
        return handler?.call(message);
      }
      final request = Completer<ByteData?>();
      requests.add(request);
      return request.future;
    };
    addTearDown(() => messenger.allMessagesHandler = null);

    final logs = <String>[];
    final printLog = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = printLog);

    // Пока запуск ничего не начинал, ждать нечего.
    await firebaseStartupSettled();
    expect(requests, isEmpty);

    startFirebase();
    startFirebase();
    await pumpEventQueue();
    expect(
      requests,
      hasLength(1),
      reason: 'a repeated start must not begin a second attempt',
    );

    var pushSetupDone = false;
    unawaited(
      PushNotificationService.instance.initialize().then(
        (_) => pushSetupDone = true,
      ),
    );
    await pumpEventQueue();
    expect(
      requests,
      hasLength(1),
      reason: 'push setup must not race the attempt in flight',
    );
    expect(pushSetupDone, isFalse);

    // Платформа не ответила: попытка при запуске не удалась,
    // об этом одна строка в журнале.
    requests[0].complete(null);
    await pumpEventQueue();
    expect(
      logs.where((line) => line.startsWith('[Firebase] Init error')),
      hasLength(1),
    );

    // После неё пуши пробуют сами, как и раньше, и без Firebase тихо отступают.
    expect(requests, hasLength(2));
    expect(pushSetupDone, isFalse);
    requests[1].complete(null);
    await pumpEventQueue();
    expect(pushSetupDone, isTrue);
    expect(
      logs.where(
        (line) => line.startsWith('[PushNotificationService] Firebase init note'),
      ),
      hasLength(1),
    );
  });
}

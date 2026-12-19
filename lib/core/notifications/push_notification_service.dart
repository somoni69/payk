import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../firebase_options.dart';
import '../firebase_bootstrap.dart';
import '../theme/payk_colors.dart';

void _log(String message) {
  if (kDebugMode) debugPrint(message);
}

/// Фоновый обработчик сообщений (должен быть функцией верхнего уровня)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (_) {}
  _log('[PushNotificationService] Background message: ${message.messageId}');
}

/// Сервис управления пуш-уведомлениями (FCM + Local Notifications)
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _defaultChannel =
      AndroidNotificationChannel(
    'payk_notifications',
    'Payk Уведомления',
    description: 'Уведомления о бонусах, транзакциях и новостях программы лояльности',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  bool _isInitialized = false;
  String? _fcmToken;
  void Function(String route)? _onNotificationTap;
  VoidCallback? _onForegroundMessage;
  void Function(Map<String, dynamic> data)? _onForegroundData;
  bool Function(Map<String, dynamic> data)? _shouldSuppressForegroundBanner;

  String? get fcmToken => _fcmToken;

  /// Настройка дополнительных обработчиков foreground-данных (например,
  /// подавление баннера активного чата вакансий и обновление его сообщений).
  void configureForegroundHandlers({
    void Function(Map<String, dynamic> data)? onForegroundData,
    bool Function(Map<String, dynamic> data)? shouldSuppressForegroundBanner,
  }) {
    _onForegroundData = onForegroundData ?? _onForegroundData;
    _shouldSuppressForegroundBanner =
        shouldSuppressForegroundBanner ?? _shouldSuppressForegroundBanner;
  }

  /// Инициализация Firebase и push-уведомлений
  Future<void> initialize({
    void Function(String route)? onNotificationTap,
    Future<void> Function(String token)? onTokenUpdate,
    VoidCallback? onForegroundMessage,
  }) async {
    _onNotificationTap = onNotificationTap ?? _onNotificationTap;
    _onForegroundMessage = onForegroundMessage ?? _onForegroundMessage;
    if (_isInitialized) return;

    // 1. Проверяем доступность Firebase в текущем окружении (в тестах или без плагина пропускаем безопасно)
    try {
      // Firebase начинают готовить при запуске приложения, не задерживая первый
      // кадр. Сначала дожидаемся той попытки, чтобы не начинать вторую поверх неё.
      await firebaseStartupSettled();
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (e) {
      _log('[PushNotificationService] Firebase init note: $e');
      return;
    }

    try {
      // 2. Фоновый обработчик сообщений
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // 3. Запрос разрешений у пользователя
      await _requestPermissions();

      // 4. Настройка локальных уведомлений для показа поверх приложения (Foreground)
      await _setupLocalNotifications();

      // 5. Обработка уведомлений в Foreground (когда приложение открыто)
      _listenForegroundMessages();

      // 6. Обработка клика по уведомлению (фоновое или закрытое приложение)
      await _setupInteractedMessage();

      // 7. Получение FCM-токена и подписка на топик
      await _setupTokenAndTopics(onTokenUpdate);

      _isInitialized = true;
      _log('[PushNotificationService] Initialized successfully');
    } catch (e) {
      _log('[PushNotificationService] Setup skipped or failed: $e');
    }
  }

  /// Запрос разрешений
  Future<void> _requestPermissions() async {
    final settings = await _fcm.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    _log(
      '[PushNotificationService] Authorization status: ${settings.authorizationStatus}',
    );

    // Для iOS включаем показ баннеров при открытом приложении
    await _fcm.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  /// Инициализация канала и плагина локальных уведомлений
  Future<void> _setupLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@drawable/ic_notification');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) {
        _onNotificationTap?.call(_normalizeRoute(response.payload));
      },
    );

    // Создаем канал уведомлений на Android
    final androidImplementation =
        _localNotifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidImplementation?.createNotificationChannel(_defaultChannel);
  }

  /// Прослушивание входящих сообщений при открытом приложении
  void _listenForegroundMessages() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      _log('[PushNotificationService] Foreground message: ${message.data}');
      _onForegroundMessage?.call();
      _onForegroundData?.call(message.data);

      final suppressed =
          _shouldSuppressForegroundBanner?.call(message.data) ?? false;
      if (suppressed) return;

      final notification = message.notification;
      final title = notification?.title ?? _stringData(message.data['title']);
      final body = notification?.body ?? _stringData(message.data['body']);
      final route = resolvePushRoute(message.data);

      // На iOS системный баннер с notification-полями уже показывает сам FCM
      // (setForegroundNotificationPresentationOptions), поэтому локальное
      // уведомление рисуем только на Android или для data-only сообщений.
      final shouldShowLocal =
          (title != null || body != null) &&
          (defaultTargetPlatform == TargetPlatform.android ||
              notification == null);

      if (shouldShowLocal) {
        _localNotifications.show(
          id: message.messageId?.hashCode ?? notification?.hashCode ?? message.hashCode,
          title: title ?? 'Payk',
          body: body,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _defaultChannel.id,
              _defaultChannel.name,
              channelDescription: _defaultChannel.description,
              importance: Importance.max,
              priority: Priority.high,
              icon: '@drawable/ic_notification',
              color: PaykColors.primary,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          payload: route,
        );
      }
    });
  }

  /// Обработка клика по пушу (из трея / фонового состояния)
  Future<void> _setupInteractedMessage() async {
    var handledInitial = false;

    // 1. Приложение было закрыто и открыто по клику на FCM-уведомление
    final initialMessage = await _fcm.getInitialMessage();
    if (initialMessage != null) {
      handledInitial = true;
      _handleMessageClick(initialMessage);
    }

    // 2. Приложение было выгружено и открыто по клику на локальное уведомление
    if (!handledInitial) {
      try {
        final launchDetails =
            await _localNotifications.getNotificationAppLaunchDetails();
        if (launchDetails?.didNotificationLaunchApp == true) {
          final payload = launchDetails?.notificationResponse?.payload;
          _onNotificationTap?.call(_normalizeRoute(payload));
        }
      } catch (e) {
        _log('[PushNotificationService] Launch details error: $e');
      }
    }

    // 3. Приложение было в фоне и открыто по клику на уведомление
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageClick);
  }

  void _handleMessageClick(RemoteMessage message) {
    _log('[PushNotificationService] Notification opened: ${message.data}');
    final route = resolvePushRoute(message.data);
    _onNotificationTap?.call(route);
  }

  /// Относится ли пуш к чату с магазином (`store_chat` или поздравление/паспорт `bday_*`).
  static bool isStoreChatPush(Map<String, dynamic> data) {
    final kind = _stringData(data['kind']);
    if (kind == null) return false;
    return kind == 'store_chat' || kind.startsWith('bday_');
  }

  /// Определяет экран для перехода по `data` пуша: явный `route` (если задан
  /// конкретный путь, отличный от общего `/notifications`), иначе по `kind`.
  static String resolvePushRoute(Map<String, dynamic> data) {
    final explicit = _stringData(data['route']);
    if (explicit != null &&
        explicit.startsWith('/') &&
        !explicit.startsWith('//') &&
        explicit != '/notifications') {
      return explicit;
    }
    final kind = _stringData(data['kind']);
    switch (kind) {
      case 'store_chat':
        final threadId = _stringData(data['thread_id']);
        return (threadId != null && int.tryParse(threadId) != null)
            ? '/chats/$threadId'
            : '/chats';
      case 'raffle_code':
      case 'raffle_bulk':
      case 'raffle_win':
        return '/raffles';
      case 'size_flash':
      case 'size_new':
        return '/size-offers';
      case 'referral_bonus':
        return '/friends';
      case 'job_status':
      case 'job_invite':
      case 'job_reminder':
        return '/jobs/applications';
      case 'job_chat':
        final threadId = _stringData(data['thread_id']);
        return (threadId != null && int.tryParse(threadId) != null)
            ? '/jobs/chat/$threadId'
            : '/jobs/chats';
      case 'job_new':
        final vacancyId = _stringData(data['vacancy_id']);
        return (vacancyId != null && int.tryParse(vacancyId) != null)
            ? '/jobs/$vacancyId'
            : '/jobs';
      case 'job_bonus':
      case 'job_ref_bonus':
        return '/history';
      case 'purchase_earn':
      case 'purchase_earn_burn':
      case 'purchase_burn':
      case 'purchase_return':
        final billId = _stringData(data['bill_id']);
        if (billId != null && int.tryParse(billId) != null) {
          final focus = kind == 'purchase_return' ? '?focus=returns' : '';
          return '/history/receipt/$billId$focus';
        }
        return _normalizeRoute(explicit);
      default:
        if (kind != null && kind.startsWith('bday_')) {
          final threadId = _stringData(data['thread_id']);
          return (threadId != null && int.tryParse(threadId) != null)
              ? '/chats/$threadId'
              : '/chats';
        }
        return _normalizeRoute(explicit);
    }
  }

  static String _normalizeRoute(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty || !trimmed.startsWith('/') || trimmed.startsWith('//')) {
      return '/notifications';
    }
    return trimmed;
  }

  static String? _stringData(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// Получение FCM-токена устройства и подписка на broadcast-топики.
  /// getToken — регистрационный токен для отправки. onRegistered в Messaging 17
  /// отдаёт идентификатор установки, им пуш не послать.
  Future<void> _setupTokenAndTopics(
    Future<void> Function(String token)? onTokenUpdate,
  ) async {
    Future<void> publish(String? token) async {
      if (token == null || token.isEmpty) return;
      _fcmToken = token;
      _log('[PushNotificationService] FCM token ready (${token.length})');
      await onTokenUpdate?.call(token);
    }

    // onRegistered отдаёт идентификатор установки, а не токен отправки.
    // ignore: deprecated_member_use
    _fcm.onTokenRefresh.listen((token) {
      publish(token);
    });

    try {
      // ignore: deprecated_member_use
      await publish(await _fcm.getToken());
    } catch (e) {
      _log('[PushNotificationService] Error reading FCM token: $e');
    }

    try {
      await _fcm.subscribeToTopic('all');
      _log('[PushNotificationService] Subscribed to topic "all"');
    } catch (e) {
      _log('[PushNotificationService] Subscribe to topic error: $e');
    }
  }

  /// Ручная подписка на топик
  Future<void> subscribeToTopic(String topic) async {
    try {
      await _fcm.subscribeToTopic(topic);
    } catch (e) {
      _log('[PushNotificationService] Failed to subscribe to $topic: $e');
    }
  }

  /// Отписка от топика
  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await _fcm.unsubscribeFromTopic(topic);
    } catch (e) {
      _log('[PushNotificationService] Failed to unsubscribe from $topic: $e');
    }
  }
}

/// Провайдер для сервиса пуш-уведомлений
final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  return PushNotificationService.instance;
});

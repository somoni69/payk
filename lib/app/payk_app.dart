import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/locale_controller.dart';
import '../core/notifications/push_notification_service.dart';
import '../core/theme/payk_colors.dart';
import '../core/theme/payk_theme.dart';
import '../data/chats/chats_providers.dart';
import '../data/jobs/job_ref_storage.dart';
import '../data/jobs/jobs_providers.dart';
import '../data/providers.dart';
import '../features/auth/splash_screen.dart';
import '../features/code/pending_payment_host.dart';
import 'router.dart';

class PaykApp extends ConsumerStatefulWidget {
  const PaykApp({super.key});

  @override
  ConsumerState<PaykApp> createState() => _PaykAppState();
}

class _PaykAppState extends ConsumerState<PaykApp> with WidgetsBindingObserver {
  String? _pendingNotificationRoute;
  String? _sentTimezone;
  var _flushScheduled = false;
  var _wentToBackground = false;
  late final ReferralService _referralService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _referralService = ref.read(referralServiceProvider);
    _referralService.pendingVacancyLinkListenable.addListener(
      _handleIncomingVacancyLink,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(jobsStateProvider);
      if (!kIsWeb) {
        _initNotifications();
        _referralService.initialize().ignore();
      }
      _handleIncomingVacancyLink();
      _redeemPendingJobRef();
      _syncDeviceTimezone();
    });
  }

  /// Отправляет IANA часовой пояс телефона серверу один раз за сессию (ошибки молча).
  Future<void> _syncDeviceTimezone() async {
    if (!mounted) return;
    final session = ref.read(sessionProvider);
    if (!session.ready || !session.loggedIn) return;
    try {
      final info = await _referralService.collectDeviceInfo();
      final tz = info?.timezone?.trim();
      if (tz == null || tz.isEmpty || tz == _sentTimezone) return;
      _sentTimezone = tz;
      await ref.read(loyaltyApiProvider).updateMe({'timezone': tz});
    } catch (_) {
      _sentTimezone = null;
    }
  }

  @override
  void dispose() {
    _referralService.pendingVacancyLinkListenable.removeListener(
      _handleIncomingVacancyLink,
    );
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _handleIncomingVacancyLink() {
    if (!mounted) return;
    final link = _referralService.consumePendingVacancyLink();
    if (link == null) return;
    final session = ref.read(sessionProvider);
    final router = ref.read(routerProvider);
    if (session.loggedIn) {
      if (link.referralCode != null && link.referralCode!.length >= 3) {
        ref
            .read(jobsApiProvider)
            .sendRef(link.vacancyId, link.referralCode!)
            .catchError((_) {});
      }
      JobRefStorage.clear().ignore();
      final target = '/jobs/${link.vacancyId}';
      if (ref.read(splashFinishedProvider)) {
        if (router.state.matchedLocation != target) {
          router.push(target);
        }
      } else {
        _pendingNotificationRoute = target;
      }
      return;
    }
    final query = link.referralCode != null
        ? '?r=${Uri.encodeQueryComponent(link.referralCode!)}'
        : '';
    final target = '/v/${link.vacancyId}$query';
    if (router.state.matchedLocation != '/v/${link.vacancyId}') {
      router.go(target);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wentToBackground = true;
      return;
    }
    if (state == AppLifecycleState.resumed && _wentToBackground) {
      _wentToBackground = false;
      if (!mounted) return;
      ref.invalidate(jobsStateProvider);
      if (!ref.read(sessionProvider).loggedIn) return;
      ref.invalidate(meProvider);
      ref.invalidate(rafflesPreviewProvider);
      ref.invalidate(rafflesProvider);
      ref.invalidate(messagesProvider);
      _syncDeviceTimezone();
    }
  }

  Future<void> _redeemPendingJobRef() async {
    if (!mounted) return;
    final session = ref.read(sessionProvider);
    if (!session.ready || !session.loggedIn) return;
    final pending = await JobRefStorage.read();
    if (pending == null || !mounted) return;
    await JobRefStorage.clear();
    if (pending.code.length >= 3) {
      ref
          .read(jobsApiProvider)
          .sendRef(pending.vacancyId, pending.code)
          .catchError((_) {});
    }
    if (!mounted) return;
    if (JobRefStorage.shouldRedirect(pending)) {
      final target = '/jobs/${pending.vacancyId}';
      if (ref.read(splashFinishedProvider)) {
        final router = ref.read(routerProvider);
        if (router.state.matchedLocation != target) {
          router.push(target);
        }
      } else {
        _pendingNotificationRoute ??= target;
      }
    }
  }

  void _initNotifications() {
    final push = ref.read(pushNotificationServiceProvider);
    push.configureForegroundHandlers(
      onForegroundData: _handleForegroundPushData,
      shouldSuppressForegroundBanner: _shouldSuppressForegroundBanner,
    );
    push.initialize(
      onNotificationTap: _handleNotificationTap,
      onForegroundMessage: _refreshNotificationData,
      onTokenUpdate: (token) async {
        try {
          if (ref.read(sessionProvider).loggedIn) {
            await ref.read(loyaltyApiProvider).updateMe({
              'fcm_token': token,
            });
          }
        } catch (_) {}
      },
    );
  }

  bool _shouldSuppressForegroundBanner(Map<String, dynamic> data) {
    final threadId = int.tryParse(data['thread_id']?.toString() ?? '');
    if (threadId == null) return false;
    if (data['kind']?.toString() == 'job_chat') {
      return ref.read(activeJobChatThreadIdProvider) == threadId;
    }
    if (PushNotificationService.isStoreChatPush(data)) {
      return ref.read(activeStoreChatThreadIdProvider) == threadId;
    }
    return false;
  }

  void _handleForegroundPushData(Map<String, dynamic> data) {
    if (!mounted) return;
    final threadId = int.tryParse(data['thread_id']?.toString() ?? '');
    if (threadId == null) return;
    if (data['kind']?.toString() == 'job_chat') {
      if (ref.read(activeJobChatThreadIdProvider) == threadId) {
        ref.read(jobChatRefreshTickProvider.notifier).bump();
      }
      return;
    }
    if (PushNotificationService.isStoreChatPush(data)) {
      if (ref.read(activeStoreChatThreadIdProvider) == threadId) {
        ref.read(storeChatRefreshTickProvider.notifier).bump();
      }
    }
  }

  void _refreshNotificationData() {
    if (!mounted || !ref.read(sessionProvider).loggedIn) return;
    ref.invalidate(messagesProvider);
    ref.invalidate(meProvider);
    ref.invalidate(rafflesProvider);
    ref.invalidate(rafflesPreviewProvider);
  }

  void _handleNotificationTap(String route) {
    if (!mounted) return;
    final target = route.startsWith('/') ? route : '/notifications';
    final session = ref.read(sessionProvider);
    final splashDone = ref.read(splashFinishedProvider);

    if (!session.ready || !splashDone || !session.loggedIn) {
      _pendingNotificationRoute = target;
      return;
    }

    _openNotificationRoute(target);
  }

  void _flushPendingNotification() {
    if (_pendingNotificationRoute == null || _flushScheduled || !mounted) {
      return;
    }
    final session = ref.read(sessionProvider);
    final splashDone = ref.read(splashFinishedProvider);
    if (!session.ready || !splashDone || !session.loggedIn) {
      return;
    }

    _flushScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _flushScheduled = false;
      if (!mounted) return;
      final currentSession = ref.read(sessionProvider);
      if (!currentSession.ready ||
          !currentSession.loggedIn ||
          !ref.read(splashFinishedProvider)) {
        return;
      }
      final target = _pendingNotificationRoute;
      if (target == null) return;
      _pendingNotificationRoute = null;
      _openNotificationRoute(target);
    });
  }

  void _openNotificationRoute(String target) {
    _refreshNotificationData();
    final router = ref.read(routerProvider);
    if (router.state.matchedLocation != target) {
      router.push(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, (prev, next) {
      if ((prev == null || !prev.loggedIn) && next.loggedIn) {
        final token = ref.read(pushNotificationServiceProvider).fcmToken;
        if (token != null) {
          ref.read(loyaltyApiProvider).updateMe({'fcm_token': token}).ignore();
        }
        _redeemPendingJobRef();
        _syncDeviceTimezone();
      }
      if (prev?.loggedIn == true && !next.loggedIn) {
        _pendingNotificationRoute = null;
        _sentTimezone = null;
      } else {
        _flushPendingNotification();
      }
    });

    ref.listen(splashFinishedProvider, (prev, next) {
      if (next) _flushPendingNotification();
    });

    // Как в Sabt: как только профиль загружен, тихо подгружаем «Операции» и «Чеки»,
    // чтобы эти экраны открывались сразу с данными.
    ref.listen(meProvider, (prev, next) {
      final firstLoad = next.hasValue && !(prev?.hasValue ?? false);
      if (!firstLoad || !ref.read(sessionProvider).loggedIn) return;
      // Розыгрыш и предложения для главной. Она сама запрашивает их, как только
      // получает профиль, но при холодном старте профиль приходит ещё под
      // заставкой: так главная открывается уже с ними, а не достраивается следом.
      ref.read(rafflesPreviewProvider.future).ignore();
      ref.read(sizeOffersPreviewProvider.future).ignore();
      ref.read(historyProvider.future).ignore();
      ref.read(receiptsCacheProvider.notifier).prefetch().ignore();
      ref.read(rulesProvider.future).ignore();
      ref.read(giftsCacheProvider.notifier).prefetch().ignore();
    });

    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Payk',
      theme: PaykTheme.light,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        final textClamped = MediaQuery.withClampedTextScaling(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.25,
          child: content,
        );
        final wrapped = PendingPaymentHost(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: textClamped,
          ),
        );

        if (!kIsWeb) {
          return wrapped;
        }

        return ColoredBox(
          color: PaykColors.frame,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: wrapped,
            ),
          ),
        );
      },
      locale: Locale(ref.watch(localeProvider) == 'tj' ? 'ru' : 'ru'),
      supportedLocales: const [Locale('ru'), Locale('tg')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

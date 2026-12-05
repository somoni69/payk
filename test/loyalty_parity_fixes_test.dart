import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:payk/app/router.dart';
import 'package:payk/core/i18n/strings.dart';
import 'package:payk/core/notifications/push_notification_service.dart';
import 'package:payk/data/api/api_client.dart';
import 'package:payk/data/api/loyalty_api.dart';
import 'package:payk/data/jobs/job_ref_storage.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/auth/splash_screen.dart';
import 'package:payk/features/history/receipt_detail_screen.dart';
import 'package:payk/features/legal/legal_screen.dart';
import 'package:payk/features/profile/profile_screen.dart';

Account _account({
  String? avatarUrl,
  String? email,
  String? city,
  String? birthDate,
  int? birthYear,
  bool birthDateLocked = false,
  double? dobBonus,
  GoogleLink? google,
}) {
  return Account(
    member: Member(
      firstName: 'Фарзод',
      lastName: 'Сомони',
      phone: '+992901234567',
      referralCode: 'SO-4654',
      avatarUrl: avatarUrl,
      email: email,
      city: city,
      birthDate: birthDate,
      birthYear: birthYear,
      birthDateLocked: birthDateLocked,
      dobBonus: dobBonus,
      google: google,
    ),
    wallet: const Wallet(
      status: 2,
      balance: 120,
      onHold: 0,
      debt: 0,
      spendMonth: 500,
      spendSupermarket: 300,
      spendClothes: 200,
      daysLeft: 12,
      keep: null,
      up: null,
      nextMonthStatus: 2,
      rates: ProgramRates(
        supermarket: Rate(earn: 0.02, burnCap: 0.15),
        clothes: Rate(earn: 0.05, burnCap: 0.25),
      ),
      todaySupermarket: 0,
      todayClothes: 0,
    ),
    store: 'Алмоси',
    programEnabled: true,
  );
}

class _TrackingLoyaltyApi extends LoyaltyApi {
  _TrackingLoyaltyApi()
    : super(
        ApiClient(
          readTokens: () => const TokenPair(accessToken: 'a', refreshToken: 'r'),
          writeTokens: (_, _) {},
          onExpired: () {},
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
      );

  var removeAvatarCalls = 0;
  final List<Map<String, dynamic>> patches = [];

  @override
  Future<void> removeAvatar() async {
    removeAvatarCalls++;
  }

  @override
  Future<void> updateMe(Map<String, dynamic> patch) async {
    patches.add(patch);
  }
}

class _LoggedInSession extends SessionController {
  @override
  SessionState build() => const SessionState(
    ready: true,
    onboardingSeen: true,
    accessToken: 'tok',
    refreshToken: 'ref',
  );
}

class _LoggedOutSession extends SessionController {
  @override
  SessionState build() => const SessionState(
    ready: true,
    onboardingSeen: true,
  );
}

class _DoneSplash extends SplashGate {
  @override
  bool build() => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Loyalty parity fixes (API, deep links, push, i18n)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('LoyaltyApi.removeAvatar sends DELETE /me/avatar and requestOtp sends locale', () async {
      final calls = <(String method, String path, String body)>[];
      final api = LoyaltyApi(
        ApiClient(
          readTokens: () => const TokenPair(accessToken: 'tok', refreshToken: 'ref'),
          writeTokens: (_, _) {},
          onExpired: () {},
          httpClient: MockClient((req) async {
            calls.add((req.method, req.url.path, req.body));
            if (req.url.path.endsWith('/otp')) {
              return http.Response(
                jsonEncode({'phone': '+992901234567', 'ttl': 300, 'resend_in': 60}),
                200,
              );
            }
            return http.Response('{}', 200);
          }),
        ),
      );

      await api.requestOtp('+992901234567', locale: 'tj');
      await api.removeAvatar();

      expect(calls[0].$1, 'POST');
      expect(jsonDecode(calls[0].$3), {'phone': '+992901234567', 'locale': 'tj'});
      expect(calls[1].$1, 'DELETE');
      expect(calls[1].$2, endsWith('/me/avatar'));
    });

    test('ReferralService parses /v/:id?r=:code, persists JobRefStorage, and exposes pending vacancy link', () async {
      final uri = Uri.parse('https://payk.tj/v/42?r=az-4821');
      final parsed = parseVacancyLinkFromUri(uri);
      expect(parsed, isNotNull);
      expect(parsed!.vacancyId, 42);
      expect(parsed.referralCode, 'AZ-4821');
      expect(parseReferralCodeFromUri(uri), 'AZ-4821');

      final service = ReferralService(
        readInitialLink: () async => null,
        readInstallReferrer: () async => null,
      );
      addTearDown(service.dispose);

      await service.captureLinkString('https://payk.tj/v/42?r=az-4821');
      expect(service.pendingCode, 'AZ-4821');

      final savedJobRef = await JobRefStorage.read();
      expect(savedJobRef, isNotNull);
      expect(savedJobRef!.vacancyId, 42);
      expect(savedJobRef.code, 'AZ-4821');

      final link = service.consumePendingVacancyLink();
      expect(link?.vacancyId, 42);
      expect(link?.referralCode, 'AZ-4821');
      expect(service.consumePendingVacancyLink(), isNull);
    });

    test('PushNotificationService.resolvePushRoute resolves purchase bill_id receipts', () {
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'purchase_earn',
          'bill_id': '77',
        }),
        '/history/receipt/77',
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'purchase_return',
          'bill_id': '77',
        }),
        '/history/receipt/77?focus=returns',
      );
    });

    test('New RU and TJ localization keys exist', () {
      for (final key in [
        'reg.emailInvalid',
        'legal.pdTitle',
        'legal.messagesTitle',
        'legal.soon',
        'details.changePhoto',
        'details.removePhoto',
        'details.photoRemoved',
        'edit.yearLocked',
        'edit.city',
        'edit.cityPh',
        'edit.dateAddHint',
        'edit.saveBonus',
      ]) {
        expect(tr('ru', key), isNot(key), reason: 'Missing RU key: $key');
        expect(tr('tj', key), isNot(key), reason: 'Missing TJ key: $key');
      }
    });
  });

  group('Loyalty parity fixes (Widgets & Router)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('ProfileDetailsScreen shows remove avatar button, Google badge, and edits email cleanly', (tester) async {
      final api = _TrackingLoyaltyApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            loyaltyApiProvider.overrideWithValue(api),
            meProvider.overrideWith(
              (_) async => _account(
                avatarUrl: 'https://payk.tj/avatars/abc.jpg',
                email: 'old@example.com',
                birthYear: 1995,
                dobBonus: 25,
                google: const GoogleLink(email: 'farzod@gmail.com'),
              ),
            ),
          ],
          child: const MaterialApp(home: ProfileDetailsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Кнопка удаления аватара видна и вызывает DELETE /me/avatar
      final removeBtn = find.byKey(const ValueKey('profile-photo-remove'));
      expect(removeBtn, findsOneWidget);
      await tester.tap(removeBtn);
      await tester.pumpAndSettle();
      expect(api.removeAvatarCalls, 1);

      // 2. Бейдж Google отображается в «Способах входа» детального профиля
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('details-method-google')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('details-method-google')), findsOneWidget);

      // 3. Редактирование email через шторку без отправки пустой birth_date
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('profile-edit-email-link')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('profile-edit-email-link')));
      await tester.pumpAndSettle();

      final emailField = find.byKey(const ValueKey('edit-email-field'));
      expect(emailField, findsOneWidget);
      await tester.enterText(emailField, 'not-an-email');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('edit-profile-save')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
      await tester.pumpAndSettle();
      expect(find.text('Проверьте электронную почту'), findsOneWidget);
      expect(api.patches, isEmpty);

      await tester.enterText(emailField, 'new@example.com');
      await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
      await tester.pumpAndSettle();

      expect(api.patches.length, 1);
      expect(api.patches.first['email'], 'new@example.com');
      expect(api.patches.first.containsKey('birth_date'), isFalse);
      expect(api.patches.first.containsKey('city'), isFalse);
    });

    testWidgets('ProfileDetailsScreen shows city, updates changed city, and clears to empty string', (tester) async {
      final parsed = Member.fromJson({
        'first_name': 'Азиз',
        'last_name': 'Каримов',
        'phone': '+992901234567',
        'referral_code': 'AZ-1111',
        'city': 'Душанбе',
      });
      expect(parsed.city, 'Душанбе');

      final api = _TrackingLoyaltyApi();
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('profile-city-edit'),
          overrides: [
            loyaltyApiProvider.overrideWithValue(api),
            meProvider.overrideWith((_) async => _account(city: 'Душанбе')),
          ],
          child: const MaterialApp(home: ProfileDetailsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Город отображается в карточке «Пользователь»
      expect(find.text('Город'), findsOneWidget);
      expect(find.text('Душанбе'), findsOneWidget);

      // Изменяем город в шторке редактирования
      await tester.tap(find.text('Изменить').first);
      await tester.pumpAndSettle();

      final cityField = find.byKey(const ValueKey('edit-city-field'));
      await tester.scrollUntilVisible(
        cityField,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.enterText(cityField, '  Бохтар  ');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('edit-profile-save')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
      await tester.pumpAndSettle();

      expect(api.patches.length, 1);
      expect(api.patches.first['city'], 'Бохтар');

      // Очистка города отправляет пустую строку ''
      await tester.tap(find.text('Изменить').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        cityField,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.enterText(cityField, '   ');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('edit-profile-save')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const ValueKey('edit-profile-save')));
      await tester.pumpAndSettle();

      expect(api.patches.length, 2);
      expect(api.patches.last['city'], '');
    });

    testWidgets('ReceiptDetailScreen displays line characteristic when present and hides when null', (tester) async {
      final view = ReceiptView.fromJson({
        'id': 501,
        'ts': '2026-12-05T10:15:00Z',
        'store': 'Алмоси',
        'format': 'CL',
        'number': '000501',
        'amount': 260.0,
        'paid_money': 260.0,
        'earn': 13.0,
        'burn': 0.0,
        'round': 0.0,
        'coupon': 0.0,
        'state': 'paid',
        'items_status': 'ok',
        'lines': [
          {
            'line_no': 1,
            'name': 'Джинсы мужские',
            'characteristic': '48 / синий',
            'qty': 1,
            'unit': 'шт',
            'price': 200.0,
            'amount': 200.0,
            'returned_qty': 0,
            'returned_amount': 0,
            'state': 'none',
            'estimated': false,
            'returned': false,
          },
          {
            'line_no': 2,
            'name': 'Футболка',
            'characteristic': null,
            'qty': 1,
            'unit': 'шт',
            'price': 60.0,
            'amount': 60.0,
            'returned_qty': 0,
            'returned_amount': 0,
            'state': 'none',
            'estimated': false,
            'returned': false,
          },
        ],
        'returns': [],
      });

      expect(view.lines[0].characteristic, '48 / синий');
      expect(view.lines[1].characteristic, isNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            receiptDetailProvider(501).overrideWith((_) async => view),
          ],
          child: const MaterialApp(home: ReceiptDetailScreen(receiptId: 501)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Джинсы мужские'), findsOneWidget);
      expect(find.byKey(const ValueKey('receipt-line-char-1')), findsOneWidget);
      expect(find.text('48 / синий'), findsOneWidget);
      expect(find.text('Футболка'), findsOneWidget);
      expect(find.byKey(const ValueKey('receipt-line-char-2')), findsNothing);
    });

    testWidgets('Router redirects /offers and /profile/sizes and serves /legal/pd without login', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('router-logged-in'),
          overrides: [
            sessionProvider.overrideWith(_LoggedInSession.new),
            splashFinishedProvider.overrideWith(_DoneSplash.new),
            meProvider.overrideWith((_) async => _account()),
            sizeOffersProvider.overrideWith((_) async => const <SizeOffer>[]),
            rafflesPreviewProvider.overrideWith((_) async => null),
            loyaltyApiProvider.overrideWithValue(_TrackingLoyaltyApi()),
          ],
          child: Consumer(
            builder: (context, ref, _) =>
                MaterialApp.router(routerConfig: ref.watch(routerProvider)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final inContainer = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      final router = inContainer.read(routerProvider);
      router.go('/offers?focus=9');
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/size-offers?focus=9',
      );

      router.go('/profile/sizes');
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.toString(),
        '/sizes',
      );

      // Неавторизованный доступ к /legal/pd работает без редиректа на /auth/phone
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('router-logged-out'),
          overrides: [
            sessionProvider.overrideWith(_LoggedOutSession.new),
            splashFinishedProvider.overrideWith(_DoneSplash.new),
          ],
          child: Consumer(
            builder: (context, ref, _) =>
                MaterialApp.router(routerConfig: ref.watch(routerProvider)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final guestContainer = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      guestContainer.read(routerProvider).go('/legal/pd');
      await tester.pumpAndSettle();

      expect(find.byType(LegalScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('legal-soon')), findsOneWidget);
    });
  });
}

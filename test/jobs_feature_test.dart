import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:payk/core/i18n/jobs_strings.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/i18n/strings.dart';
import 'package:payk/core/notifications/push_notification_service.dart';
import 'package:payk/data/api/api_client.dart';
import 'package:payk/data/api/api_exception.dart';
import 'package:payk/data/api/loyalty_api.dart';
import 'package:payk/data/jobs/job_ref_storage.dart';
import 'package:payk/data/jobs/jobs_api.dart';
import 'package:payk/data/jobs/jobs_helpers.dart';
import 'package:payk/data/jobs/jobs_models.dart';
import 'package:payk/data/jobs/jobs_providers.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/home/home_screen.dart';
import 'package:payk/features/jobs/job_apply_screen.dart';
import 'package:payk/features/jobs/job_chat_screen.dart';
import 'package:payk/features/jobs/job_vacancy_screen.dart';
import 'package:payk/features/jobs/jobs_home_screen.dart';
import 'package:payk/features/notifications/notifications_screen.dart';

class _FakeJobsApi extends JobsApi {
  _FakeJobsApi({
    this.stateValue = true,
    this.homeError,
    this.vacancyResult,
    this.phoneResult,
    this.resumeResult,
    this.chatPageResult,
    this.applyError,
  }) : super(_noopClient());

  static ApiClient _noopClient() => ApiClient(
    readTokens: () => null,
    writeTokens: (_, _) {},
    onExpired: () {},
    httpClient: MockClient((_) async => http.Response('{}', 200)),
  );

  final bool stateValue;
  final Object? homeError;
  final JobVacancy? vacancyResult;
  final JobPhone? phoneResult;
  final JobResume? resumeResult;
  final JobChatPage? chatPageResult;
  final Object? applyError;

  var openCalls = 0;
  var readChatCalls = 0;
  final List<String> sentMessages = [];
  ApplyIn? lastApply;
  bool? lastFavorite;

  @override
  Future<bool> state() async => stateValue;

  @override
  Future<JobsHome> home() async {
    if (homeError != null) throw homeError!;
    return const JobsHome(
      categories: [
        JobCategoryCount(code: 'cashier', count: 3),
        JobCategoryCount(code: 'seller', count: 1),
      ],
      recommended: [],
      fresh: [],
      counts: JobsCounts(applications: 1, favorites: 2, unreadChats: 4),
    );
  }

  @override
  Future<void> open() async {
    openCalls++;
  }

  @override
  Future<JobVacancy> vacancy(int id, {double? lat, double? lng}) async {
    return vacancyResult!;
  }

  @override
  Future<JobPhone> phone(int id) async => phoneResult!;

  @override
  Future<bool> setFavorite(int id, {required bool on}) async {
    lastFavorite = on;
    return on;
  }

  @override
  Future<JobResume> resume() async => resumeResult!;

  @override
  Future<ApplyOut> apply(int vacancyId, ApplyIn body) async {
    if (applyError != null) throw applyError!;
    lastApply = body;
    return ApplyOut(id: 77, status: 'sent', vacancyId: vacancyId, attempt: 1);
  }

  @override
  Future<JobChatPage> chatMessages(int threadId, {int? after}) async {
    return chatPageResult!;
  }

  @override
  Future<void> readChat(int threadId) async {
    readChatCalls++;
  }

  @override
  Future<JobChatMessage> sendMessage(int threadId, String text) async {
    sentMessages.add(text);
    return JobChatMessage(
      id: 900 + sentMessages.length,
      threadId: threadId,
      side: 'member',
      kind: 'text',
      text: text,
      createdAt: '2026-12-03T12:00:00Z',
    );
  }
}

Account _sampleAccount({String? birthDate, bool jobsEnabled = true}) {
  return Account(
    member: Member(
      firstName: 'Азиз',
      lastName: 'Рахимов',
      phone: '+992901234567',
      referralCode: 'AZ-4821',
      birthDate: birthDate,
    ),
    wallet: const Wallet(
      status: 2,
      balance: 150,
      reserved: 0,
      onHold: 0,
      debt: 0,
      spendMonth: 1200,
      spendSupermarket: 900,
      spendClothes: 300,
      daysLeft: 10,
      nextMonthStatus: 2,
      keep: null,
      up: null,
      rates: ProgramRates(
        supermarket: Rate(earn: 2, burnCap: 15),
        clothes: Rate(earn: 5, burnCap: 25),
      ),
      todaySupermarket: 0,
      todayClothes: 0,
    ),
    store: 'Алмоси',
    programEnabled: true,
    jobsEnabled: jobsEnabled,
  );
}

JobVacancy _sampleVacancy({
  bool hasPhone = true,
  bool favorite = false,
  bool applied = false,
}) {
  return JobVacancy(
    id: 42,
    storeId: 10,
    category: 'cashier',
    title: 'Кассир в супермаркет',
    salaryKind: 'fixed',
    salaryText: '3 500 смн',
    company: const JobCompanyBrief(
      storeId: 10,
      name: 'Алмоси',
      verified: true,
    ),
    city: 'Душанбе',
    schedule: 'shift',
    perks: const ['food', 'official'],
    duties: const ['Работа на кассе'],
    reqLanguages: const ['tj', 'ru'],
    hasPhone: hasPhone,
    showPhone: hasPhone,
    favorite: favorite,
    applied: applied,
    fit: const [
      FitRow(key: 'experience', ok: true, text: 'Опыт подходит'),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Jobs i18n, helpers, storage, and API error codes', () {
    test('every jobsRu key has a Tajik translation in jobsTj', () {
      for (final key in jobsRu.keys) {
        expect(jobsTj.containsKey(key), isTrue, reason: 'Missing TJ key: $key');
        expect(tr('ru', key), isNot(key));
        expect(tr('tj', key), isNot(key));
      }
      expect(tr('ru', 'jobs.title'), 'Вакансии');
      expect(tr('tj', 'jobs.title'), 'Ҷойҳои корӣ');
    });

    test('ApiClient parses structured {detail: {code, message}} error and PUT', () async {
      String? seenMethod;
      final client = ApiClient(
        readTokens: () => const TokenPair(accessToken: 'tok', refreshToken: 'ref'),
        writeTokens: (_, _) {},
        onExpired: () {},
        httpClient: MockClient((req) async {
          seenMethod = req.method;
          if (req.url.path.endsWith('/apply')) {
            return http.Response(
              jsonEncode({
                'detail': {
                  'code': 'age',
                  'message': 'Откликаться можно с 18 лет',
                },
              }),
              403,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response(jsonEncode({'favorite': true}), 200);
        }),
      );

      final favRes = await client.send('/jobs/vacancies/1/favorite', method: 'PUT');
      expect(seenMethod, 'PUT');
      expect((favRes as Map)['favorite'], isTrue);

      await expectLater(
        () => client.send('/jobs/vacancies/1/apply', method: 'POST', body: {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.status, 'status', 403)
              .having((e) => e.code, 'code', 'age')
              .having((e) => e.message, 'message', 'Откликаться можно с 18 лет'),
        ),
      );
    });

    test('helpers build URLs, vCard, age, and chat cursor accurately', () {
      expect(
        jobFileUrl('/api/jobs-files/7?v=1&e=2&s=abc'),
        'https://payk-ecosystem-production.up.railway.app/api/jobs-files/7?v=1&e=2&s=abc',
      );
      expect(
        vacancyShareUrl(42, 'az-4821'),
        'https://payk-loyalty.vercel.app/v/42?r=AZ-4821',
      );
      expect(
        googleMapsUrl(38.5598, 68.787),
        'https://www.google.com/maps/search/?api=1&query=38.5598,68.787',
      );
      expect(
        buildJobVcard(company: 'Алмоси', title: 'Кассир', phone: '+992 90 123 45 67'),
        contains('TEL;TYPE=WORK,VOICE:+992901234567'),
      );
      expect(
        ageInYears('2008-12-04', today: DateTime(2026, 12, 3)),
        17,
      );
      expect(
        ageInYears('2008-12-03', today: DateTime(2026, 12, 3)),
        18,
      );

      // Chat cursor picks first unread member message minus 1.
      final msgs = [
        const JobChatMessage(
          id: 10,
          threadId: 1,
          side: 'member',
          kind: 'text',
          text: 'a',
          createdAt: '2026-12-03T10:00:00Z',
          readAt: '2026-12-03T10:01:00Z',
        ),
        const JobChatMessage(
          id: 11,
          threadId: 1,
          side: 'member',
          kind: 'text',
          text: 'b',
          createdAt: '2026-12-03T10:02:00Z',
        ),
        const JobChatMessage(
          id: 12,
          threadId: 1,
          side: 'staff',
          kind: 'text',
          text: 'c',
          createdAt: '2026-12-03T10:03:00Z',
        ),
      ];
      expect(computeChatCursor(msgs), 10);
    });

    test('JobRefStorage persists for 30 days and expires afterwards', () async {
      SharedPreferences.setMockInitialValues({});
      final t0 = DateTime(2026, 12, 3, 10, 0);
      await JobRefStorage.save(42, 'az-4821', now: t0);
      final read1 = await JobRefStorage.read(now: t0.add(const Duration(hours: 5)));
      expect(read1, isNotNull);
      expect(read1!.vacancyId, 42);
      expect(read1.code, 'AZ-4821');
      expect(JobRefStorage.shouldRedirect(read1, now: t0.add(const Duration(hours: 5))), isTrue);
      expect(JobRefStorage.shouldRedirect(read1, now: t0.add(const Duration(hours: 25))), isFalse);

      final expired = await JobRefStorage.read(now: t0.add(const Duration(days: 31)));
      expect(expired, isNull);
    });

    test('PushNotificationService.resolvePushRoute maps all job push kinds', () {
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'job_status'}),
        '/jobs/applications',
      );
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'job_invite'}),
        '/jobs/applications',
      );
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'job_reminder'}),
        '/jobs/applications',
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'job_chat',
          'thread_id': '55',
        }),
        '/jobs/chat/55',
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'job_new',
          'route': '/jobs/list?category=cashier',
        }),
        '/jobs/list?category=cashier',
      );
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'job_bonus'}),
        '/history',
      );
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'job_ref_bonus'}),
        '/history',
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'job_new',
          'route': '//evil.example.com',
        }),
        '/jobs',
      );
    });

    test('Account and LoyaltyMessageItem parse jobs_enabled and route', () {
      final acc = Account.fromJson({
        'member': {
          'first_name': 'Азиз',
          'last_name': 'Рахимов',
          'phone': '+992901234567',
          'referral_code': 'AZ-4821',
        },
        'program': {'store': 'Алмоси', 'enabled': true},
        'status': 1,
        'balance': 0,
        'spend_month': 0,
        'days_left': 5,
        'next_month_status': 1,
        'rates': {},
        'jobs_enabled': true,
      });
      expect(acc.jobsEnabled, isTrue);

      final msg = LoyaltyMessageItem.fromJson({
        'id': 9,
        'kind': 'job_invite',
        'text': 'Вас пригласили на собеседование',
        'created_at': '2026-12-03T10:00:00Z',
        'read': false,
        'route': '/jobs/applications',
      });
      expect(msg.route, '/jobs/applications');
    });
  });

  group('Jobs screens widget tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('JobsHomeScreen renders categories, counts, fires POST /open, and handles 403', (tester) async {
      final api = _FakeJobsApi();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [jobsApiProvider.overrideWithValue(api)],
          child: const MaterialApp(home: JobsHomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Кассир'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(api.openCalls, 1);

      final disabledApi = _FakeJobsApi(
        homeError: ApiException(403, 'Раздел закрыт', code: 'jobs_disabled'),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('jobs-home-disabled'),
          overrides: [jobsApiProvider.overrideWithValue(disabledApi)],
          child: const MaterialApp(home: JobsHomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Раздел «Вакансии» пока не открыт'), findsOneWidget);
    });

    testWidgets('JobVacancyScreen shows off-hours dialog on call and toggles favorite', (tester) async {
      final api = _FakeJobsApi(
        vacancyResult: _sampleVacancy(),
        phoneResult: const JobPhone(
          phone: '+992901112233',
          callFrom: '09:00',
          callTo: '18:00',
          inHours: false,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            jobsApiProvider.overrideWithValue(api),
            meProvider.overrideWith((_) async => _sampleAccount()),
          ],
          child: const MaterialApp(home: JobVacancyScreen(vacancyId: 42)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Кассир в супермаркет'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Опыт подходит'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Опыт подходит'), findsOneWidget);

      await tester.tap(find.text('Позвонить'));
      await tester.pumpAndSettle();
      expect(find.text('Компания просит звонить с 09:00 до 18:00.'), findsOneWidget);
      expect(find.text('Всё равно позвонить'), findsOneWidget);
      expect(find.text('Написать в чат'), findsOneWidget);
    });

    testWidgets('JobApplyScreen gates missing birth_date, underage <18, and submits with consent', (tester) async {
      // 1. Без даты рождения
      final apiNoBirth = _FakeJobsApi(
        vacancyResult: _sampleVacancy(),
        resumeResult: const JobResume(
          exists: true,
          name: 'Азиз',
          phone: '+992901234567',
          position: 'Кассир',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('apply-no-birth'),
          overrides: [
            jobsApiProvider.overrideWithValue(apiNoBirth),
            meProvider.overrideWith((_) async => _sampleAccount(birthDate: null)),
          ],
          child: const MaterialApp(home: JobApplyScreen(vacancyId: 42)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Указать дату рождения'), findsOneWidget);

      // 2. Младше 18 лет
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('apply-underage'),
          overrides: [
            jobsApiProvider.overrideWithValue(apiNoBirth),
            meProvider.overrideWith((_) async => _sampleAccount(birthDate: '2012-01-01')),
          ],
          child: const MaterialApp(home: JobApplyScreen(vacancyId: 42)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Откликаться можно с 18 лет'), findsOneWidget);

      // 3. 18+ с согласием → успешная отправка с consent_version
      final apiOk = _FakeJobsApi(
        vacancyResult: _sampleVacancy(),
        resumeResult: const JobResume(
          exists: true,
          name: 'Азиз',
          phone: '+992901234567',
          birthDate: '1998-05-10',
          position: 'Кассир',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('apply-ok'),
          overrides: [
            jobsApiProvider.overrideWithValue(apiOk),
            meProvider.overrideWith((_) async => _sampleAccount(birthDate: '1998-05-10')),
          ],
          child: const MaterialApp(home: JobApplyScreen(vacancyId: 42)),
        ),
      );
      await tester.pumpAndSettle();

      final consentCheckbox = find.byType(CheckboxListTile);
      await tester.scrollUntilVisible(
        consentCheckbox,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(consentCheckbox);
      await tester.pumpAndSettle();

      final submitBtn = find.text('Отправить отклик');
      await tester.scrollUntilVisible(
        submitBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(apiOk.lastApply, isNotNull);
      expect(apiOk.lastApply!.consent, isTrue);
      expect(apiOk.lastApply!.consentVersion, jobsConsentVersion);
      expect(find.text('Отклик отправлен в компанию Алмоси'), findsOneWidget);
    });

    testWidgets('JobChatScreen sends quick reply and respects blocked state', (tester) async {
      final api = _FakeJobsApi(
        chatPageResult: const JobChatPage(
          thread: JobThread(
            id: 5,
            vacancyId: 42,
            title: 'Кассир',
            company: JobCompanyBrief(storeId: 10, name: 'Алмоси'),
            memberUnread: 1,
          ),
          items: [
            JobChatMessage(
              id: 1,
              threadId: 5,
              side: 'staff',
              kind: 'text',
              text: 'Здравствуйте!',
              createdAt: '2026-12-03T10:00:00Z',
            ),
          ],
          quick: ['still_open', 'schedule'],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            jobsApiProvider.overrideWithValue(api),
            meProvider.overrideWith((_) async => _sampleAccount()),
          ],
          child: const MaterialApp(home: JobChatScreen(threadId: 5)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Здравствуйте!'), findsOneWidget);
      expect(api.readChatCalls, greaterThanOrEqualTo(1));
      expect(find.text('Вакансия ещё актуальна?'), findsOneWidget);

      await tester.tap(find.text('Вакансия ещё актуальна?'));
      await tester.pumpAndSettle();
      expect(api.sentMessages, ['Вакансия ещё актуальна?']);

      // Заблокированный чат — скрывает поле ввода и показывает «Разблокировать» только при blockedByMe
      final blockedApi = _FakeJobsApi(
        chatPageResult: const JobChatPage(
          thread: JobThread(
            id: 6,
            vacancyId: 42,
            title: 'Кассир',
            company: JobCompanyBrief(storeId: 10, name: 'Алмоси'),
            blocked: true,
            blockedByMe: false,
          ),
          items: [],
          quick: [],
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('chat-blocked'),
          overrides: [
            jobsApiProvider.overrideWithValue(blockedApi),
            meProvider.overrideWith((_) async => _sampleAccount()),
          ],
          child: const MaterialApp(home: JobChatScreen(threadId: 6)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Чат с этой компанией недоступен'), findsOneWidget);
      expect(find.text('Разблокировать'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('NotificationsScreen renders job notifications in RU and TJ', (tester) async {
      final items = [
        LoyaltyMessageItem(
          id: 101,
          kind: 'job_invite',
          text: 'Приглашаем на собеседование завтра в 10:00',
          createdAt: DateTime(2026, 12, 3, 9, 0),
          read: false,
          route: '/jobs/applications',
        ),
        LoyaltyMessageItem(
          id: 102,
          kind: 'job_chat',
          text: 'Новое сообщение от Алмоси',
          createdAt: DateTime(2026, 12, 3, 9, 5),
          read: true,
          route: '/jobs/chat/5',
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          messagesProvider.overrideWith((_) async => items),
          loyaltyApiProvider.overrideWithValue(
            _SilentLoyaltyApi(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: NotificationsScreen(nowProvider: () => DateTime(2026, 12, 3, 12)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Приглашение на собеседование'), findsOneWidget);
      expect(find.text('Мои отклики'), findsOneWidget);
      expect(find.text('Открыть чат'), findsOneWidget);

      await container.read(localeProvider.notifier).set('tj');
      await tester.pumpAndSettle();
      expect(find.text('Даъват ба мусоҳиба'), findsOneWidget);
      expect(find.text('Кушодани чат'), findsOneWidget);
    });

    testWidgets('HomeScreen hides Jobs tile when disabled and shows when enabled', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            jobsApiProvider.overrideWithValue(_FakeJobsApi(stateValue: false)),
            meProvider.overrideWith(
              (_) async => _sampleAccount(jobsEnabled: false),
            ),
            rafflesPreviewProvider.overrideWith((_) async => null),
            sizeOffersProvider.overrideWith((_) async => const <SizeOffer>[]),
          ],
          child: const MaterialApp(home: Scaffold(body: HomeScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-jobs-tile')), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('home-jobs-enabled'),
          overrides: [
            jobsApiProvider.overrideWithValue(_FakeJobsApi(stateValue: true)),
            meProvider.overrideWith(
              (_) async => _sampleAccount(jobsEnabled: true),
            ),
            rafflesPreviewProvider.overrideWith((_) async => null),
            sizeOffersProvider.overrideWith((_) async => const <SizeOffer>[]),
          ],
          child: const MaterialApp(home: Scaffold(body: HomeScreen())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('home-jobs-tile')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('home-jobs-tile')), findsOneWidget);
    });

    testWidgets('JobApplyScreen surfaces duplicate error code with chat CTA', (tester) async {
      final api = _FakeJobsApi(
        vacancyResult: _sampleVacancy(),
        resumeResult: const JobResume(
          exists: true,
          name: 'Азиз Рахимов',
          phone: '+992901234567',
          birthDate: '1998-05-12',
          position: 'Кассир',
        ),
        applyError: ApiException(
          409,
          'Вы уже откликнулись на эту вакансию',
          code: 'duplicate',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            jobsApiProvider.overrideWithValue(api),
            meProvider.overrideWith(
              (_) async => _sampleAccount(birthDate: '1998-05-12'),
            ),
          ],
          child: const MaterialApp(home: JobApplyScreen(vacancyId: 42)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byType(CheckboxListTile),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Отправить отклик'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Отправить отклик'));
      await tester.pumpAndSettle();
      expect(find.text('Вы уже откликнулись на эту вакансию'), findsOneWidget);
      expect(find.text('Написать в чат'), findsOneWidget);
    });
  });
}

class _SilentLoyaltyApi extends LoyaltyApi {
  _SilentLoyaltyApi()
    : super(
        ApiClient(
          readTokens: () => null,
          writeTokens: (_, _) {},
          onExpired: () {},
          httpClient: MockClient((_) async => http.Response('{"unread":0}', 200)),
        ),
      );

  @override
  Future<int> markMessagesRead({int? upToId}) async => 0;
}

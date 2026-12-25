import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:payk/core/i18n/chats_gifts_strings.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/i18n/strings.dart';
import 'package:payk/core/notifications/push_notification_service.dart';
import 'package:payk/core/payment_choice.dart';
import 'package:payk/core/photo_resize.dart';
import 'package:payk/core/server_clock.dart';
import 'package:payk/core/theme/payk_theme.dart';
import 'package:payk/data/api/api_client.dart';
import 'package:payk/data/api/api_exception.dart';
import 'package:payk/data/api/loyalty_api.dart';
import 'package:payk/data/chats/chats_api.dart';
import 'package:payk/data/chats/chats_providers.dart';
import 'package:payk/data/jobs/jobs_models.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/chats/chats_list_screen.dart';
import 'package:payk/features/chats/store_chat_screen.dart';
import 'package:payk/features/code/client_code_screen.dart';
import 'package:payk/features/code/payment_card.dart';
import 'package:payk/features/gifts/fix_birth_date_screen.dart';
import 'package:payk/features/gifts/gifts_screen.dart';
import 'package:payk/features/gifts/passport_upload_block.dart';
import 'package:payk/features/history/history_screen.dart';
import 'package:payk/features/home/home_screen.dart';
import 'package:payk/features/legal/legal_screen.dart';
import 'package:payk/features/profile/profile_screen.dart';
import 'package:payk/features/store/almosi_store_screen.dart';

class _TestLocaleController extends LocaleController {
  _TestLocaleController(this.initial);
  final String initial;

  @override
  String build() => initial;
}

ApiClient _mockApiClient(
  Future<http.Response> Function(http.Request request) handler, {
  String locale = 'ru',
}) {
  return ApiClient(
    readTokens: () =>
        const TokenPair(accessToken: 'acc_tok', refreshToken: 'ref_tok'),
    writeTokens: (_, _) {},
    onExpired: () {},
    readLocale: () => locale,
    httpClient: MockClient(handler),
  );
}

Account _sampleAccount({
  bool chatLive = false,
  bool bdayLive = false,
  int chatsUnread = 0,
  GiftView? gift,
  BirthdayCoupon? coupon,
  bool greetingsOff = false,
  bool dobVerified = false,
  String? birthDate = '1995-12-08',
}) {
  return Account(
    member: Member(
      firstName: 'Фарзод',
      lastName: 'Сомони',
      phone: '+992900000001',
      referralCode: 'SO-4654',
      birthDate: birthDate,
      spendPref: SpendPref.earn,
      couponPref: true,
    ),
    wallet: const Wallet(
      status: 2,
      balance: 250,
      reserved: 0,
      onHold: 0,
      debt: 0,
      spendMonth: 1000,
      spendSupermarket: 600,
      spendClothes: 400,
      daysLeft: 12,
      keep: null,
      up: null,
      nextMonthStatus: 2,
      rates: ProgramRates(
        supermarket: Rate(earn: 0.03, burnCap: 0.05),
        clothes: Rate(earn: 0.07, burnCap: 0.15),
      ),
      todaySupermarket: 0,
      todayClothes: 0,
    ),
    store: 'Алмоси',
    programEnabled: true,
    chatLive: chatLive,
    bdayLive: bdayLive,
    chatsUnread: chatsUnread,
    gift: gift,
    coupon: coupon,
    greetingsOff: greetingsOff,
    dobVerified: dobVerified,
  );
}

GiftView _sampleGift({
  int id = 11,
  String status = 'issued',
  bool checking = false,
  String startsAt = '2026-12-01T00:00:00Z',
  String endsAt = '2026-12-15T23:59:59Z',
  String validFrom = '2026-12-01',
  String validTo = '2026-12-15',
  GiftAlt? alt,
  int? threadId = 5,
}) {
  return GiftView(
    id: id,
    status: status,
    bday: '2026-12-08',
    validFrom: validFrom,
    validTo: validTo,
    startsAt: startsAt,
    endsAt: endsAt,
    checking: checking,
    options: const [
      GiftOption(
        key: 'sm',
        type: 'amount',
        nameRu: 'Скидка 100 смн в супермаркете',
        nameTj: 'Тахфифи 100 смн дар супермаркет',
        amount: 100,
        minBill: 300,
      ),
      GiftOption(
        key: 'cake',
        type: 'item',
        nameRu: 'Праздничный торт',
        nameTj: 'Торти идона',
        minBill: 0,
      ),
    ],
    alt: alt,
    company: const ChatCompany(storeId: 1, name: 'Алмоси'),
    threadId: threadId,
  );
}

class _FakeChatsApi extends ChatsApi {
  _FakeChatsApi({
    this.listResult,
    this.listError,
    this.pageResult,
  }) : super(_noopClient());

  static ApiClient _noopClient() => _mockApiClient(
    (_) async => http.Response('{}', 200),
  );

  ChatsList? listResult;
  Object? listError;
  StoreChatPage? pageResult;

  var openStoreCalls = 0;
  var readCalls = 0;
  final List<(int, int, String)> actions = [];
  final List<String> sentTexts = [];

  @override
  Future<ChatsList> list() async {
    if (listError != null) throw listError!;
    return listResult!;
  }

  @override
  Future<StoreThread> openStore() async {
    openStoreCalls++;
    return const StoreThread(
      id: 42,
      company: ChatCompany(storeId: 1, name: 'Алмоси'),
    );
  }

  @override
  Future<StoreChatPage> messages(int id, {int? after}) async => pageResult!;

  @override
  Future<void> read(int id) async {
    readCalls++;
  }

  @override
  Future<StoreChatMessage> send(int id, String text) async {
    sentTexts.add(text);
    return StoreChatMessage(
      id: 900 + sentTexts.length,
      threadId: id,
      side: 'member',
      kind: 'text',
      text: text,
      createdAt: '2026-12-08T12:00:00Z',
    );
  }

  @override
  Future<ChatActionResult> action(
    int threadId,
    int messageId,
    String action,
  ) async {
    actions.add((threadId, messageId, action));
    return const ChatActionResult(message: 'Ответ сохранён');
  }
}

class _FakeGiftsApi extends GiftsApi {
  _FakeGiftsApi({
    this.certs,
    this.certsError,
    this.personal,
    this.personalError,
  }) : super(_noopClient());

  static ApiClient _noopClient() => _mockApiClient(
    (_) async => http.Response('{}', 200),
  );

  GiftsListResponse? certs;
  Object? certsError;
  PersonalGiftsResponse? personal;
  Object? personalError;

  var certCodeCalls = 0;
  var personalCodeCalls = 0;
  final List<int> replacedIds = [];

  @override
  Future<GiftsListResponse> list() async {
    if (certsError != null) throw certsError!;
    return certs ?? const GiftsListResponse(items: []);
  }

  @override
  Future<PersonalGiftsResponse> personalList() async {
    if (personalError != null) throw personalError!;
    return personal ?? const PersonalGiftsResponse(items: []);
  }

  @override
  Future<CashierCode> code(int id) async {
    certCodeCalls++;
    return CashierCode(
      qr: 'PAYK-G:cert_$id',
      code: '111222',
      ttl: 60,
    );
  }

  @override
  Future<CashierCode> personalCode(int id) async {
    personalCodeCalls++;
    return CashierCode(
      qr: 'PAYK-PG:pg_$id',
      code: '777888',
      ttl: 60,
    );
  }

  @override
  Future<GiftReplaceResult> replace(int id) async {
    replacedIds.add(id);
    return GiftReplaceResult(
      bonus: 50,
      gift: _sampleGift(id: id, status: 'replaced'),
    );
  }
}

class _FakeBirthdayApi extends BirthdayApi {
  _FakeBirthdayApi({
    this.passportError,
    this.fixDateResult,
  }) : super(_noopClient());

  static ApiClient _noopClient() => _mockApiClient(
    (_) async => http.Response('{}', 200),
  );

  Object? passportError;
  FixDateResult? fixDateResult;

  var askCalls = 0;
  final List<(String, bool)> passportCalls = [];
  final List<String> fixDateCalls = [];

  @override
  Future<PassportAskResult> ask() async {
    askCalls++;
    return const PassportAskResult(threadId: 5, messageId: 100);
  }

  @override
  Future<PassportSubmitResult> passport(
    String filePath, {
    required bool consent,
    String filename = 'passport.jpg',
  }) async {
    passportCalls.add((filePath, consent));
    if (passportError != null) throw passportError!;
    return const PassportSubmitResult(checkId: 7, threadId: 5);
  }

  @override
  Future<FixDateResult> fixDate(String birthDate) async {
    fixDateCalls.add(birthDate);
    return fixDateResult ??
        FixDateResult(result: 'issued', date: birthDate);
  }
}

class _FakeLoyaltyApi extends Fake implements LoyaltyApi {
  final List<Map<String, dynamic>> updates = [];
  Object? updateError;
  List<HistoryEntry> historyItems = const [];

  @override
  Future<void> updateMe(Map<String, dynamic> fields) async {
    if (updateError != null) throw updateError!;
    updates.add(fields);
  }

  @override
  Future<CashierCode> code({CodeChoice? choice}) async {
    return CashierCode(
      qr: 'PAYK-L:code',
      code: '424791',
      ttl: 40,
      spendPref: choice?.spend ?? SpendPref.earn,
      useCoupon: choice?.coupon ?? true,
    );
  }

  @override
  Future<PendingSnapshot> pending() async => const PendingSnapshot();

  @override
  Future<List<HistoryEntry>> history({
    int? beforeId,
    String? category,
    String? query,
  }) async => historyItems;

  @override
  Future<ReceiptsPage> receipts({
    int? beforeId,
    String? dFrom,
    String? dTo,
    String? fmt,
    String? q,
  }) async => const ReceiptsPage(header: null, months: [], items: []);
}

Widget _wrapApp(
  Widget child, {
  List<dynamic> overrides = const [],
  String locale = 'ru',
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      localeProvider.overrideWith(() => _TestLocaleController(locale)),
      ...overrides.cast(),
    ],
    child: MaterialApp(
      theme: PaykTheme.light,
      home: child,
    ),
  );
}

http.Response _jsonResp(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ServerClock.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return null;
    });
  });

  group('i18n parity & pure helpers', () {
    test('chatsGiftsRu and chatsGiftsTj have identical non-empty key sets', () {
      expect(chatsGiftsRu.keys.toSet(), equals(chatsGiftsTj.keys.toSet()));
      for (final key in chatsGiftsRu.keys) {
        expect(tr('ru', key), isNot(equals(key)));
        expect(tr('tj', key), isNot(equals(key)));
      }
    });

    test('historyTypeInCategory includes bday_alt, job_bonus, job_ref_bonus in accrual', () {
      expect(historyTypeInCategory('bday_alt', 'accrual'), isTrue);
      expect(historyTypeInCategory('job_bonus', 'accrual'), isTrue);
      expect(historyTypeInCategory('job_ref_bonus', 'accrual'), isTrue);
      expect(historyTypeInCategory('bday_alt', 'burn'), isFalse);
    });

    test('ServerClock applies offset and formats dates/options/personal statuses', () {
      final deviceNow = DateTime.utc(2026, 12, 8, 10, 0, 0);
      ServerClock.noteServerTime(
        '2026-12-08T12:00:00Z',
        receivedAt: deviceNow,
      );
      expect(ServerClock.offsetMs, const Duration(hours: 2).inMilliseconds);

      final gift = _sampleGift(
        startsAt: '2026-12-08T11:30:00Z',
        endsAt: '2026-12-10T17:00:00Z',
      );
      expect(
        isGiftStarted(gift, nowMs: ServerClock.nowMs(deviceNow: deviceNow)),
        isTrue,
      );
      expect(
        giftLeftText('ru', gift, nowMs: ServerClock.nowMs(deviceNow: deviceNow)),
        '2 дн. 5 ч',
      );
      expect(formatGiftDate('2026-12-15'), '15.12.2026');
      expect(
        personalGiftTitle('ru', 'Футболка белая', 'L'),
        'Футболка белая, размер L',
      );
      expect(
        personalGiftTitle('ru', 'Футболка белая', null),
        'Футболка белая',
      );
      expect(
        personalGiftStatusText('ru', 'picked', pickedAt: '2026-12-08T09:00:00Z'),
        contains('Получен'),
      );
      expect(personalGiftStatusText('ru', 'cancelled'), 'Отменён магазином');
    });

    test('computeStoreChatCursor picks first unread member message minus 1', () {
      const msgs = [
        StoreChatMessage(
          id: 10,
          threadId: 1,
          side: 'member',
          kind: 'text',
          text: 'a',
          createdAt: '2026-12-08T10:00:00Z',
          readAt: '2026-12-08T10:01:00Z',
        ),
        StoreChatMessage(
          id: 12,
          threadId: 1,
          side: 'member',
          kind: 'text',
          text: 'b',
          createdAt: '2026-12-08T10:02:00Z',
        ),
        StoreChatMessage(
          id: 15,
          threadId: 1,
          side: 'staff',
          kind: 'text',
          text: 'c',
          createdAt: '2026-12-08T10:03:00Z',
        ),
      ];
      expect(computeStoreChatCursor(msgs), 11);

      const allRead = [
        StoreChatMessage(
          id: 10,
          threadId: 1,
          side: 'member',
          kind: 'text',
          text: 'a',
          createdAt: '2026-12-08T10:00:00Z',
          readAt: '2026-12-08T10:01:00Z',
        ),
        StoreChatMessage(
          id: 15,
          threadId: 1,
          side: 'staff',
          kind: 'text',
          text: 'c',
          createdAt: '2026-12-08T10:03:00Z',
        ),
      ];
      expect(computeStoreChatCursor(allRead), 15);
    });

    test('passportUploadTargetMessageId targets only last bday card when hidden & not checking', () {
      const messages = [
        StoreChatMessage(
          id: 1,
          threadId: 5,
          side: 'staff',
          kind: 'card',
          createdAt: '2026-12-08T09:00:00Z',
          card: ChatCard(type: 'bday', kind: 'bday_ask'),
        ),
        StoreChatMessage(
          id: 2,
          threadId: 5,
          side: 'staff',
          kind: 'card',
          createdAt: '2026-12-08T09:05:00Z',
          card: ChatCard(type: 'bday', kind: 'bday_photo_bad'),
        ),
      ];

      expect(
        passportUploadTargetMessageId(
          messages,
          _sampleGift(status: 'hidden', checking: false),
        ),
        2,
      );
      expect(
        passportUploadTargetMessageId(
          messages,
          _sampleGift(status: 'hidden', checking: true),
        ),
        isNull,
      );
      expect(
        passportUploadTargetMessageId(
          messages,
          _sampleGift(status: 'issued'),
        ),
        isNull,
      );
    });

    test('buildValidPassportBirthIso rejects invalid and future dates', () {
      final now = DateTime.utc(2026, 12, 8);
      expect(
        buildValidPassportBirthIso(day: '8', month: 12, year: '1995', now: now),
        '1995-12-08',
      );
      expect(
        buildValidPassportBirthIso(day: '31', month: 2, year: '1995', now: now),
        isNull,
      );
      expect(
        buildValidPassportBirthIso(day: '9', month: 12, year: '2026', now: now),
        isNull,
      );
    });

    test('resizeImageBytesToJpeg limits longest side to 2000px without upscaling small photos', () {
      final wide = img.Image(width: 2600, height: 1300);
      final widePng = Uint8List.fromList(img.encodePng(wide));
      final wideOut = resizeImageBytesToJpeg(widePng);
      expect(wideOut, isNotNull);
      final decodedWide = img.decodeImage(wideOut!)!;
      expect(decodedWide.width, 2000);
      expect(decodedWide.height, 1000);

      final tall = img.Image(width: 1000, height: 2500);
      final tallPng = Uint8List.fromList(img.encodePng(tall));
      final tallOut = resizeImageBytesToJpeg(tallPng);
      final decodedTall = img.decodeImage(tallOut!)!;
      expect(decodedTall.height, 2000);
      expect(decodedTall.width, 800);

      final small = img.Image(width: 800, height: 600);
      final smallPng = Uint8List.fromList(img.encodePng(small));
      final smallOut = resizeImageBytesToJpeg(smallPng);
      final decodedSmall = img.decodeImage(smallOut!)!;
      expect(decodedSmall.width, 800);
      expect(decodedSmall.height, 600);
    });

    test('PushNotificationService resolves store_chat and bday_* routes', () {
      expect(
        PushNotificationService.isStoreChatPush({'kind': 'store_chat'}),
        isTrue,
      );
      expect(
        PushNotificationService.isStoreChatPush({'kind': 'bday_open'}),
        isTrue,
      );
      expect(
        PushNotificationService.isStoreChatPush({'kind': 'job_chat'}),
        isFalse,
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'store_chat',
          'thread_id': '42',
        }),
        '/chats/42',
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'bday_doc_ok',
          'thread_id': '19',
        }),
        '/chats/19',
      );
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'bday_gift'}),
        '/chats',
      );
    });
  });

  group('Models & HTTP API contracts', () {
    test('Account.fromJson and PendingCheck.fromJson parse Plans 1-4 fields', () {
      final account = Account.fromJson({
        'member': {
          'first_name': 'Фарзод',
          'last_name': 'Сомони',
          'phone': '+992900000001',
          'referral_code': 'SO-4654',
        },
        'program': {'store': 'Алмоси', 'enabled': true},
        'status': 2,
        'balance': '100',
        'chat_live': true,
        'bday_live': true,
        'chats_unread': 3,
        'tz': 'Asia/Dushanbe',
        'greetings_off': true,
        'dob_verified': true,
        'gift': {
          'id': 11,
          'status': 'hidden',
          'checking': true,
          'bday': '2026-12-08',
          'valid_from': '2026-12-08',
          'valid_to': '2026-12-15',
          'starts_at': '2026-12-08T00:00:00Z',
          'ends_at': '2026-12-15T23:59:59Z',
          'thread_id': 9,
        },
      });
      expect(account.chatLive, isTrue);
      expect(account.bdayLive, isTrue);
      expect(account.chatsUnread, 3);
      expect(account.tz, 'Asia/Dushanbe');
      expect(account.greetingsOff, isTrue);
      expect(account.dobVerified, isTrue);
      expect(account.gift?.id, 11);
      expect(account.gift?.checking, isTrue);
      expect(account.gift?.threadId, 9);

      final check = PendingCheck.fromJson({
        'id': 77,
        'amount': '400',
        'coupon': {
          'id': 501,
          'offer': '100',
          'amount': '100',
          'min_bill': '300',
          'usable': true,
          'applied': true,
        },
        'gift': {
          'coupon_id': 501,
          'here': true,
          'applied': true,
          'usable': true,
          'amount': '100',
          'min_bill': '300',
        },
      });
      expect(check.isGiftCoupon, isTrue);
      expect(check.gift?.applied, isTrue);
    });

    test('ChatsApi, GiftsApi, BirthdayApi hit expected paths and send X-Locale', () async {
      final seen = <(String, String, String?)>[];
      final client = _mockApiClient((req) async {
        seen.add((req.method, req.url.path, req.headers['X-Locale']));
        if (req.url.path.endsWith('/me/chats/store')) {
          return _jsonResp({
            'id': 12,
            'topic': 'store',
            'company': {'store_id': 1, 'name': 'Алмоси'},
          });
        }
        if (req.url.path.endsWith('/me/chats/12/action')) {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body, {'message_id': 55, 'action': 'thanks'});
          return _jsonResp({'message': 'OK'});
        }
        if (req.url.path.endsWith('/me/gifts/11/replace')) {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body, {'confirm': true});
          return _jsonResp({
            'bonus': 50,
            'gift': {
              'id': 11,
              'status': 'replaced',
              'bday': '2026-12-08',
              'valid_from': '2026-12-08',
              'valid_to': '2026-12-15',
              'starts_at': '2026-12-08T00:00:00Z',
              'ends_at': '2026-12-15T23:59:59Z',
            },
          });
        }
        if (req.url.path.endsWith('/me/birthday/date')) {
          return _jsonResp({'result': 'fixed', 'date': '1995-05-10'});
        }
        return _jsonResp({
          'detail': {'code': 'chat_disabled', 'message': 'Выключено'},
        }, 403);
      }, locale: 'tj');

      final chats = ChatsApi(client);
      final gifts = GiftsApi(client);
      final birthday = BirthdayApi(client);

      final thread = await chats.openStore();
      expect(thread.id, 12);
      await chats.action(12, 55, 'thanks');
      final rep = await gifts.replace(11);
      expect(rep.bonus, 50);
      final fixed = await birthday.fixDate('1995-05-10');
      expect(fixed.isIssued, isFalse);

      await expectLater(
        chats.list(),
        throwsA(predicate((e) => isChatDisabledError(e!))),
      );
      expect(seen.every((e) => e.$3 == 'tj'), isTrue);
    });
  });

  group('Chats & Passport widget flows', () {
    testWidgets('ChatsListScreen shows store row first, jobs below, and handles chat_disabled', (
      tester,
    ) async {
      final api = _FakeChatsApi(
        listResult: const ChatsList(
          store: StoreChatEntry(
            company: ChatCompany(storeId: 1, name: 'Алмоси'),
            thread: null,
          ),
          jobs: [
            JobThread(
              id: 77,
              vacancyId: 10,
              company: JobCompanyBrief(storeId: 2, name: 'Кафе'),
              title: 'Кассир',
              lastText: 'Ждём на собеседование',
              memberUnread: 2,
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          const ChatsListScreen(),
          overrides: [chatsApiProvider.overrideWithValue(api)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Алмоси'), findsOneWidget);
      expect(find.text('Напишите нам'), findsOneWidget);
      expect(find.text('Вакансии'), findsOneWidget);
      expect(find.text('Кафе'), findsOneWidget);

      final offApi = _FakeChatsApi(
        listError: ApiException(403, 'Выключено', code: 'chat_disabled'),
      );
      await tester.pumpWidget(
        _wrapApp(
          const ChatsListScreen(),
          overrides: [chatsApiProvider.overrideWithValue(offApi)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chats-off')), findsOneWidget);
    });

    testWidgets('StoreChatScreen shows staff name, auto badge, card action, and passport upload block', (
      tester,
    ) async {
      final chatsApi = _FakeChatsApi(
        pageResult: const StoreChatPage(
          thread: StoreThread(
            id: 5,
            company: ChatCompany(storeId: 1, name: 'Алмоси'),
          ),
          items: [
            StoreChatMessage(
              id: 1,
              threadId: 5,
              side: 'staff',
              kind: 'text',
              text: 'Здравствуйте!',
              staffName: 'Мадина',
              createdAt: '2026-12-08T10:00:00Z',
            ),
            StoreChatMessage(
              id: 2,
              threadId: 5,
              side: 'staff',
              kind: 'text',
              text: 'Мы сейчас закрыты',
              isAuto: true,
              createdAt: '2026-12-08T10:01:00Z',
            ),
            StoreChatMessage(
              id: 3,
              threadId: 5,
              side: 'staff',
              kind: 'card',
              text: 'Пришлите фото паспорта',
              createdAt: '2026-12-08T10:02:00Z',
              card: ChatCard(
                type: 'bday',
                kind: 'bday_ask',
                buttons: [
                  ChatCardButton(id: 'later', ru: 'Позже', tj: 'Баъдтар'),
                ],
              ),
            ),
          ],
        ),
      );
      final account = _sampleAccount(
        chatLive: true,
        bdayLive: true,
        gift: _sampleGift(status: 'hidden', checking: false),
      );

      await tester.pumpWidget(
        _wrapApp(
          const StoreChatScreen(threadId: 5),
          overrides: [
            chatsApiProvider.overrideWithValue(chatsApi),
            meProvider.overrideWith((_) async => account),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Мадина'), findsOneWidget);
      expect(find.text('авто'), findsOneWidget);
      expect(find.byKey(const ValueKey('passport-upload-block')), findsOneWidget);

      await tester.tap(find.text('Позже'));
      await tester.pumpAndSettle();
      expect(chatsApi.actions, [(5, 3, 'later')]);
    });

    testWidgets('StoreChatScreen replaces an edited message in place', (
      tester,
    ) async {
      Map<String, dynamic> msg(int id, String text, {String? editedAt}) => {
        'id': id,
        'thread_id': 5,
        'side': 'staff',
        'kind': 'text',
        'text': text,
        'created_at': '2026-12-25T09:1$id:00+00:00',
        'edited_at': editedAt,
      };
      StoreChatPage page({
        List<Map<String, dynamic>> items = const [],
        List<Map<String, dynamic>>? edited,
      }) => StoreChatPage.fromJson({
        'thread': {
          'id': 5,
          'topic': 'store',
          'company': {'store_id': 1, 'name': 'Алмоси'},
        },
        'items': items,
        'edited': ?edited,
      });

      // Старый сервер: поля `edited` нет.
      final chatsApi = _FakeChatsApi(
        pageResult: page(items: [msg(1, 'Зказ готов'), msg(2, 'Ждём вас')]),
      );
      await tester.pumpWidget(
        _wrapApp(
          const StoreChatScreen(threadId: 5),
          overrides: [
            chatsApiProvider.overrideWithValue(chatsApi),
            meProvider.overrideWith((_) async => _sampleAccount()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('изменено'), findsNothing);
      final reads = chatsApi.readCalls;

      const at = '2026-12-25T09:12:30+00:00';
      chatsApi.pageResult = page(
        edited: [
          msg(1, 'Заказ готов', editedAt: at),
          // Этого сообщения на экране нет — не добавляем.
          msg(0, 'Чужое', editedAt: at),
        ],
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      expect(find.text('Зказ готов'), findsNothing);
      expect(find.text('Чужое'), findsNothing);
      expect(find.byKey(const ValueKey('msg-edited-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('msg-edited-2')), findsNothing);
      expect(
        tester.getTopLeft(find.text('Заказ готов')).dy,
        lessThan(tester.getTopLeft(find.text('Ждём вас')).dy),
      );
      expect(chatsApi.readCalls, reads);
    });

    test('newStoreChatEdits skips already applied edits', () {
      StoreChatMessage m(int id, String? editedAt) => StoreChatMessage(
        id: id,
        threadId: 5,
        side: 'staff',
        kind: 'text',
        createdAt: '2026-12-25T09:10:00Z',
        editedAt: editedAt,
      );
      final known = [m(1, 'a'), m(2, 'a'), m(3, null)];
      final fresh = newStoreChatEdits(known, [
        m(1, 'a'),
        m(2, 'b'),
        m(3, 'a'),
        m(9, 'a'),
      ]);
      expect(fresh.map((e) => e.id), [2, 3]);
      expect(tr('tj', 'chats.edited'), 'таҳрир шуд');
    });

    testWidgets('PassportUploadBlock disables buttons until consent and handles name_required', (
      tester,
    ) async {
      final bdayApi = _FakeBirthdayApi(
        passportError: ApiException(
          422,
          'Укажите фамилию',
          code: 'name_required',
        ),
      );
      var sent = false;

      await tester.pumpWidget(
        _wrapApp(
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: PassportUploadBlock(
                onSent: () => sent = true,
                pickGalleryPhoto: () async => 'fake_passport.jpg',
              ),
            ),
          ),
          overrides: [birthdayApiProvider.overrideWithValue(bdayApi)],
        ),
      );
      await tester.pumpAndSettle();

      final camBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey('passport-camera-btn')),
      );
      final galBtn = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('passport-gallery-btn')),
      );
      expect(camBtn.onPressed, isNull);
      expect(galBtn.onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('passport-consent-checkbox')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('passport-gallery-btn')));
      await tester.pumpAndSettle();

      expect(sent, isFalse);
      expect(bdayApi.passportCalls, [('fake_passport.jpg', true)]);
      expect(find.byKey(const ValueKey('passport-name-required')), findsOneWidget);
      expect(find.byKey(const ValueKey('passport-to-profile')), findsOneWidget);
    });

    testWidgets('FixBirthDateScreen validates date and shows issued/fixed states', (
      tester,
    ) async {
      final bdayApi = _FakeBirthdayApi(
        fixDateResult: const FixDateResult(
          result: 'issued',
          date: '1995-12-08',
        ),
      );
      final account = _sampleAccount(birthDate: null);

      await tester.pumpWidget(
        _wrapApp(
          FixBirthDateScreen(nowProvider: () => DateTime.utc(2026, 12, 8)),
          overrides: [
            birthdayApiProvider.overrideWithValue(bdayApi),
            meProvider.overrideWith((_) async => account),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '31');
      await tester.enterText(fields.at(1), '1995');
      await tester.tap(find.byType(InputDecorator).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Февраль').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('bdate-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Такой даты нет'), findsOneWidget);
      expect(bdayApi.fixDateCalls, isEmpty);

      await tester.enterText(fields.at(0), '8');
      await tester.tap(find.byType(InputDecorator).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Май').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('bdate-save')));
      await tester.pumpAndSettle();

      expect(bdayApi.fixDateCalls, ['1995-05-08']);
      expect(find.text('Подарок открыт!'), findsOneWidget);
      expect(find.text('Мои подарки'), findsOneWidget);
    });

    testWidgets('LegalScreen renders passport processing document', (tester) async {
      await tester.pumpWidget(
        _wrapApp(const LegalScreen(kind: LegalDocKind.passport)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Обработка фото паспорта'), findsOneWidget);
      expect(find.textContaining('Google (Gemini)'), findsOneWidget);
      expect(find.textContaining('30 дней'), findsOneWidget);
      expect(find.textContaining('Предварительный текст'), findsOneWidget);
    });
  });

  group('GiftsScreen: certificate, personal gifts & one-live-code rule', () {
    testWidgets('Enforces single live code between certificate and personal gift, sorts sent first, and confirms 2-step bonus replace', (
      tester,
    ) async {
      final now = DateTime.utc(2026, 12, 8, 12, 0);
      final giftsApi = _FakeGiftsApi(
        certs: GiftsListResponse(
          now: '2026-12-08T12:00:00Z',
          items: [
            _sampleGift(
              id: 11,
              status: 'issued',
              startsAt: '2026-12-08T00:00:00Z',
              endsAt: '2026-12-15T23:59:59Z',
              alt: const GiftAlt(
                bonus: 50,
                available: true,
                from: '2026-12-08',
              ),
            ),
          ],
        ),
        personal: const PersonalGiftsResponse(
          now: '2026-12-08T12:00:00Z',
          items: [
            PersonalGiftItem(
              id: 8,
              name: 'Кружка',
              validTo: '2026-12-01',
              status: 'picked',
              sentAt: '2026-11-20T10:00:00Z',
              pickedAt: '2026-11-25T10:00:00Z',
            ),
            PersonalGiftItem(
              id: 7,
              name: 'Футболка белая',
              size: 'L',
              note: 'Заберите на кассе',
              validTo: '2026-12-20',
              status: 'sent',
              sentAt: '2026-12-08T09:00:00Z',
              company: ChatCompany(storeId: 1, name: 'Алмоси'),
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          GiftsScreen(nowProvider: () => now),
          overrides: [
            giftsApiProvider.overrideWithValue(giftsApi),
            meProvider.overrideWith((_) async => _sampleAccount(bdayLive: true)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Сертификат активен — код сертификата показан сразу.
      expect(find.byKey(const ValueKey('cert-code-11')), findsOneWidget);
      expect(find.text('111 222'), findsOneWidget);
      expect(giftsApi.certCodeCalls, 1);
      expect(giftsApi.personalCodeCalls, 0);

      // Ждущий личный подарок #7 отсортирован выше полученного #8.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('personal-gift-card-8')),
        300,
      );
      final y7 = tester.getTopLeft(
        find.byKey(const ValueKey('personal-gift-card-7')),
      ).dy;
      final y8 = tester.getTopLeft(
        find.byKey(const ValueKey('personal-gift-card-8')),
      ).dy;
      expect(y7, lessThan(y8));

      // Открываем код личного подарка #7 -> код сертификата должен исчезнуть!
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('personal-gift-show-7')),
        -250,
      );
      await tester.tap(find.byKey(const ValueKey('personal-gift-show-7')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('personal-gift-code-7')), findsOneWidget);
      expect(find.text('777 888'), findsOneWidget);
      expect(find.byKey(const ValueKey('cert-code-11')), findsNothing);

      // Прокручиваем вверх к сертификату — видим уведомление о паузе и кнопку «Показать код сертификата».
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('gift-show-cert-code')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('одновременно работает только один код'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('gift-show-cert-code')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('cert-code-11')), findsOneWidget);
      expect(find.byKey(const ValueKey('personal-gift-code-7')), findsNothing);

      // 2-шаговое подтверждение замены на бонусы.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('gift-replace-btn')),
        200,
      );
      await tester.tap(find.byKey(const ValueKey('gift-replace-btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Заменить подарок на 50'), findsOneWidget);

      await tester.tap(find.text('Да, заменить'));
      await tester.pumpAndSettle();
      expect(find.text('Точно заменить?'), findsOneWidget);

      await tester.tap(find.text('Заменить'));
      await tester.pumpAndSettle();
      expect(giftsApi.replacedIds, [11]);
    });

    testWidgets('Shows checking state and partial bday_disabled gracefully', (
      tester,
    ) async {
      final giftsApi = _FakeGiftsApi(
        certs: GiftsListResponse(
          now: '2026-12-08T12:00:00Z',
          items: [
            _sampleGift(
              id: 12,
              status: 'hidden',
              checking: true,
              threadId: 5,
            ),
          ],
        ),
        personalError: ApiException(403, 'Выключено', code: 'bday_disabled'),
      );

      await tester.pumpWidget(
        _wrapApp(
          GiftsScreen(nowProvider: () => DateTime.utc(2026, 12, 8, 12)),
          overrides: [
            giftsApiProvider.overrideWithValue(giftsApi),
            meProvider.overrideWith((_) async => _sampleAccount(bdayLive: true)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Документ на проверке — ответ придёт в чат магазина'),
        findsOneWidget,
      );
      expect(find.text('Перейти в чат'), findsOneWidget);

      // Если оба источника выключены — показываем экран отключения.
      final allOffApi = _FakeGiftsApi(
        certsError: ApiException(403, 'Выключено', code: 'bday_disabled'),
        personalError: ApiException(403, 'Выключено', code: 'bday_disabled'),
      );
      await tester.pumpWidget(
        _wrapApp(
          const GiftsScreen(),
          overrides: [
            giftsApiProvider.overrideWithValue(allOffApi),
            meProvider.overrideWith((_) async => _sampleAccount(bdayLive: false)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Подарки ко дню рождения пока недоступны'),
        findsOneWidget,
      );
    });

    testWidgets('Hides birthday greeting header when no active birthday gift exists', (
      tester,
    ) async {
      final emptyApi = _FakeGiftsApi(
        certs: const GiftsListResponse(items: []),
        personal: const PersonalGiftsResponse(items: []),
      );
      await tester.pumpWidget(
        _wrapApp(
          const GiftsScreen(),
          overrides: [
            giftsApiProvider.overrideWithValue(emptyApi),
            meProvider.overrideWith((_) async => _sampleAccount(bdayLive: true)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('gifts-empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('gifts-head')), findsNothing);
      expect(find.textContaining('с днём рождения'), findsNothing);
    });
  });

  group('Existing screen integrations', () {
    testWidgets('ClientCodeScreen shows birthday gift switch when gift is active', (
      tester,
    ) async {
      final api = _FakeLoyaltyApi();
      final account = _sampleAccount(
        bdayLive: true,
        gift: _sampleGift(
          status: 'issued',
          startsAt: '2026-12-01T00:00:00Z',
          endsAt: '2026-12-20T23:59:59Z',
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          ClientCodeScreen(nowProvider: () => DateTime.utc(2026, 12, 8, 12)),
          overrides: [
            loyaltyApiProvider.overrideWithValue(api),
            meProvider.overrideWith((_) async => account),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Применить подарок ко дню рождения'), findsOneWidget);
      expect(find.textContaining('Скидка 100 смн'), findsOneWidget);
    });

    testWidgets('PaymentCard locks applied birthday gift toggle and labels rows as gift', (
      tester,
    ) async {
      final check = PendingCheck(
        id: 77,
        format: 'SM',
        mode: 'earn',
        clientConfirmed: false,
        amount: 300,
        amountBeforeCoupon: 400,
        x0: 9,
        x: 9,
        y: 30,
        a: 30,
        aStar: 30,
        v: 0,
        r: 0,
        b: 0,
        toPay: 300,
        cashToPay: 300,
        balance: 200,
        coupon: const PendingCoupon(
          id: 501,
          offer: 100,
          amount: 100,
          minBill: 300,
          usable: true,
          applied: true,
        ),
        gift: const PendingGift(
          couponId: 501,
          here: true,
          applied: true,
          usable: true,
          amount: 100,
          minBill: 300,
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Scaffold(
            body: SingleChildScrollView(
              child: PaymentCard(
                check: check,
                fetchedAt: DateTime.utc(2026, 12, 8, 12),
                onChanged: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Подарок ко дню рождения −100 смн'), findsOneWidget);
      expect(
        find.text('Подарок применён. Убрать его может кассир'),
        findsOneWidget,
      );
      final tile = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('payment-coupon-switch')),
      );
      expect(tile.value, isTrue);
      expect(tile.onChanged, isNull);
      expect(find.textContaining('Подарок ко дню рождения −100,00 смн'), findsOneWidget);
    });

    testWidgets('ProfileScreen gates Chats (with unread badge) and My Gifts by chatLive/bdayLive', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapApp(
          const ProfileScreen(),
          overrides: [
            meProvider.overrideWith(
              (_) async => _sampleAccount(
                chatLive: true,
                bdayLive: true,
                chatsUnread: 4,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('profile-menu-chats')), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-menu-gifts')), findsOneWidget);
      expect(find.text('4'), findsOneWidget);

      await tester.pumpWidget(
        _wrapApp(
          const ProfileScreen(),
          overrides: [
            meProvider.overrideWith(
              (_) async => _sampleAccount(chatLive: false, bdayLive: false),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('profile-menu-chats')), findsNothing);
      expect(find.byKey(const ValueKey('profile-menu-gifts')), findsNothing);
    });

    testWidgets('AlmosiStoreScreen shows Write button only when chatLive is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapApp(
          const AlmosiStoreScreen(),
          overrides: [
            meProvider.overrideWith((_) async => _sampleAccount(chatLive: true)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-write-btn')), findsOneWidget);

      await tester.pumpWidget(
        _wrapApp(
          const AlmosiStoreScreen(),
          overrides: [
            meProvider.overrideWith((_) async => _sampleAccount(chatLive: false)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('store-write-btn')), findsNothing);
    });

    testWidgets('SettingsScreen toggles greetings_off when bdayLive is true', (
      tester,
    ) async {
      final api = _FakeLoyaltyApi();
      await tester.pumpWidget(
        _wrapApp(
          const SettingsScreen(),
          overrides: [
            loyaltyApiProvider.overrideWithValue(api),
            meProvider.overrideWith(
              (_) async => _sampleAccount(bdayLive: true, greetingsOff: false),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('settings-greetings-switch'));
      expect(row, findsOneWidget);
      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await tester.pumpAndSettle();

      expect(api.updates, [
        {'greetings_off': true},
      ]);
    });

    testWidgets('HomeScreen shows HomeGiftCard alongside BirthdayCouponCard', (
      tester,
    ) async {
      final account = _sampleAccount(
        bdayLive: true,
        gift: _sampleGift(status: 'issued'),
        coupon: const BirthdayCoupon(
          amount: 40,
          validTo: '2026-12-20',
          minBillSm: 200,
          minBillCl: 300,
          status: 'issued',
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          const Scaffold(body: HomeScreen()),
          overrides: [
            meProvider.overrideWith((_) async => account),
            rafflesPreviewProvider.overrideWith((_) async => null),
            sizeOffersPreviewProvider.overrideWith(
              (_) async => SizeOffersResponse(
                items: const [],
                serverNow: DateTime.utc(2026, 12, 8),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final homeScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('home-gift-card')),
        250,
        scrollable: homeScroll,
      );
      expect(find.byKey(const ValueKey('home-gift-card')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('birthday-coupon-card')),
        250,
        scrollable: homeScroll,
      );
      expect(find.byKey(const ValueKey('birthday-coupon-card')), findsOneWidget);
    });

    testWidgets('HistoryScreen renders bday_alt, job_bonus, job_ref_bonus titles', (
      tester,
    ) async {
      final api = _FakeLoyaltyApi()
        ..historyItems = [
          HistoryEntry(
            id: 1,
            type: 'bday_alt',
            amount: 50,
            balanceAfter: 150,
            createdAt: DateTime.utc(2026, 12, 8, 10),
          ),
          HistoryEntry(
            id: 2,
            type: 'job_bonus',
            amount: 100,
            balanceAfter: 100,
            createdAt: DateTime.utc(2026, 12, 7, 10),
          ),
          HistoryEntry(
            id: 3,
            type: 'job_ref_bonus',
            amount: 30,
            balanceAfter: 30,
            createdAt: DateTime.utc(2026, 12, 6, 10),
          ),
        ];

      await tester.pumpWidget(
        _wrapApp(
          const HistoryScreen(),
          overrides: [
            loyaltyApiProvider.overrideWithValue(api),
            historyProvider.overrideWith((_) async => api.historyItems),
            meProvider.overrideWith((_) async => _sampleAccount()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Бонусы вместо подарка'), findsOneWidget);
      expect(find.text('Бонус за работу'), findsOneWidget);
      expect(find.text('Бонус за приглашённого на работу'), findsOneWidget);
    });
  });
}

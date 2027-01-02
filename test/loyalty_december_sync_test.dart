import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/i18n/strings.dart';
import 'package:payk/core/liquid_glass/liquid_glass_bottom_bar.dart';
import 'package:payk/core/payment_choice.dart';
import 'package:payk/core/server_clock.dart';
import 'package:payk/core/theme/payk_theme.dart';
import 'package:payk/data/api/api_client.dart';
import 'package:payk/data/api/api_exception.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/chats/chats_list_screen.dart';
import 'package:payk/features/code/payment_card.dart';
import 'package:payk/features/gifts/birthday_card_art.dart';
import 'package:payk/features/gifts/birthday_card_screen.dart';
import 'package:payk/features/gifts/cake_order_block.dart';
import 'package:payk/features/gifts/gifts_screen.dart';
import 'package:payk/features/gifts/home_gift_card.dart';
import 'package:payk/features/home/home_screen.dart';
import 'package:payk/features/profile/profile_screen.dart';
import 'package:payk/features/profile/relatives_screen.dart';
import 'package:payk/features/store/almosi_store_screen.dart';

/// Перенос из loyalty-app за 09–30.12.2026.

class _Locale extends LocaleController {
  _Locale(this.value);
  final String value;

  @override
  String build() => value;
}

/// Сервер в памяти: путь → ответ; запоминает запросы.
class _Server {
  final routes = <String, Object Function(Map<String, dynamic>? body)>{};
  final seen = <(String, String, Object?)>[];

  late final client = ApiClient(
    readTokens: () => const TokenPair(accessToken: 'a', refreshToken: 'r'),
    writeTokens: (_, _) {},
    onExpired: () {},
    readLocale: () => 'ru',
    httpClient: MockClient((req) async {
      final path = req.url.path.substring(req.url.path.indexOf('/me'));
      final body = req.body.isEmpty
          ? null
          : jsonDecode(req.body) as Map<String, dynamic>;
      seen.add((req.method, path, body));
      final route = routes['${req.method} $path'];
      try {
        final answer = route == null
            ? throw ApiException(403, 'Выключено', code: 'bday_disabled')
            : route(body);
        return http.Response.bytes(utf8.encode(jsonEncode(answer)), 200);
      } on ApiException catch (e) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'detail': {'code': e.code, 'message': e.message},
            }),
          ),
          e.status,
        );
      }
    }),
  );

  Iterable<(String, String, Object?)> calls(String method) =>
      seen.where((c) => c.$1 == method);
}

const _cakeOption = {
  'key': 'cake',
  'type': 'item',
  'name_ru': 'Торт ко дню рождения',
  'name_tj': 'Торти зодрӯз',
  'min_bill': 300,
  'burn': true,
};
const _pctOption = {
  'key': 'discount',
  'type': 'percent',
  'name_ru': 'Скидка в «Либоса»',
  'name_tj': 'Тахфиф дар «Либоса»',
  'percent': 20,
  'min_bill': 400,
  'burn': false,
};

const _cake = {
  'enabled': true,
  'can_order': true,
  'min_hours': 3,
  'hours_from': '10:00',
  'hours_to': '22:00',
  'max_guests': 30,
  'step': 30,
  'first': '2026-12-23T15:30',
  'last': '2026-12-25T20:00',
  'name_ru': 'Торт ко дню рождения',
  'desc_ru': 'Шоколадный, 1,5 кг',
};

Map<String, dynamic> _order(String status, {bool canChange = true}) => {
  'id': 41,
  'status': status,
  'visit_date': '2026-12-25',
  'visit_time': '18:00',
  'guests': 6,
  'comment': 'Без орехов',
  'decline_reason': status == 'declined' ? 'Нет мест' : null,
  'can_change': canChange,
};

Map<String, dynamic> _gift({
  String status = 'issued',
  Map<String, dynamic>? chosen,
  bool canChoose = true,
  bool? canOpen,
  Map<String, dynamic>? cake,
  Map<String, dynamic>? order,
  Map<String, dynamic>? pct,
}) => {
  'id': 7,
  'status': status,
  'checking': false,
  'bday': '2026-12-25',
  'valid_from': '2026-12-20',
  'choose_until': '2026-12-27',
  'valid_to': '2026-12-29',
  // Подарок ещё не начал действовать: QR с таймером в тестах не нужен.
  'starts_at': '2099-01-01T00:00:00Z',
  'ends_at': '2099-01-05T00:00:00Z',
  'options': [_cakeOption, _pctOption],
  'chosen': chosen,
  'can_choose': canChoose,
  'can_open': ?canOpen,
  'pct': pct,
  'auto_bonus': 100,
  'thread_id': 5,
  'cake': cake,
  'cake_order': order,
};

Account _account([Map<String, dynamic> extra = const {}]) => Account.fromJson({
  'member': {
    'first_name': 'Фарзод',
    'last_name': 'Сомони',
    'phone': '+992900000001',
    'birth_date': '1995-12-25',
  },
  'program': {'store': 'MSX Алмоси', 'enabled': true},
  'status': 1,
  'balance': 250,
  'formats': ['SM', 'CL'],
  'rates': {
    'SM': {'earn': 0.05, 'burn_cap': 0.02},
    'CL': {'earn': 0.07, 'burn_cap': 0.15},
  },
  ...extra,
});

Widget _app(
  Widget child,
  _Server server, {
  Account? account,
  String locale = 'ru',
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    localeProvider.overrideWith(() => _Locale(locale)),
    apiClientProvider.overrideWithValue(server.client),
    meProvider.overrideWith((_) async => account ?? _account()),
  ],
  child: MaterialApp(theme: PaykTheme.light, home: child),
);

void main() {
  // Со шрифтом приложения строки той же ширины, что и на телефоне.
  setUpAll(() async {
    final loader = FontLoader('Inter');
    for (final weight in [
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
      'ExtraBold',
    ]) {
      loader.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
    }
    await loader.load();
  });

  setUp(ServerClock.reset);

  void phone(WidgetTester tester, {double height = 1800}) {
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  group('parsing and texts', () {
    test('new /me fields; an old server leaves them off', () {
      final a = _account({
        'staff': true,
        'want_payk_blink': true,
        'relatives_live': true,
        'card_live': true,
        'relative_discount': {
          'id': 1,
          'percent': 20,
          'name': null,
          'relation': null,
          'valid_to': '2027-03-14',
        },
      });
      expect(a.staff && a.wantPaykBlink && a.relativesLive && a.cardLive, true);
      expect(a.relativeDiscount?.validTo, '2027-03-14');
      final old = _account();
      expect(
        old.staff || old.wantPaykBlink || old.relativesLive || old.cardLive,
        isFalse,
      );
      expect(old.relativeDiscount, isNull);
    });

    test('gift option terms and dates', () {
      final option = GiftOption.fromJson(_pctOption);
      expect(option.burn, isFalse);
      expect(
        giftOptionTerms('ru', option),
        '−20 % на каждый чек от 400 смн до конца срока',
      );
      expect(formatGiftNextDay('2026-12-31'), '01.01.2027');
    });

    test('history, receipts and raffle labels', () {
      for (final type in ['bday_auto', 'staff_gift', 'anniversary']) {
        expect(historyTypeInCategory(type, 'accrual'), isTrue);
        expect(tr('ru', 'history.type.$type'), isNot(contains('history.')));
        expect(tr('tj', 'history.type.$type'), isNot(contains('history.')));
      }
      expect(receiptDiscountKeys(null).row, 'receipts.coupon');
      expect(receiptDiscountKeys('clothes').row, 'receipts.gift');
      expect(receiptDiscountKeys('relative').row, 'receipts.relative');
    });

    test('cake slots stay inside the first and the last day', () {
      final cake = GiftCake.fromJson(_cake);
      expect(cakeDays(cake), ['2026-12-23', '2026-12-24', '2026-12-25']);
      expect(cakeTimes(cake, '2026-12-23').first, '15:30');
      expect(cakeTimes(cake, '2026-12-24').first, '10:00');
      expect(cakeTimes(cake, '2026-12-24').last, '22:00');
      expect(cakeTimes(cake, '2026-12-25').last, '20:00');
      final none = GiftCake.fromJson({..._cake, 'first': null});
      expect(cakeDays(none), isEmpty);
      expect(cakeTimes(none, '2026-12-24'), isEmpty);
    });
  });

  group('gift', () {
    _Server giftServer(Map<String, dynamic> gift) =>
        _Server()
          ..routes['GET /me/gifts'] = (_) => {
            'items': [gift],
            'now': '2026-12-23T08:00:00Z',
          };

    testWidgets('choose, then change', (tester) async {
      phone(tester);
      final server = giftServer(_gift());
      server.routes['POST /me/gifts/7/choose'] = (body) =>
          _gift(chosen: body!['option'] == 'cake' ? _cakeOption : _pctOption);
      await tester.pumpWidget(_app(const GiftsScreen(), server));
      await tester.pumpAndSettle();
      expect(find.text('Выберите один подарок'), findsOneWidget);
      expect(
        find.text(
          'Не выберете до 27.12.2026 — 28.12.2026 получите 100 смн на баланс кэшбэка',
        ),
        findsOneWidget,
      );

      await tester.tap(key('gift-choose-discount'));
      await tester.pumpAndSettle();
      expect(server.calls('POST').single.$3, {'option': 'discount'});
      expect(key('gift-issued'), findsOneWidget);
      expect(
        find.text('С этим подарком накопленный кэшбэк не тратится'),
        findsOneWidget,
      );

      await tester.tap(key('gift-change'));
      await tester.pumpAndSettle();
      expect(find.text('Выбран'), findsOneWidget);
      await tester.tap(key('gift-choose-cake'));
      await tester.pumpAndSettle();
      expect(key('gift-issued'), findsOneWidget);
      expect(find.text('Торт ко дню рождения'), findsOneWidget);
    });

    testWidgets('hidden, late, over, in use and auto states', (tester) async {
      phone(tester);
      Future<void> show(Map<String, dynamic> gift) async {
        await tester.pumpWidget(_app(const GiftsScreen(), giftServer(gift)));
        await tester.pumpAndSettle();
      }

      await show(_gift(status: 'hidden', canOpen: true));
      expect(key('gift-get'), findsOneWidget);
      expect(key('gift-option-cake'), findsOneWidget);
      expect(key('gift-choose-cake'), findsNothing);

      await show(_gift(status: 'hidden', canOpen: false));
      expect(key('gift-hidden-late'), findsOneWidget);
      expect(key('gift-get'), findsNothing);

      await show(_gift(canChoose: false));
      expect(
        find.text('28.12.2026 на баланс кэшбэка придут 100 смн'),
        findsOneWidget,
      );

      await show(
        _gift(
          status: 'in_use',
          chosen: _pctOption,
          canChoose: false,
          pct: {'bills': 2, 'saved': 160, 'cashback': 12.8},
        ),
      );
      expect(find.text('Действует до 29.12.2026 включительно'), findsOneWidget);
      expect(find.textContaining('Покупок со скидкой: 2'), findsOneWidget);
      expect(key('gift-change'), findsNothing);

      await show(_gift(status: 'auto'));
      expect(find.text('Зачислено 100 смн на баланс кэшбэка'), findsOneWidget);
    });

    testWidgets('cake order: form, 422 keeps it, success, cancel', (
      tester,
    ) async {
      phone(tester);
      var gift = _gift(chosen: _cakeOption, cake: _cake);
      final server = _Server()
        ..routes['GET /me/gifts'] = (_) => {
          'items': [gift],
          'now': '2026-12-23T08:00:00Z',
        };
      server.routes['POST /me/gifts/7/cake-order'] = (_) {
        gift = _gift(
          chosen: _cakeOption,
          cake: {..._cake, 'first': '2026-12-24T12:00'},
        );
        throw ApiException(422, 'Слишком рано', code: 'too_soon');
      };
      server.routes['DELETE /me/gifts/7/cake-order'] = (_) =>
          _gift(chosen: _cakeOption, cake: _cake, order: _order('cancelled'));
      await tester.pumpWidget(_app(const GiftsScreen(), server));
      await tester.pumpAndSettle();
      await tester.tap(key('cake-order-open'));
      await tester.pumpAndSettle();
      // По умолчанию — день рождения; без числа гостей не отправить.
      expect(find.text('25.12 · пт'), findsOneWidget);
      expect(tester.widget<FilledButton>(key('cake-submit')).onPressed, isNull);
      await tester.tap(key('cake-guests'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('6').last);
      await tester.pumpAndSettle();
      await tester.enterText(key('cake-comment'), ' Без орехов ');
      await tester.tap(key('cake-submit'));
      await tester.pumpAndSettle();
      expect(find.text('Слишком рано'), findsOneWidget);
      expect(key('cake-sheet'), findsOneWidget);
      expect(server.calls('POST').single.$3, {
        'visit_date': '2026-12-25',
        'visit_time': '10:00',
        'guests': 6,
        'comment': 'Без орехов',
      });

      server.routes['POST /me/gifts/7/cake-order'] = (_) => _gift(
        chosen: _cakeOption,
        cake: {..._cake, 'can_order': false},
        order: _order('new'),
      );
      await tester.tap(key('cake-submit'));
      await tester.pumpAndSettle();
      expect(key('cake-sheet'), findsNothing);
      expect(find.text('Ждёт подтверждения ресторана'), findsOneWidget);
      expect(find.text('25.12, 18:00 · 6 гостей'), findsOneWidget);

      await tester.tap(key('cake-cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Отменить заказ'));
      await tester.pumpAndSettle();
      expect(key('cake-status'), findsNothing);
      expect(key('cake-order-open'), findsOneWidget);
    });

    testWidgets('home card: choose until, cake line', (tester) async {
      phone(tester);
      Future<void> show(Map<String, dynamic> gift) => tester.pumpWidget(
        _app(
          Scaffold(
            body: HomeGiftCard(gift: GiftView.fromJson(gift), locale: 'ru'),
          ),
          _Server(),
        ),
      );
      await show(_gift());
      expect(find.text('Выберите подарок до 27.12.2026'), findsOneWidget);
      await show(_gift(chosen: _cakeOption, order: _order('accepted')));
      expect(find.text('Торт заказан на 25.12, 18:00'), findsOneWidget);
      await show(_gift(status: 'hidden', canOpen: false));
      expect(key('home-gift-get'), findsNothing);
    });

    testWidgets('store block: year, no date, disabled', (tester) async {
      phone(tester);
      Future<void> show(Map<String, dynamic> block) async {
        final server = _Server()..routes['GET /me/birthday'] = (_) => block;
        await tester.pumpWidget(
          _app(
            const AlmosiStoreScreen(),
            server,
            account: _account({'bday_live': true, 'staff': true}),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show({
        'enabled': true,
        'bday': '2026-12-25',
        'days_left': 187,
        'can_verify': true,
        'window': {
          'from': '2026-12-20',
          'choose_until': '2026-12-27',
          'valid_to': '2026-12-29',
        },
        'options': [_cakeOption, _pctOption],
        'auto_bonus': 100,
        'cert': null,
      });
      expect(find.text('До дня рождения 187 дн.'), findsOneWidget);
      expect(key('bday-block-verify'), findsOneWidget);
      expect(find.text('Условия сотрудника'), findsOneWidget);

      await show({'enabled': true, 'bday': null});
      expect(find.textContaining('Укажите дату рождения'), findsOneWidget);
      await show({'enabled': false});
      expect(key('bday-block'), findsNothing);
    });
  });

  group('relatives', () {
    Map<String, dynamic> block(List<Map<String, dynamic>> items) => {
      'percent': 20,
      'max': 2,
      'before_days': 7,
      'wait_days': 30,
      'relations': ['child', 'spouse', 'mother', 'father', 'other'],
      'items': items,
    };
    final madina = {
      'id': 31,
      'name': 'Мадина',
      'relation': 'child',
      'dob': '2018-03-14',
      'next_discount': '2027-03-14',
      'active_from': '2027-01-29',
      'can_change_date': false,
      'change_from': '2027-12-30',
      'discount': null,
    };

    testWidgets('profile row is gated', (tester) async {
      phone(tester, height: 2400);
      for (final live in [true, false]) {
        await tester.pumpWidget(
          _app(
            const ProfileScreen(),
            _Server(),
            account: _account({'relatives_live': live}),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          key('profile-menu-relatives'),
          live ? findsOneWidget : findsNothing,
        );
      }
    });

    testWidgets('add, locked date, remove', (tester) async {
      phone(tester);
      final server = _Server()
        ..routes['GET /me/relatives'] = ((_) => block([madina]))
        ..routes['POST /me/relatives'] = ((_) => block([
          madina,
          {...madina, 'id': 32, 'name': 'Азиз', 'active_from': null},
        ]))
        ..routes['DELETE /me/relatives/31'] = ((_) => block([]));
      await tester.pumpWidget(_app(const RelativesScreen(), server));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Дата начнёт действовать 29.01.2027. Скидка придёт ко дню рождения 14.03.2027',
        ),
        findsOneWidget,
      );

      await tester.tap(key('relatives-add'));
      await tester.pumpAndSettle();
      await tester.enterText(key('relative-name'), ' Азиз ');
      await tester.tap(key('relative-relation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Отец').last);
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(1), '5');
      await tester.enterText(fields.at(2), '1960');
      await tester.tap(find.text('Месяц').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Февраль').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Дата начнёт действовать через 30 дней.'),
        findsOneWidget,
      );
      await tester.ensureVisible(key('relative-save'));
      await tester.tap(key('relative-save'));
      await tester.pumpAndSettle();
      expect(server.calls('POST').single.$3, {
        'name': 'Азиз',
        'relation': 'father',
        'dob': '1960-02-05',
      });
      expect(key('relatives-full'), findsOneWidget);
      expect(key('relatives-add'), findsNothing);

      await tester.tap(key('relative-31'));
      await tester.pumpAndSettle();
      expect(
        find.text('Дату вы уже меняли — снова можно с 30.12.2027.'),
        findsOneWidget,
      );
      await tester.ensureVisible(key('relative-delete'));
      await tester.tap(key('relative-delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      expect(find.text('Мадина'), findsNothing);
      expect(key('relatives-add'), findsOneWidget);
    });
  });

  testWidgets('payment: relative discount and gift that blocks burning', (
    tester,
  ) async {
    phone(tester);
    Future<void> show(Map<String, dynamic> gift) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: PaymentCard(
                check: PendingCheck.fromJson({
                  'id': 77,
                  'format': 'CL',
                  'mode': 'earn',
                  'amount': 400,
                  'amount_before_coupon': 500,
                  'y': 0,
                  'balance': 200,
                  'to_pay': 400,
                  'coupon': {
                    'id': 5,
                    'offer': 100,
                    'min_bill': 0,
                    'usable': true,
                    'applied': true,
                    'amount': 100,
                  },
                  'gift': {
                    'coupon_id': 5,
                    'here': true,
                    'applied': true,
                    'usable': true,
                    ...gift,
                  },
                }),
                fetchedAt: DateTime.now(),
                onChanged: () async {},
              ),
            ),
          ),
          _Server(),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show({'option': 'relative', 'burn': true});
    expect(
      find.text('Скидка ко дню рождения близкого −100 смн'),
      findsOneWidget,
    );
    expect(find.textContaining('После скидки'), findsOneWidget);
    await show({'option': 'discount', 'type': 'percent', 'burn': false});
    expect(
      find.text(
        'С подарком ко дню рождения накопленный кэшбэк в этом чеке не тратится',
      ),
      findsOneWidget,
    );
  });

  testWidgets('chats list shows other companies under the own store', (
    tester,
  ) async {
    phone(tester);
    final server = _Server()
      ..routes['GET /me/chats'] = (_) => {
        'store': {
          'company': {'store_id': 1, 'name': 'Алмоси'},
          'thread': null,
        },
        'stores': [
          {
            'id': 15,
            'company': {'store_id': 2, 'name': 'Кафе Сомон'},
            'last_text': 'С днём рождения!',
            'member_unread': 1,
          },
        ],
        'jobs': [],
      };
    await tester.pumpWidget(_app(const ChatsListScreen(), server));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(key('chats-store-row')).dy,
      lessThan(tester.getTopLeft(key('chats-other-store-15')).dy),
    );
    expect(find.text('С днём рождения!'), findsOneWidget);
  });

  testWidgets('home shows staff terms only to staff', (tester) async {
    phone(tester, height: 2600);
    for (final staff in [true, false]) {
      await tester.pumpWidget(
        _app(
          const Scaffold(body: HomeScreen()),
          _Server(),
          account: _account({'staff': staff}),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Сотрудник MSX Алмоси'),
        staff ? findsOneWidget : findsNothing,
      );
      if (staff) {
        expect(find.textContaining(RegExp('Кэшбэк: .*5%.*7%')), findsOneWidget);
      }
    }
  });

  testWidgets('«P» keeps blinking while enabled and stops when disabled', (
    tester,
  ) async {
    Widget bar({required bool blink}) => MaterialApp(
      home: Scaffold(
        bottomNavigationBar: LiquidGlassBottomBar(
          currentIndex: 0,
          onTap: (_) {},
          items: [
            const LiquidNavItem(label: 'Главная', type: PaykNavIconType.home),
            LiquidNavItem(label: 'P', center: true, blink: blink),
          ],
        ),
      ),
    );
    final faded = find.byWidgetPredicate(
      (w) => w is Opacity && w.opacity > 0 && w.opacity < 1,
    );
    await tester.pumpWidget(bar(blink: false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(faded, findsNothing);

    await tester.pumpWidget(bar(blink: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(faded, findsWidgets);

    // После 3+ циклов (раньше анимация останавливалась на 1800 мс) всё ещё мигает.
    await tester.pump(const Duration(milliseconds: 1800));
    expect(faded, findsWidgets);

    // Когда опросник пройден (blink = false), сразу останавливается.
    await tester.pumpWidget(bar(blink: false));
    await tester.pump();
    expect(faded, findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(faded, findsNothing);
  });

  group('birthday card', () {
    test('poster is 1080×1920', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final scene = buildBirthdayScene(
        name: 'Азиз',
        text: 'С днём рождения!',
        company: 'Алмосӣ',
      );
      final png = await birthdayPosterPng(scene);
      final image = (await (await ui.instantiateImageCodec(
        png,
      )).getNextFrame()).image;
      expect((image.width, image.height), (1080, 1920));
    });

    testWidgets('screen draws the card or shows the server error', (
      tester,
    ) async {
      phone(tester, height: 844);
      final server = _Server()
        ..routes['GET /me/birthday/card'] = (_) => {
          'bday': '2026-12-25',
          'name': 'Азиз',
          'text_ru': 'С днём рождения!',
          'text_tj': 'Зодрӯз муборак!',
          'company': {'store_id': 1, 'name': 'Алмосӣ', 'logo': null},
        };
      await tester.pumpWidget(_app(const BirthdayCardScreen(), server));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(key('birthday-card'), findsOneWidget);
      expect(find.text('Поделиться'), findsOneWidget);

      server.routes['GET /me/birthday/card'] = (_) =>
          throw ApiException(409, 'Дни подарка не идут', code: 'not_now');
      await tester.pumpWidget(_app(const BirthdayCardScreen(), server));
      await tester.pumpAndSettle();
      expect(find.text('Дни подарка не идут'), findsOneWidget);
    });
  });
}

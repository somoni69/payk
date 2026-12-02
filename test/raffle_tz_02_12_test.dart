import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/notifications/push_notification_service.dart';
import 'package:payk/core/theme/payk_theme.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/code/payment_card.dart';
import 'package:payk/features/home/home_screen.dart';
import 'package:payk/features/notifications/notifications_screen.dart';
import 'package:payk/features/raffles/raffle_rules_screen.dart';
import 'package:payk/features/raffles/raffles_screen.dart';

class _TestLocale extends LocaleController {
  _TestLocale(this.value);
  final String value;

  @override
  String build() => value;
}

const _account = Account(
  member: Member(
    firstName: 'Фарзод',
    lastName: 'Сомони',
    phone: '+992900000000',
    referralCode: 'SO-4654',
  ),
  wallet: Wallet(
    status: 2,
    balance: 250,
    onHold: 0,
    debt: 0,
    spendMonth: 1200,
    spendSupermarket: 900,
    spendClothes: 300,
    daysLeft: 18,
    keep: null,
    up: null,
    nextMonthStatus: 2,
    rates: ProgramRates(
      supermarket: Rate(earn: 0.02, burnCap: 0.05),
      clothes: Rate(earn: 0.05, burnCap: 0.10),
    ),
    todaySupermarket: 0,
    todayClothes: 0,
  ),
  store: 'MSX Алмоси',
  programEnabled: true,
);

Map<String, dynamic> _raffleJson({
  int tickets = 2,
  String? drawOn = '2027-02-05',
  String rules = 'Призы выдаются при предъявлении паспорта.',
}) {
  return {
    'id': 7,
    'title': 'Розыгрыш ПАЙК',
    'prizes': '1 место — Автомобиль\n2 место — iPhone',
    'starts_on': '2026-12-01',
    'ends_on': '2027-01-31',
    'draw_on': drawOn,
    'step_amount': 200.0,
    'steps': {'RS': 100.0, 'SM': 200.0, 'CL': 200.0},
    'rules': rules,
    'rules_text':
        'Ресторан: каждые 100 сомони — 1 промокод. Супермаркет и одежда: каждые 200 сомони — 1 промокод.',
    'rules_texts': {
      'ru':
          'Ресторан: каждые 100 сомони — 1 промокод. Супермаркет и одежда: каждые 200 сомони — 1 промокод.',
      'tj':
          'Тарабхона: ҳар 100 сомонӣ — 1 промокод. Супермаркет ва либос: ҳар 200 сомонӣ — 1 промокод.',
    },
    'nudge_below': 50.0,
    'winners_count': 3,
    'state': 'active',
    'drawn_at': null,
    'tickets': tickets,
    'codes': [
      {'code': '482915', 'state': 'active', 'place': null, 'cancel_reason': null},
      {'code': '730164', 'state': 'cancelled', 'place': null, 'cancel_reason': 'return'},
      {'code': '901234', 'state': 'cancelled', 'place': null, 'cancel_reason': 'staff'},
      {'code': '7KQ4MZP', 'state': 'active', 'place': null, 'cancel_reason': null},
    ],
    'bills': [
      {
        'bill': {
          'id': 812,
          'ext_id': '00ЧК-000123',
          'amount': 1170.0,
          'format': 'SM',
          'sale_at': '2026-12-02T14:30:00',
        },
        'codes': [
          {'code': '482915', 'state': 'active', 'place': null, 'cancel_reason': null},
          {'code': '730164', 'state': 'cancelled', 'place': null, 'cancel_reason': 'return'},
        ],
        'active': 1,
      },
      {
        'bill': null,
        'codes': [
          {'code': '901234', 'state': 'cancelled', 'place': null, 'cancel_reason': 'staff'},
          {'code': '7KQ4MZP', 'state': 'active', 'place': null, 'cancel_reason': null},
        ],
        'active': 1,
      },
    ],
    'winners': [],
  };
}

void main() {
  group('API models (ТЗ «Розыгрыш ПАЙК» 02.12.2026)', () {
    test('RafflesResponse parses tickets, steps, rules_texts, draw_on and bills', () {
      final res = RafflesResponse.fromJson({
        'current': _raffleJson(tickets: 48),
        'raffles': [_raffleJson(tickets: 48)],
        'active_codes': 48,
        'tickets': 48,
      });

      expect(res.effectiveTickets, 48);
      final current = res.current!;
      expect(current.steps, {'RS': 100.0, 'SM': 200.0, 'CL': 200.0});
      expect(current.minStep, 100.0);
      expect(current.drawOn, '2027-02-05');
      expect(current.ruleLineFor('ru'), contains('Ресторан: каждые 100 сомони'));
      expect(current.ruleLineFor('tj'), contains('Тарабхона: ҳар 100 сомонӣ'));

      final raffle = res.raffles.single;
      expect(raffle.bills.length, 2);
      expect(raffle.bills[0].bill?.id, 812);
      expect(raffle.bills[0].bill?.format, 'SM');
      expect(raffle.bills[0].bill?.amount, 1170.0);
      expect(raffle.bills[0].codes[1].cancelReason, 'return');
      expect(raffle.bills[1].bill, isNull);
      expect(raffle.bills[1].codes[0].cancelReason, 'staff');
    });

    test('PendingCheck parses raffle hint and null raffle safely', () {
      final withRaffle = PendingCheck.fromJson({
        'id': 50,
        'format': 'SM',
        'mode': 'earn',
        'v': 0,
        'amount': 1155.0,
        'client_confirmed': false,
        'raffle': {
          'tickets': 5,
          'to_next': 45.0,
          'nudge': true,
          'text': 'Промокодов: 5. До следующего: 45 сомони',
          'nudge_text': 'Предложите докупить на 45 сомони — будет ещё промокод',
        },
      });
      final withoutRaffle = PendingCheck.fromJson({
        'id': 51,
        'format': 'SM',
        'mode': 'earn',
        'v': 0,
        'amount': 50.0,
        'client_confirmed': false,
        'raffle': null,
      });

      expect(withRaffle.raffle?.tickets, 5);
      expect(withRaffle.raffle?.toNext, 45.0);
      expect(withRaffle.raffle?.nudge, isTrue);
      expect(withoutRaffle.raffle, isNull);
    });
  });

  group('Home raffle banner (ТЗ 02.12.2026)', () {
    testWidgets('shows ticket counter when user has tickets', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      final res = RafflesResponse.fromJson({
        'current': _raffleJson(tickets: 48),
        'raffles': [_raffleJson(tickets: 48)],
        'active_codes': 48,
        'tickets': 48,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _TestLocale('ru')),
            meProvider.overrideWith((ref) => _account),
            rafflesPreviewProvider.overrideWith((ref) => res),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const Scaffold(body: HomeScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home-raffle-tickets')), findsOneWidget);
      expect(find.text('У вас 48 билетов'), findsOneWidget);
      expect(find.text('Розыгрыш ПАЙК'), findsOneWidget);
    });

    testWidgets('shows min step hint from steps when user has 0 tickets', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      final res = RafflesResponse.fromJson({
        'current': _raffleJson(tickets: 0),
        'raffles': [_raffleJson(tickets: 0)],
        'active_codes': 0,
        'tickets': 0,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _TestLocale('ru')),
            meProvider.overrideWith((ref) => _account),
            rafflesPreviewProvider.overrideWith((ref) => res),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const Scaffold(body: HomeScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home-raffle-tickets')), findsNothing);
      expect(find.text('Розыгрыш «Розыгрыш ПАЙК»'), findsOneWidget);
      expect(find.text('Чек от 100 смн — промокод'), findsOneWidget);
    });
  });

  group('RafflesScreen & RaffleRulesScreen (ТЗ 02.12.2026)', () {
    testWidgets(
      'RafflesScreen renders rules_text, Rules button, codes grouped by bills and cancel reasons',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final res = RafflesResponse.fromJson({
          'current': _raffleJson(tickets: 2),
          'raffles': [_raffleJson(tickets: 2)],
          'active_codes': 2,
          'tickets': 2,
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('ru')),
              rafflesProvider.overrideWith((ref) => res),
            ],
            child: MaterialApp(
              theme: PaykTheme.light,
              home: const RafflesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Ресторан: каждые 100 сомони'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('raffle-rules-link')), findsOneWidget);
        expect(find.text('У вас 2 билета'), findsOneWidget);

        // Группа по чеку
        expect(find.text('02.12.2026 14:30'), findsOneWidget);
        expect(find.text('1 170 смн'), findsOneWidget);
        expect(find.text('Супермаркет · 2 промокода'), findsOneWidget);
        expect(find.text('482915'), findsOneWidget);
        expect(find.text('730164'), findsOneWidget);
        expect(find.text('Аннулирован — возврат'), findsOneWidget);

        // Группа без чека (bill: null) и причина staff
        await tester.scrollUntilVisible(
          find.text('7KQ4MZP'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Без чека'), findsOneWidget);
        expect(find.text('901234'), findsOneWidget);
        expect(find.text('Аннулирован — сотрудник'), findsOneWidget);
        expect(find.text('7KQ4MZP'), findsOneWidget);

        // Возвращаемся вверх и открываем «Правила»
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('raffle-rules-link')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const ValueKey('raffle-rules-link')));
        await tester.pumpAndSettle();

        expect(find.byType(RaffleRulesScreen), findsOneWidget);
        expect(find.text('Правила розыгрыша'), findsOneWidget);
        expect(find.text('01.12.2026 — 31.01.2027'), findsOneWidget);
        expect(find.text('05.02.2027'), findsOneWidget);
        expect(find.byKey(const ValueKey('raffle-step-RS')), findsOneWidget);
        expect(find.byKey(const ValueKey('raffle-step-SM')), findsOneWidget);
        expect(find.byKey(const ValueKey('raffle-step-CL')), findsOneWidget);
        expect(find.text('каждые 100 смн'), findsOneWidget);
        expect(find.text('каждые 200 смн'), findsNWidgets(2));
        expect(
          find.text('Призы выдаются при предъявлении паспорта.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('RaffleRulesScreen shows drawSoon when draw_on is null', (
      tester,
    ) async {
      final res = RafflesResponse.fromJson({
        'current': _raffleJson(tickets: 0, drawOn: null, rules: ''),
        'raffles': [_raffleJson(tickets: 0, drawOn: null, rules: '')],
        'active_codes': 0,
        'tickets': 0,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _TestLocale('ru')),
            rafflesProvider.overrideWith((ref) => res),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const RaffleRulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Дата будет объявлена'), findsOneWidget);
      expect(find.text('Дополнительные правила'), findsNothing);
    });
  });

  group('PaymentCard raffle hint (ТЗ 02.12.2026)', () {
    testWidgets('shows client raffle text and nudge without leaking cashier copy', (
      tester,
    ) async {
      final check = PendingCheck.fromJson({
        'id': 77,
        'format': 'SM',
        'mode': 'earn',
        'v': 0,
        'amount': 1155.0,
        'x0': 23.10,
        'x': 23.10,
        'y': 100.0,
        'a_star': 100.0,
        'to_pay': 1155.0,
        'cash_to_pay': 1155.0,
        'client_confirmed': false,
        'raffle': {
          'tickets': 5,
          'to_next': 45.0,
          'nudge': true,
          'text': 'Промокодов: 5. До следующего: 45 сомони',
          'nudge_text': 'Предложите докупить на 45 сомони — будет ещё промокод',
        },
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [localeProvider.overrideWith(() => _TestLocale('ru'))],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: PaymentCard(
                  check: check,
                  fetchedAt: DateTime.now(),
                  onChanged: () async {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('pending-raffle')), findsOneWidget);
      expect(
        find.text('За этот чек: 5 промокодов · до следующего 45 смн'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('pending-raffle-nudge')), findsOneWidget);
      expect(
        find.text('Докупите на 45 смн — будет ещё промокод'),
        findsOneWidget,
      );
      // Тексты кассира клиенту не показываем
      expect(find.textContaining('Предложите докупить'), findsNothing);
    });

    testWidgets('hides raffle block when check.raffle is null', (tester) async {
      final check = PendingCheck.fromJson({
        'id': 78,
        'format': 'SM',
        'mode': 'earn',
        'v': 0,
        'amount': 50.0,
        'x0': 1.0,
        'x': 1.0,
        'y': 10.0,
        'a_star': 10.0,
        'to_pay': 50.0,
        'cash_to_pay': 50.0,
        'client_confirmed': false,
        'raffle': null,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [localeProvider.overrideWith(() => _TestLocale('ru'))],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: PaymentCard(
                  check: check,
                  fetchedAt: DateTime.now(),
                  onChanged: () async {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('pending-raffle')), findsNothing);
    });
  });

  group('Notifications & push routing (raffle_bulk / raffle_code)', () {
    test('PushNotificationService.resolvePushRoute opens /raffles for raffle kinds', () {
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'raffle_code'}),
        '/raffles',
      );
      expect(
        PushNotificationService.resolvePushRoute({
          'kind': 'raffle_bulk',
          'route': '/notifications',
        }),
        '/raffles',
      );
      expect(
        PushNotificationService.resolvePushRoute({'kind': 'raffle_win'}),
        '/raffles',
      );
      expect(
        PushNotificationService.resolvePushRoute({'route': '/history/receipt/9'}),
        '/history/receipt/9',
      );
      expect(
        PushNotificationService.resolvePushRoute({'route': '/notifications'}),
        '/notifications',
      );
    });

    testWidgets('NotificationsScreen handles raffle_bulk with action to My Promo Codes', (
      tester,
    ) async {
      final items = [
        LoyaltyMessageItem(
          id: 99,
          kind: 'raffle_bulk',
          text: 'Азиз, +8 билетов за покупки с 01.12.2026. Всего: 8',
          createdAt: DateTime(2026, 12, 2, 11, 0),
          read: false,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _TestLocale('ru')),
            messagesProvider.overrideWith((ref) => items),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: NotificationsScreen(nowProvider: () => DateTime(2026, 12, 2, 12, 0)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Розыгрыш'), findsOneWidget);
      expect(find.byKey(const ValueKey('message-raffles-99')), findsOneWidget);
      expect(find.text('Мои промокоды'), findsOneWidget);
    });
  });
}

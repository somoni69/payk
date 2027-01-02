import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:payk/app/payk_app.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/theme/payk_theme.dart';
import 'package:payk/data/api/loyalty_api.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/auth/splash_screen.dart';
import 'package:payk/features/code/client_code_screen.dart';
import 'package:payk/features/history/history_screen.dart';
import 'package:payk/features/raffles/raffles_screen.dart';

class _TestLocale extends LocaleController {
  _TestLocale(this.value);
  final String value;

  @override
  String build() => value;
}

class _SplashDone extends SplashGate {
  @override
  bool build() => true;
}

class _LoggedInSession extends SessionController {
  @override
  SessionState build() => const SessionState(
    ready: true,
    onboardingSeen: true,
    accessToken: 'test-token',
    refreshToken: 'test-refresh',
  );
}

class _RecordingCodeApi extends Fake implements LoyaltyApi {
  _RecordingCodeApi({this.initialSpend = SpendPref.earn});

  final SpendPref initialSpend;
  final List<CodeChoice?> calls = <CodeChoice?>[];

  @override
  Future<CashierCode> code({CodeChoice? choice}) async {
    calls.add(choice);
    final effective = choice?.spend ?? initialSpend;
    return CashierCode(
      code: '482915',
      qr: 'PAYK:482915',
      ttl: 1800,
      spendPref: effective,
      useCoupon: choice?.coupon ?? true,
    );
  }

  @override
  Future<PendingSnapshot> pending() async => const PendingSnapshot();
}

class _MonthRolloverApi extends Fake implements LoyaltyApi {
  int meCalls = 0;
  int receiptsCalls = 0;

  Account _buildAccount({
    required int status,
    required double spendMonth,
    required double spendSm,
    required double upGap,
    required double balance,
  }) {
    return Account(
      member: const Member(
        id: 1,
        firstName: 'Фарзод',
        lastName: 'Сомони',
        phone: '+992900000001',
        referralCode: 'FS-1001',
        messages: true,
      ),
      wallet: Wallet(
        status: status,
        balance: balance,
        onHold: 0,
        debt: 0,
        spendMonth: spendMonth,
        spendSupermarket: spendSm,
        spendClothes: 0,
        spendRestaurant: 0,
        daysLeft: status == 2 ? 1 : 31,
        keep: status == 2
            ? const KeepInfo(gap: 0, perDay: 0, kept: true)
            : null,
        up: UpInfo(
          level: status + 1,
          threshold: status == 2 ? 4000 : 1800,
          gap: upGap,
          perDay: 60,
          rates: const ProgramRates(
            supermarket: Rate(earn: 0.035, burnCap: 0.015),
            clothes: Rate(earn: 0.10, burnCap: 0.15),
          ),
        ),
        nextMonthStatus: status,
        rates: const ProgramRates(
          supermarket: Rate(earn: 0.02, burnCap: 0.01),
          clothes: Rate(earn: 0.05, burnCap: 0.10),
        ),
        todaySupermarket: 0,
        todayClothes: 0,
      ),
      store: 'MSX Алмоси',
      programEnabled: true,
      burnKeepsCashback: true,
      formats: const ['SM', 'CL'],
    );
  }

  @override
  Future<Account> me() async {
    meCalls++;
    if (meCalls == 1) {
      // 30 ноября: статус Силвер, покупки за месяц 2 500 смн
      return _buildAccount(
        status: 2,
        spendMonth: 2500,
        spendSm: 2500,
        upGap: 1500,
        balance: 320,
      );
    }
    // 1 декабря после 00:00: покупки обнулились, статус пересчитан, баланс прежний
    return _buildAccount(
      status: 1,
      spendMonth: 0,
      spendSm: 0,
      upGap: 1800,
      balance: 320,
    );
  }

  @override
  Future<PendingSnapshot> pending() async => const PendingSnapshot();

  @override
  Future<RafflesResponse> raffles() async => const RafflesResponse();

  @override
  Future<SizeOffersResponse> sizeOffers({bool markRead = true}) async =>
      SizeOffersResponse(items: const [], serverNow: DateTime(2026, 12, 1));

  @override
  Future<List<LoyaltyMessageItem>> messages({int? beforeId}) async => const [];

  @override
  Future<ReceiptsPage> receipts({
    int? beforeId,
    String? dFrom,
    String? dTo,
    String? fmt,
    String? q,
  }) async {
    receiptsCalls++;
    return ReceiptsPage(
      header: ReceiptsHeader(
        month: receiptsCalls == 1 ? '2026-11' : '2026-12',
        spendMonth: receiptsCalls == 1 ? 2500 : 0,
        bills: receiptsCalls == 1 ? 5 : 0,
        earned: receiptsCalls == 1 ? 75 : 0,
        spent: 0,
        toNext: receiptsCalls == 1 ? 1500 : 1800,
      ),
      months: const [],
      items: const [],
    );
  }
}

Account _sampleAccount({required bool burnKeepsCashback}) {
  return Account(
    member: const Member(
      id: 1,
      firstName: 'Фарзод',
      lastName: 'Сомони',
      phone: '+992900000001',
      referralCode: 'FS-1001',
    ),
    wallet: const Wallet(
      status: 2,
      balance: 250,
      onHold: 0,
      debt: 0,
      spendMonth: 1200,
      spendSupermarket: 800,
      spendClothes: 400,
      daysLeft: 10,
      keep: null,
      up: null,
      nextMonthStatus: 2,
      rates: ProgramRates(
        supermarket: Rate(earn: 0.035, burnCap: 0.015),
        clothes: Rate(earn: 0.10, burnCap: 0.15),
      ),
      todaySupermarket: 0,
      todayClothes: 0,
    ),
    store: 'MSX Алмоси',
    programEnabled: true,
    burnKeepsCashback: burnKeepsCashback,
    formats: const ['SM', 'CL'],
  );
}

Widget _withTextScale(double scale, Widget child) {
  return Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
      ),
      child: child,
    ),
  );
}

Future<void> _simulateBackgroundAndResume(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  group('1. ClientCodeScreen spend button (30.11.2026, f6794d2)', () {
    testWidgets(
      'burn_keeps_cashback=true shows «Копить» and «Тратить + копить» (RU), sends max, highlights keep, fits 320px at 1.25x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final api = _RecordingCodeApi(initialSpend: SpendPref.keep);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('ru')),
              loyaltyApiProvider.overrideWithValue(api),
              meProvider.overrideWith(
                (ref) => _sampleAccount(burnKeepsCashback: true),
              ),
            ],
            child: MaterialApp(
              theme: PaykTheme.light,
              home: _withTextScale(1.25, const ClientCodeScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final earnBtn = find.byKey(const ValueKey('spend-earn'));
        final maxBtn = find.byKey(const ValueKey('spend-max'));
        await tester.scrollUntilVisible(earnBtn, 200);
        await tester.pumpAndSettle();

        expect(earnBtn, findsOneWidget);
        expect(maxBtn, findsOneWidget);
        expect(find.byKey(const ValueKey('spend-keep')), findsNothing);

        expect(
          find.descendant(of: earnBtn, matching: find.text('Копить')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: maxBtn, matching: find.text('Тратить + копить')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: maxBtn, matching: find.text('Тратить')),
          findsNothing,
        );

        // Старый выбор spend_pref: "keep" выделяет кнопку «Тратить + копить» (spend-max)
        final maxSemantics = tester.widget<Semantics>(
          find.descendant(of: maxBtn, matching: find.byType(Semantics)).first,
        );
        expect(maxSemantics.properties.selected, isTrue);

        // Текст не обрезается на ширине 320px при 1.25x
        final labelFinder = find.descendant(
          of: maxBtn,
          matching: find.text('Тратить + копить'),
        );
        final renderParagraph = tester.renderObject<RenderParagraph>(labelFinder);
        expect(renderParagraph.didExceedMaxLines, isFalse);

        // Точное пояснение из ТЗ
        expect(
          find.text(
            'Оплатите кэшбэком сколько можно. Кассир может списать меньше — например, чтобы доплатить без сдачи, — но не больше. С оплаты деньгами кэшбэк всё равно начислится',
          ),
          findsOneWidget,
        );

        // Нажатие «Копить», затем «Тратить + копить» → уходит spend: max
        await tester.ensureVisible(earnBtn);
        await tester.pumpAndSettle();
        await tester.tap(earnBtn);
        await tester.pumpAndSettle();
        expect(api.calls.last?.spend, SpendPref.earn);

        await tester.ensureVisible(maxBtn);
        await tester.pumpAndSettle();
        await tester.tap(maxBtn);
        await tester.pumpAndSettle();
        expect(api.calls.last?.spend, SpendPref.max);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'burn_keeps_cashback=true shows «Ҷамъ» and «Харҷ + ҷамъ» (TJ) without truncation on 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final api = _RecordingCodeApi(initialSpend: SpendPref.max);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('tj')),
              loyaltyApiProvider.overrideWithValue(api),
              meProvider.overrideWith(
                (ref) => _sampleAccount(burnKeepsCashback: true),
              ),
            ],
            child: MaterialApp(
              theme: PaykTheme.light,
              home: _withTextScale(1.25, const ClientCodeScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final earnBtn = find.byKey(const ValueKey('spend-earn'));
        final maxBtn = find.byKey(const ValueKey('spend-max'));
        await tester.scrollUntilVisible(earnBtn, 200);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: earnBtn, matching: find.text('Ҷамъ')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: maxBtn, matching: find.text('Харҷ + ҷамъ')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Бо кэшбэк ҳар қадар мумкин аст пардохт кунед. Кассир метавонад камтар харҷ кунад — масалан, барои пардохти иловагӣ бе бақия, — вале на зиёдтар. Аз пардохт бо пул кэшбэк ба ҳар ҳол ҳисоб мешавад',
          ),
          findsOneWidget,
        );

        final renderParagraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: maxBtn, matching: find.text('Харҷ + ҷамъ')),
        );
        expect(renderParagraph.didExceedMaxLines, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'burn_keeps_cashback=false keeps all 3 buttons with original labels',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);

        final api = _RecordingCodeApi(initialSpend: SpendPref.earn);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('ru')),
              loyaltyApiProvider.overrideWithValue(api),
              meProvider.overrideWith(
                (ref) => _sampleAccount(burnKeepsCashback: false),
              ),
            ],
            child: MaterialApp(
              theme: PaykTheme.light,
              home: const ClientCodeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('spend-earn')),
            matching: find.text('Копить'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('spend-keep')),
            matching: find.text('Тратить + копить'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('spend-max')),
            matching: find.text('Тратить'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('2. Raffle 6-digit & legacy 7-char promo codes (ce50dad)', () {
    test('RafflesResponse keeps 6-digit codes with leading zeros and 7-char codes as exact strings', () {
      final parsed = RafflesResponse.fromJson({
        'active_codes': 3,
        'current': {
          'id': 10,
          'title': 'Декабрьский розыгрыш',
          'prizes': 'Призы',
          'starts_on': '2026-12-01',
          'ends_on': '2026-12-31',
          'step_amount': 200,
          'winners_count': 2,
          'state': 'active',
        },
        'raffles': [
          {
            'id': 10,
            'title': 'Декабрьский розыгрыш',
            'prizes': 'Призы',
            'starts_on': '2026-12-01',
            'ends_on': '2026-12-31',
            'step_amount': 200,
            'winners_count': 2,
            'state': 'drawn',
            'codes': [
              {'code': '048291', 'state': 'active'},
              {'code': '482915', 'state': 'won', 'place': 1},
              {'code': '7KQ4MZP', 'state': 'active'},
            ],
            'winners': [
              {'code': '482915', 'place': 1},
              {'code': '7KQ4MZP', 'place': 2},
            ],
          },
        ],
      });

      final raffle = parsed.raffles.single;
      expect(raffle.codes.map((c) => c.code).toList(), ['048291', '482915', '7KQ4MZP']);
      expect(raffle.winners.map((w) => w.code).toList(), ['482915', '7KQ4MZP']);
    });

    testWidgets(
      'RafflesScreen labels each code as Промокод and renders 6-digit and 7-char codes completely on 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const response = RafflesResponse(
          current: RaffleInfo(
            id: 10,
            title: 'Декабрьский розыгрыш',
            prizes: 'Смартфон',
            startsOn: '2026-12-01',
            endsOn: '2026-12-31',
            stepAmount: 200,
            winnersCount: 2,
            state: 'drawn',
          ),
          activeCodes: 3,
          raffles: [
            RaffleInfo(
              id: 10,
              title: 'Декабрьский розыгрыш',
              prizes: 'Смартфон',
              startsOn: '2026-12-01',
              endsOn: '2026-12-31',
              stepAmount: 200,
              winnersCount: 2,
              state: 'drawn',
              codes: [
                RaffleCode(code: '048291', state: 'active'),
                RaffleCode(code: '482915', state: 'won', place: 1),
                RaffleCode(code: '7KQ4MZP', state: 'active'),
              ],
              winners: [
                RaffleWinner(code: '482915', place: 1),
                RaffleWinner(code: '7KQ4MZP', place: 2),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('ru')),
              rafflesProvider.overrideWith((ref) => response),
            ],
            child: MaterialApp(
              theme: PaykTheme.light,
              home: _withTextScale(1.25, const RafflesScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Промокод'), findsNWidgets(3));
        expect(find.text('048291'), findsOneWidget);
        expect(find.text('482915'), findsAtLeastNWidgets(1));
        expect(find.text('7KQ4MZP'), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('3. 1st of month refresh on app resume (30.11.2026)', () {
    testWidgets(
      'PaykApp re-fetches /me on resume from background and updates spend_month=0 and status',
      (tester) async {
        SharedPreferences.setMockInitialValues({'payk.onboarding': true});
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);

        final api = _MonthRolloverApi();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('ru')),
              loyaltyApiProvider.overrideWithValue(api),
              sessionProvider.overrideWith(_LoggedInSession.new),
              splashFinishedProvider.overrideWith(_SplashDone.new),
            ],
            child: const PaykApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 30 ноября: 2 500 смн, Силвер, баланс 320
        expect(api.meCalls, 1);
        expect(
          find.text('Покупки за месяц: 2\u00A0500\u00A0смн'),
          findsOneWidget,
        );
        expect(find.text('Силвер'), findsOneWidget);
        expect(find.textContaining('320,00'), findsAtLeastNWidgets(1));

        // Уходим в фон и возвращаемся 1 декабря
        await _simulateBackgroundAndResume(tester);

        // Сервер переспрошен: 0 смн, статус Стандарт, баланс 320 сохранился
        expect(api.meCalls, 2);
        expect(find.text('Покупки за месяц: 0\u00A0смн'), findsOneWidget);
        expect(find.text('Стандарт'), findsOneWidget);
        expect(find.textContaining('320,00'), findsAtLeastNWidgets(1));
      },
    );

    testWidgets(
      'ReceiptsTab re-fetches /me/receipts on resume from background',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);

        final api = _MonthRolloverApi();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(() => _TestLocale('ru')),
              loyaltyApiProvider.overrideWithValue(api),
              meProvider.overrideWith(
                (ref) => _sampleAccount(burnKeepsCashback: true),
              ),
              historyProvider.overrideWith((ref) => const []),
            ],
            child: MaterialApp(
              theme: PaykTheme.light,
              home: const HistoryScreen(initialTab: HistoryTab.bills),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(api.receiptsCalls, 1);
        expect(find.text('2 500,00 смн'), findsOneWidget);

        await _simulateBackgroundAndResume(tester);

        expect(api.receiptsCalls, 2);
        expect(find.text('0,00 смн'), findsOneWidget);
      },
    );
  });
}

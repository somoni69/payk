import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/theme/payk_colors.dart';
import 'package:payk/core/theme/payk_theme.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/friends/friends_screen.dart';
import 'package:payk/features/history/history_screen.dart';

class _FixedLocale extends LocaleController {
  _FixedLocale(this.value);
  final String value;

  @override
  String build() => value;
}

const _testAccount = Account(
  member: Member(
    firstName: 'Фарзод',
    lastName: 'Сомони',
    phone: '+992900000000',
    referralCode: 'SO-6384',
    messages: true,
    telegram: false,
  ),
  wallet: Wallet(
    status: 1,
    balance: 500,
    onHold: 0,
    debt: 0,
    spendMonth: 100,
    spendSupermarket: 60,
    spendClothes: 40,
    daysLeft: 20,
    keep: null,
    up: null,
    nextMonthStatus: 1,
    rates: ProgramRates(
      supermarket: Rate(earn: 0.02, burnCap: 0.01),
      clothes: Rate(earn: 0.05, burnCap: 0.10),
    ),
    todaySupermarket: 0,
    todayClothes: 0,
  ),
  store: 'MSX Алмоси',
  programEnabled: true,
);

void main() {
  group('Invitee.fromJson & displayName', () {
    test('combines first_name and last_name for level 2 invitees', () {
      final invitee = Invitee.fromJson({
        'phone': '+992 *** ** 67',
        'first_name': 'Алишер',
        'last_name': 'Рахимов',
        'level': 2,
        'earned': 15.5,
        'active_until': '2027-01-01T00:00:00Z',
      });

      expect(invitee.lastName, 'Рахимов');
      expect(invitee.displayName, 'Алишер Рахимов');
    });

    test(
      'shows only first_name without "null" or trailing space when level 3 has last_name: null',
      () {
        final invitee = Invitee.fromJson({
          'phone': '+992 *** ** 21',
          'first_name': 'Мадина',
          'last_name': null,
          'level': 3,
          'earned': 5.0,
          'active_until': '2027-01-01T00:00:00Z',
        });

        expect(invitee.lastName, isNull);
        expect(invitee.displayName, 'Мадина');
        expect(invitee.displayName, isNot(contains('null')));
        expect(invitee.displayName.endsWith(' '), isFalse);
      },
    );

    test('trims whitespace and handles empty or missing last_name cleanly', () {
      final whitespaceLast = Invitee.fromJson({
        'phone': '+992 *** ** 01',
        'first_name': ' Фирдавс ',
        'last_name': '   ',
        'level': 2,
        'earned': 0,
        'active_until': '2027-01-01T00:00:00Z',
      });
      final omittedLast = Invitee.fromJson({
        'phone': '+992 *** ** 02',
        'first_name': 'Зарина',
        'level': 3,
        'earned': 0,
        'active_until': '2027-01-01T00:00:00Z',
      });

      expect(whitespaceLast.displayName, 'Фирдавс');
      expect(omittedLast.displayName, 'Зарина');
    });
  });

  testWidgets(
    'FriendsScreen shows 2x2 stats (counters + total/month earnings), invitee names only, and no per-friend earnings',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Парсим через FriendsInfo.fromJson, как в реальном ответе GET /me/friends.
      final friends = FriendsInfo.fromJson({
        'code': 'SO-6384',
        'levels': [0.01, 0.005],
        'months': 12,
        'count_l1': 1,
        'count_l2': 1,
        'total': 125.50,
        'month': 42.00,
        'invitees': [
          {
            'phone': '+992 90 123 45 67',
            'first_name': 'Алишер',
            'last_name': 'Рахимов',
            'level': 2,
            'earned': 85.50,
            'active_until': '2027-05-10T00:00:00Z',
          },
          {
            'phone': '+992 90 765 43 21',
            'first_name': 'Мадина',
            'last_name': null,
            'level': 3,
            'earned': 40.00,
            'active_until': '2027-06-15T00:00:00Z',
          },
        ],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _FixedLocale('ru')),
            meProvider.overrideWith((ref) => _testAccount),
            friendsProvider.overrideWith((ref) => friends),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const FriendsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Сетка 2x2: счётчики друзей + «Получено всего» (зелёным) и «В этом месяце»
      expect(find.text('Ваши друзья'), findsOneWidget);
      expect(find.text('Их друзья'), findsOneWidget);
      expect(find.text('Получено всего'), findsOneWidget);
      expect(find.text('В этом месяце'), findsOneWidget);
      expect(find.text('125,50 смн'), findsOneWidget);
      expect(find.text('42,00 смн'), findsOneWidget);

      final totalText = tester.widget<Text>(find.text('125,50 смн'));
      expect(totalText.style?.color, PaykColors.success);
      expect(totalText.overflow, isNull);

      final monthText = tester.widget<Text>(find.text('42,00 смн'));
      expect(monthText.style?.color, PaykColors.textPrimary);
      expect(monthText.overflow, isNull);

      // Прокручиваем к списку приглашённых
      await tester.scrollUntilVisible(
        find.text('Мадина'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // level 2: имя + фамилия; level 3 (last_name: null): ровно имя без «null» и пробела
      expect(find.text('Алишер Рахимов'), findsOneWidget);
      expect(find.text('Мадина'), findsOneWidget);
      expect(find.text('Мадина '), findsNothing);
      expect(find.textContaining('null'), findsNothing);
      expect(find.text('А'), findsOneWidget);
      expect(find.text('М'), findsOneWidget);

      // Телефон, уровень/срок и начисленные суммы с чеков друзей скрыты
      expect(find.text('+992 90 123 45 67'), findsNothing);
      expect(find.text('+992 90 765 43 21'), findsNothing);
      expect(find.textContaining('Ваш друг'), findsNothing);
      expect(find.textContaining('активен до'), findsNothing);
      expect(find.textContaining('85,50'), findsNothing);
      expect(find.textContaining('40,00'), findsNothing);
    },
  );

  testWidgets(
    'FriendsScreen renders large total/month amounts on 320px without ellipsis or overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final friends = FriendsInfo.fromJson({
        'code': 'SO-6384',
        'levels': [0.01, 0.005],
        'months': 12,
        'count_l1': 12,
        'count_l2': 34,
        'total': 1234567.89,
        'month': 98765.43,
        'invitees': [],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _FixedLocale('ru')),
            meProvider.overrideWith((ref) => _testAccount),
            friendsProvider.overrideWith((ref) => friends),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const FriendsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final bigTotal = tester.widget<Text>(find.text('1 234 567,89 смн'));
      expect(bigTotal.style?.fontSize, 15.0);
      expect(bigTotal.overflow, isNull);

      final mediumMonth = tester.widget<Text>(find.text('98 765,43 смн'));
      expect(mediumMonth.style?.fontSize, 20.0);
      expect(mediumMonth.overflow, isNull);
    },
  );

  testWidgets(
    'HistoryScreen preserves friends accrual operations and checks tab',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final entries = [
        HistoryEntry(
          id: 101,
          type: 'referral',
          amount: 15.0,
          balanceAfter: 515.0,
          createdAt: DateTime(2026, 11, 30, 12, 30),
          note: 'С покупки друга',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localeProvider.overrideWith(() => _FixedLocale('ru')),
            meProvider.overrideWith((ref) => _testAccount),
            historyProvider.overrideWith((ref) => entries),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const HistoryScreen(initialCategory: 'friends'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Чеки'), findsOneWidget);
      expect(find.text('От друзей'), findsWidgets);
      expect(find.text('+15,00 смн'), findsOneWidget);
    },
  );
}

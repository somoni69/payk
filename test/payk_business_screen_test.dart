import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk/app/router.dart';
import 'package:payk/core/i18n/locale_controller.dart';
import 'package:payk/core/theme/payk_colors.dart';
import 'package:payk/core/theme/payk_theme.dart';
import 'package:payk/core/widgets/screen_skeletons.dart';
import 'package:payk/data/api/api_config.dart';
import 'package:payk/data/api/api_exception.dart';
import 'package:payk/data/api/loyalty_api.dart';
import 'package:payk/data/models/models.dart';
import 'package:payk/data/providers.dart';
import 'package:payk/features/auth/splash_screen.dart';
import 'package:payk/features/friends/friends_screen.dart';
import 'package:payk/features/showcase/payk_business_screen.dart';
import 'package:payk/features/showcase/want_payk_question.dart';

class _Locale extends LocaleController {
  _Locale(this.value);

  final String value;

  @override
  String build() => value;
}

Map<String, dynamic> _text(String ru, String tj) => {'ru': ru, 'tj': tj};

Map<String, dynamic> _single(
  String code, {
  int step = 1,
  int total = 9,
  Object? answer,
  bool canBack = true,
}) => {
  'code': code,
  'kind': 'single',
  'step': step,
  'total': total,
  'text': _text('Вопрос $code', 'Савол $code'),
  'options': [
    {'key': 'yes', 'ru': 'Да', 'tj': 'Бале'},
    {'key': 'no', 'ru': 'Нет', 'tj': 'Не'},
  ],
  'next_button': false,
  'can_back': canBack,
  'answer': answer,
};

final _multi = {
  'code': '1',
  'kind': 'multi',
  'step': 1,
  'total': 9,
  'text': _text('Чем занимаетесь?', 'Бо чӣ машғулед?'),
  'options': [
    {'key': 'clothes', 'ru': 'Одежда', 'tj': 'Либос'},
    {'key': 'other', 'ru': 'Другое', 'tj': 'Дигар'},
  ],
  'next_button': true,
  'can_back': false,
  'answer': null,
  'other': true,
  'other_hint': _text('Напишите', 'Нависед'),
};

final _cities = {
  'code': '8',
  'kind': 'cities',
  'step': 7,
  'total': 9,
  'text': _text('Города', 'Шаҳрҳо'),
  'options': [
    {'key': 'dushanbe', 'ru': 'Душанбе', 'tj': 'Душанбе'},
    {'key': 'khujand', 'ru': 'Худжанд', 'tj': 'Хуҷанд'},
    {'key': 'kulob', 'ru': 'Куляб', 'tj': 'Кӯлоб'},
  ],
  'next_button': true,
  'can_back': true,
  'answer': null,
  'min': 1,
  'max': 2,
  'pinned': ['dushanbe', 'khujand'],
};

/// Сервер опросника: отдаёт заранее заданные ответы и пишет, что пришло.
class _Api extends Fake implements LoyaltyApi {
  _Api({String stage = 'new', Map<String, dynamic>? question, this.lead})
    : state = {'stage': stage, 'question': question, 'lead': lead};

  Map<String, dynamic> state;
  Map<String, dynamic>? lead;
  Object? failure;

  /// Ошибка только у шагов, чтение состояния работает.
  Object? stepFailure;

  /// Что вернёт следующий шаг.
  Map<String, dynamic>? next;
  final calls = <String>[];
  final answers = <(String, Object)>[];

  Future<WpState> _reply(String call) async {
    calls.add(call);
    final error = failure ?? stepFailure;
    if (error != null) throw error;
    return WpState.fromJson({'question': next, 'lead': lead});
  }

  @override
  Future<WpState> wantPayk() async {
    calls.add('state');
    final error = failure;
    if (error != null) throw error;
    return WpState.fromJson(state);
  }

  @override
  Future<WpState> wantPaykStart() => _reply('start');

  @override
  Future<WpState> wantPaykBack() => _reply('back');

  @override
  Future<WpState> wantPaykLang(String lang) => _reply('lang:$lang');

  @override
  Future<WpState> wantPaykContact() => _reply('contact');

  @override
  Future<WpState> wantPaykNoBusiness() => _reply('no-business');

  @override
  Future<WpState> wantPaykAnswer(String code, Object value) {
    answers.add((code, value));
    return _reply('answer');
  }
}

Widget _screen(_Api api, {String locale = 'ru'}) {
  return ProviderScope(
    overrides: [
      localeProvider.overrideWith(() => _Locale(locale)),
      loyaltyApiProvider.overrideWithValue(api),
      meProvider.overrideWith((ref) => _account),
    ],
    child: MaterialApp(
      theme: PaykTheme.light,
      home: const PaykBusinessScreen(),
    ),
  );
}

Future<void> _settle(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('showcase feed keeps both languages and the image address', () {
    final feed = ShowcaseFeed.fromJson({
      'cards': [
        {
          'id': 7,
          'title_tj': 'Тоҷикӣ',
          'title_ru': 'Русский',
          'text_tj': 'матн',
          'text_ru': 'текст',
          'image_url': '/loyalty-app/showcase/img/sc_abc.jpg',
          'image_w': 800,
          'image_h': 400,
          'art': 'gem',
        },
      ],
      'lead_sent_today': true,
      'contact': {'name': 'Фарзод', 'phone': '992900112233'},
    });

    expect(feed.leadSentToday, isTrue);
    expect(feed.cards.single.titleFor('ru'), 'Русский');
    expect(feed.cards.single.titleFor('tj'), 'Тоҷикӣ');
    expect(feed.cards.single.aspectRatio, 2);
    expect(feed.contact.phone, '992900112233');
    expect(
      ApiConfig.url(feed.cards.single.imageUrl!),
      '${ApiConfig.root}/loyalty-app/showcase/img/sc_abc.jpg',
    );
    expect(
      ApiConfig.url('https://cdn.example/a.jpg'),
      'https://cdn.example/a.jpg',
    );
    expect(ShowcaseCard.fromJson({'id': 1, 'art': ''}).art, 'sparkles');
  });

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  VoidCallback? onPressed(WidgetTester tester, String value) =>
      tester.widget<WantPaykButton>(key(value)).onPressed;

  testWidgets(
    'multi question needs text for «Другое», single moves on itself',
    (tester) async {
      tall(tester);
      final api = _Api()..next = _multi;
      await _settle(tester, _screen(api));
      expect(
        find.text('Если у вас есть бизнес, нажмите здесь!'),
        findsOneWidget,
      );
      expect(find.text('Всего 1 минута'), findsOneWidget);

      await tester.tap(key('wp-want'));
      await tester.pumpAndSettle();
      expect(api.calls, ['state', 'start']);
      expect(find.text('1 из 9'), findsOneWidget);
      expect(key('wp-back'), findsNothing);
      expect(onPressed(tester, 'wp-next'), isNull);

      await tester.tap(key('wp-option-clothes'));
      await tester.tap(key('wp-option-other'));
      await tester.pumpAndSettle();
      expect(onPressed(tester, 'wp-next'), isNull);
      await tester.enterText(key('wp-other'), ' Мебель ');
      await tester.pumpAndSettle();

      api.next = _single('2', step: 2);
      await tester.tap(key('wp-next'));
      await tester.pumpAndSettle();
      expect(api.answers.single.$1, '1');
      expect(api.answers.single.$2, {
        'options': ['clothes', 'other'],
        'other': 'Мебель',
      });

      // Один ответ: 0,5 с подсветки, второе нажатие не считается.
      api
        ..next = null
        ..lead = {'status': 'active', 'call_preference': 'tomorrow'};
      await tester.tap(key('wp-option-yes'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(key('wp-option-no'));
      expect(api.answers, hasLength(1));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(api.answers.last, ('2', 'yes'));
      expect(
        find.text(
          'Спасибо! Представитель ПАЙК позвонит вам в выбранное время.',
        ),
        findsOneWidget,
      );
      expect(key('wp-contact'), findsNothing);
    },
  );

  testWidgets('back cancels the pending answer, language keeps the question', (
    tester,
  ) async {
    tall(tester);
    final api = _Api(
      stage: 'running',
      question: _single('6', step: 5, answer: 'no'),
    )..next = _single('5', step: 4, answer: 'yes');
    await _settle(tester, _screen(api));
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();
    expect(find.text('Вопрос 6'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.tap(find.text('Тоҷикӣ'));
    await tester.pumpAndSettle();
    expect(find.text('Савол 6'), findsOneWidget);
    expect(find.text('5 аз 9'), findsOneWidget);
    expect(api.calls, contains('lang:tj'));

    await tester.tap(key('wp-option-yes'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(key('wp-back'));
    await tester.pumpAndSettle(const Duration(milliseconds: 700));
    expect(api.answers, isEmpty);
    expect(find.text('Савол 5'), findsOneWidget);
  });

  testWidgets('cities: pinned first, search folds Tajik letters, max blocks', (
    tester,
  ) async {
    tall(tester);
    final api = _Api(stage: 'running', question: _cities);
    await _settle(tester, _screen(api));
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();
    expect(key('wp-option-kulob'), findsNothing);
    await tester.enterText(key('wp-city-search'), 'кулоб');
    await tester.pumpAndSettle();
    await tester.tap(key('wp-option-kulob'));
    await tester.enterText(key('wp-city-search'), '');
    await tester.pumpAndSettle();
    await tester.tap(key('wp-option-dushanbe'));
    await tester.pumpAndSettle();
    await tester.tap(key('wp-option-khujand'));
    await tester.pumpAndSettle();
    api.next = _single('9');
    await tester.tap(key('wp-next'));
    await tester.pumpAndSettle();
    expect(api.answers.single.$2, ['kulob', 'dushanbe']);
  });

  testWidgets('cities: own city option stays first, shares max, restores', (
    tester,
  ) async {
    tall(tester);
    final question = {
      ..._cities,
      'max': 2,
      'other': true,
      'other_label': _text('Указать свой город', 'Шаҳри худро нависед'),
      'other_hint': _text('Название города или района', 'Номи шаҳр ё ноҳия'),
    };
    final api = _Api(stage: 'running', question: question);
    await _settle(tester, _screen(api));
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();

    // Пункт виден над первым городом даже когда поиск ничего не нашёл.
    await tester.enterText(key('wp-city-search'), 'несуществующий');
    await tester.pumpAndSettle();
    expect(key('wp-own-city'), findsOneWidget);
    expect(key('wp-option-dushanbe'), findsNothing);

    await tester.enterText(key('wp-city-search'), '');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(key('wp-own-city')).dy,
      lessThan(tester.getTopLeft(key('wp-option-dushanbe')).dy),
    );

    // Свой город без текста блокирует «Далее»; с текстом можно отправить один.
    await tester.tap(key('wp-own-city'));
    await tester.pumpAndSettle();
    expect(onPressed(tester, 'wp-next'), isNull);
    await tester.enterText(key('wp-own-city-name'), ' Гарм ');
    await tester.pumpAndSettle();
    expect(onPressed(tester, 'wp-next'), isNotNull);

    // Вместе со своим городом можно выбрать ещё 1 (max = 2), третий блокируется.
    await tester.tap(key('wp-option-dushanbe'));
    await tester.pumpAndSettle();
    await tester.tap(key('wp-option-khujand'));
    await tester.pumpAndSettle();
    api.next = _single('9');
    await tester.tap(key('wp-next'));
    await tester.pumpAndSettle();
    expect(api.answers.single.$2, {
      'options': ['dushanbe'],
      'other': 'Гарм',
    });

    // Восстановление ответа при «Назад» заполняет поле и отмечает город.
    final restoredApi = _Api(
      stage: 'running',
      question: {
        ...question,
        'answer': {
          'options': ['dushanbe'],
          'other': 'Гарм',
        },
      },
    );
    await _settle(
      tester,
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          localeProvider.overrideWith(() => _Locale('ru')),
          loyaltyApiProvider.overrideWithValue(restoredApi),
          meProvider.overrideWith((ref) => _account),
        ],
        child: MaterialApp(
          theme: PaykTheme.light,
          home: const PaykBusinessScreen(),
        ),
      ),
    );
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(key('wp-own-city-name')).controller?.text,
      'Гарм',
    );
    expect(onPressed(tester, 'wp-next'), isNotNull);
  });

  testWidgets('done opens the menu, contact accepts the lead', (tester) async {
    tall(tester);
    final api = _Api(
      stage: 'done',
      lead: {'status': 'passive', 'call_preference': 'not_now'},
    );
    await _settle(tester, _screen(api));
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();
    expect(key('wp-again'), findsOneWidget);
    await tester.tap(key('wp-contact'));
    await tester.pumpAndSettle();
    expect(api.calls, ['state', 'contact']);
    expect(find.text('Ваша заявка принята'), findsOneWidget);
  });

  testWidgets('409 rereads the state, 422 keeps the question open', (
    tester,
  ) async {
    tall(tester);
    final api = _Api(stage: 'running', question: _single('3'));
    await _settle(tester, _screen(api));
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();
    api.failure = ApiException(422, 'Выберите ответ', code: 'answer');
    await tester.tap(key('wp-option-yes'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('Выберите ответ'), findsOneWidget);
    expect(find.text('Вопрос 3'), findsOneWidget);

    api.state = {'stage': 'running', 'question': _single('4'), 'lead': null};
    api
      ..failure = null
      ..stepFailure = ApiException(409, 'Уже не тот', code: 'question');
    await tester.tap(key('wp-option-yes'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('Вопрос 4'), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    tall(tester);
    final api = _Api()..failure = ApiException(0, 'Нет связи с сервером');
    await _settle(tester, _screen(api));
    expect(find.text('Нет связи с сервером'), findsOneWidget);

    api.failure = null;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(key('wp-first'), findsOneWidget);
  });

  testWidgets('the center tab opens PAYK for business', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _Api()..next = _single('1', canBack: false);
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => _LoggedIn()),
        splashFinishedProvider.overrideWith(() => _SplashDone()),
        meProvider.overrideWith((ref) => _account),
        historyProvider.overrideWith((ref) => const []),
        friendsProvider.overrideWith((ref) => _friends),
        loyaltyApiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: container.read(routerProvider)),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(routerProvider).state.matchedLocation, '/home');
    await tester.tap(find.bySemanticsLabel('PAYK для бизнеса'));
    await tester.pumpAndSettle();

    expect(container.read(routerProvider).state.matchedLocation, '/payk');
    await tester.tap(key('wp-want'));
    await tester.pumpAndSettle();
    expect(find.text('Вопрос 1'), findsOneWidget);

    // Повторное нажатие «P» — снова первый экран.
    await tester.tap(find.bySemanticsLabel('PAYK для бизнеса'));
    await tester.pumpAndSettle();
    expect(key('wp-first'), findsOneWidget);

    await tester.tap(key('wp-no-business'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'no-business');
    expect(container.read(routerProvider).state.matchedLocation, '/home');
  });

  testWidgets(
    'PaykBusinessScreen, FriendsScreen and their skeletons round header bottom corners like HomeHeader',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final roundedHeader = find.byWidgetPredicate((widget) {
        if (widget is! DecoratedBox) return false;
        final decoration = widget.decoration;
        if (decoration is! BoxDecoration) return false;
        return decoration.gradient == PaykColors.headerGradient &&
            decoration.borderRadius ==
                const BorderRadius.vertical(
                  bottom: Radius.circular(PaykRadius.header),
                );
      });

      await _settle(tester, _screen(_Api()));
      expect(roundedHeader, findsOneWidget);

      await _settle(
        tester,
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            localeProvider.overrideWith(() => _Locale('ru')),
            meProvider.overrideWith((ref) => _account),
            friendsProvider.overrideWith((ref) => _friends),
          ],
          child: MaterialApp(
            theme: PaykTheme.light,
            home: const FriendsScreen(),
          ),
        ),
      );
      expect(roundedHeader, findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: PaykTheme.light,
          home: const Scaffold(body: PaykBusinessSkeleton()),
        ),
      );
      await tester.pump();
      expect(roundedHeader, findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: PaykTheme.light,
          home: const Scaffold(body: FriendsSkeleton()),
        ),
      );
      await tester.pump();
      expect(roundedHeader, findsOneWidget);
    },
  );
}

class _LoggedIn extends SessionController {
  @override
  SessionState build() => const SessionState(
    ready: true,
    onboardingSeen: true,
    accessToken: 'access',
    refreshToken: 'refresh',
  );
}

class _SplashDone extends SplashGate {
  @override
  bool build() => true;
}

const _account = Account(
  member: Member(
    firstName: 'Фарзод',
    lastName: 'Сомони',
    phone: '+992900000000',
    referralCode: 'FARZOD',
  ),
  wallet: Wallet(
    status: 1,
    balance: 250,
    onHold: 0,
    debt: 0,
    spendMonth: 120,
    spendSupermarket: 70,
    spendClothes: 50,
    daysLeft: 20,
    keep: null,
    up: null,
    nextMonthStatus: 1,
    rates: ProgramRates(
      supermarket: Rate(earn: 0.03, burnCap: 0.5),
      clothes: Rate(earn: 0.05, burnCap: 0.5),
    ),
    todaySupermarket: 0,
    todayClothes: 0,
  ),
  store: 'Payk Store',
  programEnabled: true,
);

const _friends = FriendsInfo(
  code: 'FARZOD',
  levels: [0.05, 0.02],
  months: 6,
  countL1: 0,
  countL2: 0,
  total: 0,
  month: 0,
  invitees: [],
);

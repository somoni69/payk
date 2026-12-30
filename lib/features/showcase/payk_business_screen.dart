import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/screen_skeletons.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/telephone_3d_icon.dart';
import '../../data/api/api_exception.dart';
import '../../data/api/loyalty_api.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../home/home_screen.dart';
import 'want_payk_question.dart';

/// Нажатие «P» в нижнем меню — всегда первый экран, даже если «P» уже открыта.
class PaykHomeTickNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final paykHomeTickProvider = NotifierProvider<PaykHomeTickNotifier, int>(
  PaykHomeTickNotifier.new,
);

enum _View { first, question, finished, menu, accepted }

/// «Хочу ПАЙК» — центр нижнего меню: опросник для владельцев бизнеса
/// (30.12.2026). Состояние и вопросы хранит сервер, после последнего вопроса он
/// сам создаёт заявку.
class PaykBusinessScreen extends ConsumerStatefulWidget {
  const PaykBusinessScreen({super.key});

  @override
  ConsumerState<PaykBusinessScreen> createState() => _PaykBusinessScreenState();
}

class _PaykBusinessScreenState extends ConsumerState<PaykBusinessScreen> {
  final _scroll = ScrollController();
  var _view = _View.first;
  WpState? _state;
  String? _error;
  var _busy = false;
  var _armed = false;
  var _ticket = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ticket = ++_ticket;
    try {
      final state = await ref.read(loyaltyApiProvider).wantPayk();
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _state = state;
        _error = null;
        // Сервер принял шаг, а ответ до нас не дошёл: вопроса уже нет.
        if (_view == _View.question && state.question == null) {
          _view = state.lead != null ? _View.finished : _View.first;
        }
      });
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() => _error = errorText(error));
    }
  }

  void _show(_View view) {
    setState(() => _view = view);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Пока запрос идёт, второе нажатие не принимаем.
  Future<void> _run(
    Future<WpState> Function(LoyaltyApi api) call,
    void Function(WpState next) done,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    // Ответ прежней загрузки состояния уже устарел.
    _ticket++;
    try {
      final next = await call(ref.read(loyaltyApiProvider));
      if (mounted) done(next);
    } catch (error) {
      if (!mounted) return;
      showPaykMessage(context, errorText(error));
      // Вопрос уже не тот (второй телефон) или заявки нет — берём с сервера.
      if (error is ApiException && error.status == 409) await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _step(Future<WpState> Function(LoyaltyApi api) call) {
    _run(call, (next) {
      setState(() => _state = next);
      if (next.question != null) {
        _show(_View.question);
      } else {
        _show(_View.finished);
        ref.invalidate(meProvider);
      }
    });
  }

  void _want() {
    final state = _state;
    if (state == null) return;
    HapticFeedback.lightImpact();
    if (state.stage == 'done') {
      _show(_View.menu);
    } else if (state.question != null) {
      _show(_View.question);
    } else {
      _step((api) => api.wantPaykStart());
    }
  }

  void _noBusiness() {
    HapticFeedback.lightImpact();
    _run((api) => api.wantPaykNoBusiness(), (_) {
      ref.invalidate(meProvider);
      PaykMotion.go(context, '/home', fallback: () => const HomeScreen());
    });
  }

  void _contact() {
    HapticFeedback.lightImpact();
    _run((api) => api.wantPaykContact(), (_) => _show(_View.accepted));
  }

  void _setLocale(String code) {
    if (code == ref.read(localeProvider)) return;
    HapticFeedback.selectionClick();
    ref.read(localeProvider.notifier).set(code);
    // Язык запоминается в аккаунте; вопрос и ответы остаются на месте.
    ref.read(loyaltyApiProvider).wantPaykLang(code).ignore();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(paykHomeTickProvider, (_, _) {
      _armed = true;
      _show(_View.first);
      _load();
    });
    final visible = Visibility.of(context);
    if (visible && !_armed) {
      _armed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    if (!visible && _state == null && _error == null) {
      return const SizedBox.shrink();
    }

    final locale = ref.watch(localeProvider);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: PaykColors.canvas,
        body: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.only(bottom: 104),
          children: [
            _Hero(locale: locale),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _body(locale),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(String locale) {
    final state = _state;
    if (state == null) {
      if (_error == null) return const PaykBusinessCardsSkeleton();
      return SizedBox(
        height: 280,
        child: ErrorState(message: _error!, onRetry: _load),
      );
    }
    final question = state.question;
    return SoftPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SegmentedButton<String>(
              key: const ValueKey('wp-lang'),
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: PaykColors.brandSoft,
                selectedForegroundColor: PaykColors.primary,
                foregroundColor: PaykColors.textSecondary,
                side: const BorderSide(color: PaykColors.border),
              ),
              segments: const [
                ButtonSegment(value: 'tj', label: Text('Тоҷикӣ')),
                ButtonSegment(value: 'ru', label: Text('Русский')),
              ],
              selected: {locale},
              onSelectionChanged: (value) => _setLocale(value.first),
            ),
          ),
          const SizedBox(height: 18),
          switch (_view) {
            _View.question when question != null => WantPaykQuestion(
              key: ValueKey('wp-question-${question.code}'),
              question: question,
              locale: locale,
              busy: _busy,
              onAnswer: (value) =>
                  _step((api) => api.wantPaykAnswer(question.code, value)),
              onBack: () => _step((api) => api.wantPaykBack()),
            ),
            _View.finished => _Message(
              key: const ValueKey('wp-final'),
              icon: state.lead?.active == true
                  ? const Party3dIcon(size: 84)
                  : const Telephone3dIcon(size: 84),
              text: tr(
                locale,
                state.lead?.active == true
                    ? 'wp.finalActive'
                    : 'wp.finalPassive',
              ),
              actions: [
                if (state.lead?.active != true)
                  _button('wp-contact', 'wp.contact', locale, _contact),
              ],
            ),
            _View.menu => Column(
              key: const ValueKey('wp-menu'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _button('wp-contact', 'wp.contact', locale, _contact),
                const SizedBox(height: 10),
                _button(
                  'wp-again',
                  'wp.again',
                  locale,
                  () => _step((api) => api.wantPaykStart()),
                  primary: false,
                ),
              ],
            ),
            _View.accepted => _Message(
              key: const ValueKey('wp-accepted'),
              icon: const Party3dIcon(size: 84),
              text: tr(locale, 'wp.accepted'),
            ),
            _ => _Message(
              key: const ValueKey('wp-first'),
              icon: const Telephone3dIcon(size: 84),
              text: tr(locale, 'wp.first'),
              note: tr(locale, 'wp.minute'),
              actions: [
                _button('wp-want', 'wp.want', locale, _want),
                _button(
                  'wp-no-business',
                  'wp.noBusiness',
                  locale,
                  _noBusiness,
                  primary: false,
                ),
              ],
            ),
          },
        ],
      ),
    );
  }

  Widget _button(
    String key,
    String label,
    String locale,
    VoidCallback onPressed, {
    bool primary = true,
  }) => WantPaykButton(
    key: ValueKey(key),
    label: tr(locale, label),
    primary: primary,
    onPressed: _busy ? null : onPressed,
  );
}

/// Картинка, текст и кнопки: первый и финальные экраны опросника.
class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.icon,
    required this.text,
    this.note,
    this.actions = const [],
  });

  final Widget icon;
  final String text;
  final String? note;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: icon),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 18,
            height: 1.35,
            fontWeight: FontWeight.w700,
            color: PaykColors.textPrimary,
          ),
        ),
        if (note case final note?) ...[
          const SizedBox(height: 6),
          Text(
            note,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaykColors.textMuted,
            ),
          ),
        ],
        for (var i = 0; i < actions.length; i++) ...[
          SizedBox(height: i == 0 ? 20 : 10),
          actions[i],
        ],
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Тянется выше экрана: при оттягивании на iOS шапка уезжает вниз, цвет остаётся.
        const Positioned(
          top: -1000,
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: PaykColors.headerGradient,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(PaykRadius.header),
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(locale, 'payk.title'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.15,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr(locale, 'payk.subtitle'),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.92),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

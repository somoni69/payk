import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../data/models/models.dart';

/// Ответ успевает подсветиться, потом открывается следующий вопрос.
const _highlight = Duration(milliseconds: 500);

const _fold = {
  'ӯ': 'у',
  'ҷ': 'ч',
  'қ': 'к',
  'ғ': 'г',
  'ҳ': 'х',
  'ӣ': 'и',
  'ё': 'е',
};

/// Поиск не различает таджикские буквы и их русские пары: «кулоб» находит
/// «Кӯлоб».
String foldTajik(String text) => text.trim().toLowerCase().replaceAllMapped(
  RegExp('[ӯҷқғҳӣё]'),
  (m) => _fold[m[0]]!,
);

class WantPaykButton extends StatelessWidget {
  const WantPaykButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    const size = Size.fromHeight(50);
    return primary
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(minimumSize: size, shape: shape),
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(minimumSize: size, shape: shape),
            child: Text(label),
          );
  }
}

/// Один вопрос опросника «Хочу ПАЙК». На каждый вопрос — свой `key`: черновик
/// ответа не переходит на следующий.
class WantPaykQuestion extends StatefulWidget {
  const WantPaykQuestion({
    super.key,
    required this.question,
    required this.locale,
    required this.busy,
    required this.onAnswer,
    required this.onBack,
  });

  final WpQuestion question;
  final String locale;
  final bool busy;
  final ValueChanged<Object> onAnswer;
  final VoidCallback onBack;

  @override
  State<WantPaykQuestion> createState() => _WantPaykQuestionState();
}

class _WantPaykQuestionState extends State<WantPaykQuestion> {
  /// Выбранный вариант у `single` и `crm`.
  String? _single;

  /// Выбранные варианты у `multi` и города у `cities`.
  final _picked = <String>[];

  /// «Другое», название программы или поиск города.
  final _text = TextEditingController();

  /// «Указать свой город» в вопросе 8 — отдельно от поиска.
  final _ownCity = TextEditingController();
  var _hasOwnCity = false;
  Timer? _next;

  WpQuestion get _q => widget.question;

  @override
  void initState() {
    super.initState();
    // Прежний ответ подсвечиваем.
    final answer = _q.answer;
    if (_q.kind == 'cities') {
      if (answer is List) {
        _picked.addAll(answer.whereType<String>());
      } else if (answer is Map) {
        final options = answer['options'];
        if (options is List) _picked.addAll(options.whereType<String>());
        final other = answer['other'];
        if (other is String && other.trim().isNotEmpty) {
          _hasOwnCity = true;
          _ownCity.text = other;
        }
      }
    } else if (answer is String) {
      _single = answer;
    } else if (answer is List) {
      _picked.addAll(answer.whereType<String>());
    } else if (answer is Map) {
      final options = answer['options'];
      if (options is List) _picked.addAll(options.whereType<String>());
      final usage = answer['usage'];
      if (usage is String) _single = usage;
      final text = answer['name'] ?? answer['other'];
      if (text is String) _text.text = text;
    }
    _text.addListener(_changed);
    _ownCity.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _next?.cancel();
    _text.dispose();
    _ownCity.dispose();
    super.dispose();
  }

  bool get _canOwnCity => _q.kind == 'cities' && _q.other;
  int get _cityCount => _picked.length + (_hasOwnCity ? 1 : 0);
  bool get _citiesFull => _cityCount >= _q.max;

  void _toggleOwnCity() {
    if (widget.busy || (!_hasOwnCity && _citiesFull)) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_hasOwnCity) {
        _hasOwnCity = false;
        _ownCity.clear();
      } else {
        _hasOwnCity = true;
      }
    });
  }

  void _tap(String key) {
    if (widget.busy || _next != null) return;
    HapticFeedback.selectionClick();
    switch (_q.kind) {
      case 'multi':
        setState(() => _picked.remove(key) || _add(key));
      case 'cities':
        setState(() => _picked.remove(key) || _citiesFull || _add(key));
      case 'crm':
        setState(() => _single = key);
      default:
        setState(() => _single = key);
        if (_q.nextButton) return;
        _next = Timer(_highlight, () {
          _next = null;
          widget.onAnswer(key);
        });
    }
  }

  bool _add(String key) {
    _picked.add(key);
    return true;
  }

  void _back() {
    // «Назад» сразу после ответа: отложенный переход не нужен.
    _next?.cancel();
    _next = null;
    widget.onBack();
  }

  bool get _needsOther =>
      _q.kind == 'multi' && _q.other && _picked.contains('other');

  /// Готовый ответ; `null` — ещё не заполнен.
  Object? get _value {
    final text = _text.text.trim();
    return switch (_q.kind) {
      'multi' =>
        _picked.isEmpty || (_needsOther && text.isEmpty)
            ? null
            : {'options': _picked, 'other': _needsOther ? text : ''},
      'crm' =>
        text.isEmpty || _single == null
            ? null
            : {'name': text, 'usage': _single},
      'cities' => switch (_hasOwnCity) {
        true =>
          _cityCount < _q.min || _ownCity.text.trim().isEmpty
              ? null
              : {'options': _picked, 'other': _ownCity.text.trim()},
        false => _cityCount < _q.min ? null : _picked,
      },
      _ => _single,
    };
  }

  List<WpOption> get _options {
    if (_q.kind != 'cities') return _q.options;
    final needle = foldTajik(_text.text);
    // Без поиска — главные города; если сервер их не назвал, то все.
    if (needle.isEmpty) {
      return _q.pinned.isEmpty
          ? _q.options
          : [
              for (final o in _q.options)
                if (_q.pinned.contains(o.key)) o,
            ];
    }
    return [
      for (final o in _q.options)
        if (foldTajik(o.text.ru).contains(needle) ||
            foldTajik(o.text.tj).contains(needle))
          o,
    ];
  }

  Widget _field(
    String key,
    String? hint,
    int maxLength, {
    IconData? icon,
    TextEditingController? controller,
    bool autofocus = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: PaykColors.border),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: ValueKey(key),
        controller: controller ?? _text,
        autofocus: autofocus,
        maxLength: maxLength,
        enabled: !widget.busy,
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
          prefixIcon: icon == null ? null : Icon(icon, size: 20),
          filled: true,
          fillColor: PaykColors.sheet,
          border: border,
          enabledBorder: border,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final cities = _q.kind == 'cities';
    final value = _value;
    const note = TextStyle(
      fontFamily: 'Inter',
      fontSize: 13,
      height: 1.4,
      color: PaykColors.textMuted,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr(locale, 'wp.progress', {
            'n': '${_q.step}',
            'total': '${_q.total}',
          }),
          key: const ValueKey('wp-progress'),
          style: note.copyWith(
            fontWeight: FontWeight.w600,
            color: PaykColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: _q.total > 0 ? _q.step / _q.total : 0,
            minHeight: 6,
            color: PaykColors.primary,
            backgroundColor: PaykColors.surfaceNested,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _q.text.of(locale),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 19,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: PaykColors.textPrimary,
          ),
        ),
        if (_q.hint case final hint?) ...[
          const SizedBox(height: 6),
          Text(hint.of(locale), style: note),
        ],
        const SizedBox(height: 16),
        if (_q.kind == 'crm')
          _field('wp-crm-name', _q.nameHint?.of(locale), 120),
        if (cities) ...[
          _field(
            'wp-city-search',
            tr(locale, 'wp.search'),
            64,
            icon: Icons.search_rounded,
          ),
          if (_picked.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in _q.options)
                    if (_picked.contains(option.key))
                      InputChip(
                        key: ValueKey('wp-city-${option.key}'),
                        label: Text(option.text.of(locale)),
                        onDeleted: widget.busy ? null : () => _tap(option.key),
                      ),
                ],
              ),
            ),
        ],
        if (_canOwnCity) ...[
          _OptionCard(
            key: const ValueKey('wp-own-city'),
            label: _q.otherLabel?.of(locale) ?? '',
            picked: _hasOwnCity,
            enabled: !widget.busy && (_hasOwnCity || !_citiesFull),
            onTap: _toggleOwnCity,
          ),
          if (_hasOwnCity)
            _field(
              'wp-own-city-name',
              _q.otherHint?.of(locale),
              80,
              controller: _ownCity,
              autofocus: _ownCity.text.isEmpty,
            ),
        ],
        for (final option in _options)
          _OptionCard(
            key: ValueKey('wp-option-${option.key}'),
            label: option.text.of(locale),
            picked: _single == option.key || _picked.contains(option.key),
            enabled:
                !widget.busy &&
                (!cities || _picked.contains(option.key) || !_citiesFull),
            onTap: () => _tap(option.key),
          ),
        if (_needsOther) _field('wp-other', _q.otherHint?.of(locale), 160),
        if (_q.note case final text?) Text(text.of(locale), style: note),
        if (_q.canBack || _q.nextButton) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (_q.canBack)
                Expanded(
                  child: WantPaykButton(
                    key: const ValueKey('wp-back'),
                    label: tr(locale, 'wp.back'),
                    primary: false,
                    onPressed: widget.busy ? null : _back,
                  ),
                ),
              if (_q.canBack && _q.nextButton) const SizedBox(width: 10),
              if (_q.nextButton)
                Expanded(
                  child: WantPaykButton(
                    key: const ValueKey('wp-next'),
                    label: tr(locale, 'wp.next'),
                    onPressed: widget.busy || value == null
                        ? null
                        : () => widget.onAnswer(value),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Вариант ответа — карточка на всю ширину экрана.
class _OptionCard extends StatelessWidget {
  const _OptionCard({
    super.key,
    required this.label,
    required this.picked,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool picked;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: picked,
        button: true,
        child: Material(
          color: picked ? PaykColors.brandSoft : PaykColors.sheet,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: picked ? PaykColors.primary : PaykColors.border,
            ),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: picked
                            ? PaykColors.primary
                            : enabled
                            ? PaykColors.textPrimary
                            : PaykColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    picked
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 24,
                    color: picked ? PaykColors.primary : PaykColors.border,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

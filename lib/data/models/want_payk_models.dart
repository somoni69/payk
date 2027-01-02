import '../api/json_parse.dart';

/// Опросник «Хочу ПАЙК» за центральной кнопкой «P» (30.12.2026).
/// Тексты, варианты и порядок вопросов присылает сервер, сразу на двух языках.
class WpText {
  const WpText({required this.tj, required this.ru});

  final String tj;
  final String ru;

  String of(String locale) => locale == 'tj' ? tj : ru;

  static WpText? maybe(Object? raw) {
    if (raw is! Map) return null;
    return WpText(tj: asString(raw['tj']), ru: asString(raw['ru']));
  }
}

class WpOption {
  const WpOption({required this.key, required this.text});

  final String key;
  final WpText text;
}

class WpQuestion {
  const WpQuestion({
    required this.code,
    required this.kind,
    required this.step,
    required this.total,
    required this.text,
    required this.options,
    this.nextButton = false,
    this.canBack = false,
    this.answer,
    this.hint,
    this.note,
    this.other = false,
    this.otherLabel,
    this.otherHint,
    this.nameHint,
    this.min = 1,
    this.max = 4,
    this.pinned = const [],
  });

  final String code;

  /// `single` | `multi` | `crm` | `cities`.
  final String kind;
  final int step;
  final int total;
  final WpText text;
  final List<WpOption> options;
  final bool nextButton;
  final bool canBack;

  /// Прежний ответ в том же виде, в каком его отправляют.
  final Object? answer;
  final WpText? hint;
  final WpText? note;

  /// Можно вписать своё: «Другое» в вопросе 1, «Указать свой город» в вопросе 8.
  final bool other;

  /// Надпись пункта со своим вариантом (вопрос 8).
  final WpText? otherLabel;
  final WpText? otherHint;
  final WpText? nameHint;

  /// Границы выбора городов и города, которые видны без поиска.
  final int min;
  final int max;
  final List<String> pinned;

  factory WpQuestion.fromJson(Map<String, dynamic> json) {
    final options = json['options'];
    final pinned = json['pinned'];
    return WpQuestion(
      code: asString(json['code']),
      kind: asString(json['kind']),
      step: asInt(json['step']),
      total: asInt(json['total']),
      text: WpText.maybe(json['text']) ?? const WpText(tj: '', ru: ''),
      options: [
        if (options is List)
          for (final item in options)
            if (item is Map)
              WpOption(
                key: asString(item['key']),
                text: WpText(
                  tj: asString(item['tj']),
                  ru: asString(item['ru']),
                ),
              ),
      ],
      nextButton: json['next_button'] == true,
      canBack: json['can_back'] == true,
      answer: json['answer'],
      hint: WpText.maybe(json['hint']),
      note: WpText.maybe(json['note']),
      other: json['other'] == true,
      otherLabel: WpText.maybe(json['other_label']),
      otherHint: WpText.maybe(json['other_hint']),
      nameHint: WpText.maybe(json['name_hint']),
      min: asIntOrNull(json['min']) ?? 1,
      max: asIntOrNull(json['max']) ?? 4,
      pinned: [
        if (pinned is List)
          for (final item in pinned) asString(item),
      ],
    );
  }
}

/// Заявка глазами клиента.
class WpLead {
  const WpLead({required this.active});

  /// Клиент просил позвонить; иначе («не сейчас») — предлагаем связаться позже.
  final bool active;

  static WpLead? maybe(Object? raw) =>
      raw is Map ? WpLead(active: raw['status'] == 'active') : null;
}

/// Состояние экрана или ответ шага: вопрос или, если опросник закончен, заявка.
class WpState {
  const WpState({this.stage = 'new', this.question, this.lead});

  /// `new` | `running` | `done`.
  final String stage;
  final WpQuestion? question;
  final WpLead? lead;

  factory WpState.fromJson(Map<String, dynamic> json) {
    final question = json['question'] is Map
        ? WpQuestion.fromJson(asMap(json['question']))
        : null;
    final stage = asString(json['stage']);
    return WpState(
      stage: stage.isNotEmpty ? stage : (question != null ? 'running' : 'done'),
      question: question,
      lead: WpLead.maybe(json['lead']),
    );
  }
}

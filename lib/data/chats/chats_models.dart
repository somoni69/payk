import '../api/json_parse.dart';
import '../jobs/jobs_models.dart';

/// Карточки ДР, под которыми показывается блок загрузки фото паспорта (пока подарок скрыт).
const List<String> passportUploadCardKinds = [
  'bday_ask',
  'bday_photo_bad',
  'bday_doc_type',
  'bday_rejected',
];

/// Магазин, с которым переписывается клиент (название и логотип).
class ChatCompany {
  const ChatCompany({
    required this.storeId,
    required this.name,
    this.logo,
  });

  final int storeId;
  final String name;
  final String? logo;

  factory ChatCompany.fromJson(Map<String, dynamic> json) {
    return ChatCompany(
      storeId: asInt(json['store_id']),
      name: asString(json['name']),
      logo: asStringOrNull(json['logo']),
    );
  }
}

/// Диалог клиента со своим магазином (`topic: "store"`).
class StoreThread {
  const StoreThread({
    required this.id,
    required this.company,
    this.topic = 'store',
    this.lastText,
    this.lastAt,
    this.memberUnread = 0,
    this.staffReadAt,
  });

  final int id;
  final String topic;
  final ChatCompany company;
  final String? lastText;
  final String? lastAt;
  final int memberUnread;
  final String? staffReadAt;

  factory StoreThread.fromJson(Map<String, dynamic> json) {
    final topic = asString(json['topic']);
    return StoreThread(
      id: asInt(json['id']),
      topic: topic.isEmpty ? 'store' : topic,
      company: ChatCompany.fromJson(asMap(json['company'])),
      lastText: asStringOrNull(json['last_text']),
      lastAt: asStringOrNull(json['last_at']),
      memberUnread: asInt(json['member_unread']),
      staffReadAt: asStringOrNull(json['staff_read_at']),
    );
  }
}

/// Кнопка карточки в чате: с `route` — переход в приложении, без — ответ магазину (`POST …/action`).
class ChatCardButton {
  const ChatCardButton({
    required this.id,
    required this.tj,
    required this.ru,
    this.route,
  });

  final String id;
  final String tj;
  final String ru;
  final String? route;

  String label(String locale) {
    final primary = locale == 'tj' ? tj : ru;
    final secondary = locale == 'tj' ? ru : tj;
    return primary.trim().isNotEmpty ? primary.trim() : secondary.trim();
  }

  factory ChatCardButton.fromJson(Map<String, dynamic> json) {
    return ChatCardButton(
      id: asString(json['id']),
      tj: asString(json['tj']),
      ru: asString(json['ru']),
      route: asStringOrNull(json['route']),
    );
  }
}

/// Выбранный клиентом ответ на карточке.
class ChatCardDone {
  const ChatCardDone({required this.action, required this.at});

  final String action;
  final String at;

  factory ChatCardDone.fromJson(Map<String, dynamic> json) {
    return ChatCardDone(
      action: asString(json['action']),
      at: asString(json['at']),
    );
  }
}

/// Карточка поздравления, проверки паспорта или личного подарка в чате магазина.
class ChatCard {
  const ChatCard({
    required this.type,
    required this.kind,
    this.buttons = const [],
    this.data = const {},
    this.done,
  });

  final String type;
  final String kind;
  final List<ChatCardButton> buttons;
  final Map<String, dynamic> data;
  final ChatCardDone? done;

  factory ChatCard.fromJson(Map<String, dynamic> json) {
    final rawButtons = json['buttons'];
    final rawData = json['data'];
    final rawDone = json['done'];
    return ChatCard(
      type: asString(json['type']),
      kind: asString(json['kind']),
      buttons: rawButtons is List
          ? [for (final item in rawButtons) ChatCardButton.fromJson(asMap(item))]
          : const [],
      data: rawData is Map ? asMap(rawData) : const {},
      done: rawDone is Map ? ChatCardDone.fromJson(asMap(rawDone)) : null,
    );
  }
}

/// Сообщение чата магазина (`text`, `photo`, `file`, `card`).
class StoreChatMessage {
  const StoreChatMessage({
    required this.id,
    required this.threadId,
    required this.side,
    required this.kind,
    required this.createdAt,
    this.text,
    this.file,
    this.deliveredAt,
    this.readAt,
    this.staffName,
    this.isAuto = false,
    this.card,
    this.editedAt,
  });

  final int id;
  final int threadId;
  final String side; // 'member' | 'staff'
  final String kind; // 'text' | 'photo' | 'file' | 'card'
  final String? text;
  final JobFileRow? file;
  final String createdAt;
  final String? deliveredAt;
  final String? readAt;
  final String? staffName;
  final bool isAuto;
  final ChatCard? card;

  /// Когда сотрудник исправил текст после отправки; `null` — не исправляли.
  final String? editedAt;

  String get tickStatus {
    if (readAt != null && readAt!.isNotEmpty) return 'read';
    if (deliveredAt != null && deliveredAt!.isNotEmpty) return 'delivered';
    return 'sent';
  }

  factory StoreChatMessage.fromJson(Map<String, dynamic> json) {
    final rawKind = asString(json['kind']);
    final rawSide = asString(json['side']);
    return StoreChatMessage(
      id: asInt(json['id']),
      threadId: asInt(json['thread_id']),
      side: rawSide.isEmpty ? 'member' : rawSide,
      kind: rawKind.isEmpty ? 'text' : rawKind,
      text: asStringOrNull(json['text']),
      file: json['file'] is Map ? JobFileRow.fromJson(asMap(json['file'])) : null,
      createdAt: asString(json['created_at']),
      deliveredAt: asStringOrNull(json['delivered_at']),
      readAt: asStringOrNull(json['read_at']),
      staffName: asStringOrNull(json['staff_name']),
      isAuto: json['is_auto'] == true,
      card: json['card'] is Map ? ChatCard.fromJson(asMap(json['card'])) : null,
      editedAt: asStringOrNull(json['edited_at']),
    );
  }
}

/// Запись магазина в списке «Чаты».
class StoreChatEntry {
  const StoreChatEntry({required this.company, this.thread});

  final ChatCompany company;
  final StoreThread? thread;

  factory StoreChatEntry.fromJson(Map<String, dynamic> json) {
    return StoreChatEntry(
      company: ChatCompany.fromJson(asMap(json['company'])),
      thread: json['thread'] is Map
          ? StoreThread.fromJson(asMap(json['thread']))
          : null,
    );
  }
}

/// Ответ `GET /me/chats`: свой магазин первым и чаты вакансий ниже.
class ChatsList {
  const ChatsList({
    required this.store,
    this.stores = const [],
    this.jobs = const [],
  });

  final StoreChatEntry store;

  /// Чаты других компаний ПАЙК с тем же номером телефона.
  final List<StoreThread> stores;
  final List<JobThread> jobs;

  factory ChatsList.fromJson(Map<String, dynamic> json) {
    final rawJobs = json['jobs'];
    final rawStores = json['stores'];
    return ChatsList(
      store: StoreChatEntry.fromJson(asMap(json['store'])),
      stores: rawStores is List
          ? [for (final item in rawStores) StoreThread.fromJson(asMap(item))]
          : const [],
      jobs: rawJobs is List
          ? [for (final item in rawJobs) JobThread.fromJson(asMap(item))]
          : const [],
    );
  }
}

/// Ответ `GET /me/chats/{id}/messages`.
class StoreChatPage {
  const StoreChatPage({
    required this.thread,
    required this.items,
    this.edited = const [],
  });

  final StoreThread thread;
  final List<StoreChatMessage> items;

  /// Исправленные сообщения с id не больше `after` (до 50 последних);
  /// одни и те же приходят в каждом ответе.
  final List<StoreChatMessage> edited;

  factory StoreChatPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final rawEdited = json['edited'];
    return StoreChatPage(
      thread: StoreThread.fromJson(asMap(json['thread'])),
      items: raw is List
          ? [for (final item in raw) StoreChatMessage.fromJson(asMap(item))]
          : const [],
      edited: rawEdited is List
          ? [
              for (final item in rawEdited)
                StoreChatMessage.fromJson(asMap(item)),
            ]
          : const [],
    );
  }
}

/// Ответ `POST /me/chats/{id}/action`.
class ChatActionResult {
  const ChatActionResult({this.message, this.added = const []});

  final String? message;
  final List<String> added;

  factory ChatActionResult.fromJson(Map<String, dynamic> json) {
    final rawAdded = json['added'];
    return ChatActionResult(
      message: asStringOrNull(json['message']),
      added: rawAdded is List
          ? [for (final item in rawAdded) asString(item)]
          : const [],
    );
  }
}

// =============================================================================
// Подарок ко дню рождения (сертификат)
// =============================================================================

/// Вариант подарка ко дню рождения: `amount` (скидка) или `item` (товар/торт).
class GiftOption {
  const GiftOption({
    required this.key,
    required this.type,
    this.nameTj,
    this.nameRu,
    this.amount = 0,
    this.percent,
    this.minBill = 0,
    this.burn = true,
    this.photo,
  });

  final String key;

  /// `amount` — скидка на один чек, `item` — товар (торт),
  /// `percent` — скидка на каждый чек до конца срока.
  final String type;
  final String? nameTj;
  final String? nameRu;
  final double amount;

  /// Скидка в процентах — только у `percent`.
  final double? percent;
  final double minBill;

  /// `false` — с этим подарком накопленный кэшбэк в чеке не тратится.
  final bool burn;
  final String? photo;

  factory GiftOption.fromJson(Map<String, dynamic> json) {
    final type = asString(json['type']);
    return GiftOption(
      key: asString(json['key']),
      type: type.isEmpty ? 'amount' : type,
      nameTj: asStringOrNull(json['name_tj']),
      nameRu: asStringOrNull(json['name_ru']),
      amount: asMoney(json['amount']),
      percent: asMoneyOrNull(json['percent']),
      minBill: asMoney(json['min_bill']),
      burn: json['burn'] != false,
      photo: asStringOrNull(json['photo']),
    );
  }
}

/// Итог скидки % по чекам подарка (за вычетом возвратов).
class GiftPct {
  const GiftPct({
    required this.bills,
    required this.saved,
    required this.cashback,
  });

  final int bills;
  final double saved;
  final double cashback;

  factory GiftPct.fromJson(Map<String, dynamic> json) {
    return GiftPct(
      bills: asInt(json['bills']),
      saved: asMoney(json['saved']),
      cashback: asMoney(json['cashback']),
    );
  }
}

/// Заказ торта заранее: параметры у выбранного торта. Время — по Душанбе,
/// показываем как пришло.
class GiftCake {
  const GiftCake({
    this.enabled = true,
    this.canOrder = false,
    this.minHours = 0,
    this.hoursFrom = '10:00',
    this.hoursTo = '22:00',
    this.maxGuests = 1,
    this.step = 30,
    this.first,
    this.last,
    this.nameTj,
    this.nameRu,
    this.descTj,
    this.descRu,
    this.photo,
  });

  final bool enabled;

  /// Можно оформить новый заказ.
  final bool canOrder;

  /// Заказать, изменить и отменить — не позже чем за столько часов до визита.
  final int minHours;
  final String hoursFrom;
  final String hoursTo;
  final int maxGuests;
  final int step;

  /// `ГГГГ-ММ-ДДTЧЧ:ММ` — ближайший и последний слоты; `null` — слотов нет.
  final String? first;
  final String? last;
  final String? nameTj;
  final String? nameRu;
  final String? descTj;
  final String? descRu;
  final String? photo;

  factory GiftCake.fromJson(Map<String, dynamic> json) {
    String hhmm(Object? raw, String fallback) {
      final text = asString(raw);
      return RegExp(r'^\d{2}:\d{2}').hasMatch(text)
          ? text.substring(0, 5)
          : fallback;
    }

    String? slot(Object? raw) {
      final text = asString(raw);
      return RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}').hasMatch(text)
          ? text.substring(0, 16)
          : null;
    }

    final step = asInt(json['step']);
    final guests = asInt(json['max_guests']);
    return GiftCake(
      enabled: json['enabled'] == true,
      canOrder: json['can_order'] == true,
      minHours: asInt(json['min_hours']),
      hoursFrom: hhmm(json['hours_from'], '10:00'),
      hoursTo: hhmm(json['hours_to'], '22:00'),
      maxGuests: guests > 0 ? guests : 1,
      step: step > 0 ? step : 30,
      first: slot(json['first']),
      last: slot(json['last']),
      nameTj: asStringOrNull(json['name_tj']),
      nameRu: asStringOrNull(json['name_ru']),
      descTj: asStringOrNull(json['desc_tj']),
      descRu: asStringOrNull(json['desc_ru']),
      photo: asStringOrNull(json['photo']),
    );
  }
}

/// Последний заказ торта: `new` | `accepted` | `declined` | `cancelled` |
/// `done` | `missed`.
class CakeOrder {
  const CakeOrder({
    required this.id,
    required this.status,
    required this.visitDate,
    required this.visitTime,
    required this.guests,
    this.comment,
    this.declineReason,
    this.canChange = false,
  });

  final int id;
  final String status;

  /// `ГГГГ-ММ-ДД` и `ЧЧ:ММ` по Душанбе.
  final String visitDate;
  final String visitTime;
  final int guests;
  final String? comment;
  final String? declineReason;
  final bool canChange;

  /// Ресторан ждёт клиента.
  bool get isLive => status == 'new' || status == 'accepted';

  factory CakeOrder.fromJson(Map<String, dynamic> json) {
    return CakeOrder(
      id: asInt(json['id']),
      status: asString(json['status']),
      visitDate: asString(json['visit_date']),
      visitTime: asString(json['visit_time']),
      guests: asInt(json['guests']),
      comment: asStringOrNull(json['comment']),
      declineReason: asStringOrNull(json['decline_reason']),
      canChange: json['can_change'] == true,
    );
  }
}

/// Сведения об использовании сертификата.
class GiftUsed {
  const GiftUsed({
    this.option,
    this.nameTj,
    this.nameRu,
    this.at,
    this.terminal,
  });

  final String? option;
  final String? nameTj;
  final String? nameRu;
  final String? at;
  final String? terminal;

  factory GiftUsed.fromJson(Map<String, dynamic> json) {
    return GiftUsed(
      option: asStringOrNull(json['option']),
      nameTj: asStringOrNull(json['name_tj']),
      nameRu: asStringOrNull(json['name_ru']),
      at: asStringOrNull(json['at']),
      terminal: asStringOrNull(json['terminal']),
    );
  }
}

/// Сертификат ко дню рождения (`GET /me` → `gift`, `GET /me/gifts` → `items[]`).
class GiftView {
  const GiftView({
    required this.id,
    required this.status,
    required this.bday,
    required this.validFrom,
    required this.validTo,
    required this.startsAt,
    required this.endsAt,
    this.chooseUntil = '',
    this.checking = false,
    this.options = const [],
    this.chosen,
    this.canChoose = false,
    this.canOpen = true,
    this.pct,
    this.autoBonus = 0,
    this.used,
    this.replacedAt,
    this.company,
    this.threadId,
    this.canShare = false,
    this.cake,
    this.cakeOrder,
  });

  final int id;


  /// `hidden` | `issued` | `in_use` | `used` | `auto` | `replaced` (до 09.12) |
  /// `expired` | `cancelled`.
  final String status;
  final String bday;
  final String validFrom;
  final String validTo;
  final String startsAt;
  final String endsAt;

  /// Последний день выбора подарка (включительно).
  final String chooseUntil;
  final bool checking;

  /// Варианты видны и до подтверждения даты.
  final List<GiftOption> options;

  /// Выбранный вариант; `null` — ещё не выбран.
  final GiftOption? chosen;

  /// Выбрать или сменить вариант ещё можно.
  final bool canChoose;

  /// Скрытый подарок ещё можно открыть фото паспорта.
  final bool canOpen;

  /// Итог скидки %; `null` — выбрана не скидка.
  final GiftPct? pct;

  /// Автобонус, если подарок не выбран в срок (0 — нет).
  final double autoBonus;
  final GiftUsed? used;

  /// Когда зачислен автобонус (до 09.12 — когда заменён на бонусы).
  final String? replacedAt;
  final ChatCompany? company;
  final int? threadId;

  /// Показать «Поделиться открыткой».
  final bool canShare;
  final GiftCake? cake;
  final CakeOrder? cakeOrder;

  bool get isLive =>
      status == 'hidden' || status == 'issued' || status == 'in_use';

  /// Подарок выбран и его срок ещё идёт.
  bool get isChosenLive =>
      chosen != null && (status == 'issued' || status == 'in_use');

  factory GiftView.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    return GiftView(
      id: asInt(json['id']),
      status: asString(json['status']),
      bday: asString(json['bday']),
      validFrom: asString(json['valid_from']),
      validTo: asString(json['valid_to']),
      startsAt: asString(json['starts_at']),
      endsAt: asString(json['ends_at']),
      chooseUntil: asString(json['choose_until']),
      checking: json['checking'] == true,
      options: rawOptions is List
          ? [for (final item in rawOptions) GiftOption.fromJson(asMap(item))]
          : const [],
      chosen: json['chosen'] is Map
          ? GiftOption.fromJson(asMap(json['chosen']))
          : null,
      canChoose: json['can_choose'] == true,
      canOpen: json['can_open'] != false,
      pct: json['pct'] is Map ? GiftPct.fromJson(asMap(json['pct'])) : null,
      autoBonus: asMoney(json['auto_bonus']),
      used: json['used'] is Map ? GiftUsed.fromJson(asMap(json['used'])) : null,
      replacedAt: asStringOrNull(json['replaced_at']),
      company: json['company'] is Map
          ? ChatCompany.fromJson(asMap(json['company']))
          : null,
      threadId: asIntOrNull(json['thread_id']),
      canShare: json['can_share'] == true,
      cake: json['cake'] is Map ? GiftCake.fromJson(asMap(json['cake'])) : null,
      cakeOrder: json['cake_order'] is Map
          ? CakeOrder.fromJson(asMap(json['cake_order']))
          : null,
    );
  }
}

/// Чем была скидка в чеке, когда она ко дню рождения близкого.
const String relativeGift = 'relative';

/// Подарок в открытом чеке (`GET /me/pending` → `pending.gift`).
class PendingGift {
  const PendingGift({
    required this.couponId,
    this.here = false,
    this.option,
    this.type,
    this.nameTj,
    this.nameRu,
    this.amount = 0,
    this.minBill = 0,
    this.burn = true,
    this.photo,
    this.code = false,
    this.applied = false,
    this.usable = false,
    this.note,
  });

  final int couponId;
  final bool here;
  final String? option;
  final String? type;
  final String? nameTj;
  final String? nameRu;
  final double amount;
  final double minBill;

  /// `false` — с подарком накопленный кэшбэк в этом чеке не тратится.
  final bool burn;
  final String? photo;
  final bool code;
  final bool applied;
  final bool usable;
  final String? note;

  /// Это скидка ко дню рождения близкого, а не свой подарок.
  bool get isRelative => option == relativeGift;

  factory PendingGift.fromJson(Map<String, dynamic> json) {
    return PendingGift(
      couponId: asInt(json['coupon_id']),
      here: json['here'] == true,
      option: asStringOrNull(json['option']),
      type: asStringOrNull(json['type']),
      nameTj: asStringOrNull(json['name_tj']),
      nameRu: asStringOrNull(json['name_ru']),
      amount: asMoney(json['amount']),
      minBill: asMoney(json['min_bill']),
      burn: json['burn'] != false,
      photo: asStringOrNull(json['photo']),
      code: json['code'] == true,
      applied: json['applied'] == true,
      usable: json['usable'] == true,
      note: asStringOrNull(json['note']),
    );
  }
}

/// Ответ `GET /me/gifts`.
class GiftsListResponse {
  const GiftsListResponse({required this.items, this.now});

  final List<GiftView> items;
  final String? now;

  factory GiftsListResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return GiftsListResponse(
      items: raw is List
          ? [for (final item in raw) GiftView.fromJson(asMap(item))]
          : const [],
      now: asStringOrNull(json['now']),
    );
  }
}

// =============================================================================
// Личный подарок от магазина (08.12.2026)
// =============================================================================

/// Личный подарок (`sent` | `picked` | `expired` | `cancelled`).
class PersonalGiftItem {
  const PersonalGiftItem({
    required this.id,
    required this.name,
    required this.validTo,
    required this.status,
    required this.sentAt,
    this.size,
    this.photo,
    this.note,
    this.pickedAt,
    this.company,
    this.threadId,
  });

  final int id;
  final String name;
  final String? size;
  final String? photo;
  final String? note;
  final String validTo;
  final String status; // sent | picked | expired | cancelled
  final String sentAt;
  final String? pickedAt;
  final ChatCompany? company;
  final int? threadId;

  bool get isWaiting => status == 'sent';

  factory PersonalGiftItem.fromJson(Map<String, dynamic> json) {
    final rawStatus = asString(json['status']);
    return PersonalGiftItem(
      id: asInt(json['id']),
      name: asString(json['name']),
      size: asStringOrNull(json['size']),
      photo: asStringOrNull(json['photo']),
      note: asStringOrNull(json['note']),
      validTo: asString(json['valid_to']),
      status: rawStatus.isEmpty ? 'sent' : rawStatus,
      sentAt: asString(json['sent_at']),
      pickedAt: asStringOrNull(json['picked_at']),
      company: json['company'] is Map
          ? ChatCompany.fromJson(asMap(json['company']))
          : null,
      threadId: asIntOrNull(json['thread_id']),
    );
  }
}

/// Ответ `GET /me/personal-gifts`.
class PersonalGiftsResponse {
  const PersonalGiftsResponse({required this.items, this.now});

  final List<PersonalGiftItem> items;
  final String? now;

  factory PersonalGiftsResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return PersonalGiftsResponse(
      items: raw is List
          ? [for (final item in raw) PersonalGiftItem.fromJson(asMap(item))]
          : const [],
      now: asStringOrNull(json['now']),
    );
  }
}

// =============================================================================
// Проверка паспорта и «Исправить дату» (07.12.2026)
// =============================================================================

/// Ответ `POST /me/birthday/ask`.
class PassportAskResult {
  const PassportAskResult({required this.threadId, required this.messageId});

  final int threadId;
  final int messageId;

  factory PassportAskResult.fromJson(Map<String, dynamic> json) {
    return PassportAskResult(
      threadId: asInt(json['thread_id']),
      messageId: asInt(json['message_id']),
    );
  }
}

/// Ответ `POST /me/birthday/passport`.
class PassportSubmitResult {
  const PassportSubmitResult({required this.checkId, required this.threadId});

  final int checkId;
  final int threadId;

  factory PassportSubmitResult.fromJson(Map<String, dynamic> json) {
    return PassportSubmitResult(
      checkId: asInt(json['check_id']),
      threadId: asInt(json['thread_id']),
    );
  }
}

/// Ответ `POST /me/birthday/date`.
class FixDateResult {
  const FixDateResult({required this.result, required this.date});

  /// `issued` — подарок открыт сразу; `fixed` — дата исправлена, день рождения впереди.
  final String result;
  final String date;

  bool get isIssued => result == 'issued';

  factory FixDateResult.fromJson(Map<String, dynamic> json) {
    return FixDateResult(
      result: asString(json['result']),
      date: asString(json['date']),
    );
  }
}

// =============================================================================
// Блок дня рождения на весь год, открытка и близкие (09–30.12.2026)
// =============================================================================

/// Блок «Подарок ко дню рождения» в разделе магазина (`GET /me/birthday`).
class BirthdayBlock {
  const BirthdayBlock({
    required this.enabled,
    this.bday,
    this.daysLeft = 0,
    this.verified = false,
    this.checking = false,
    this.canVerify = false,
    this.windowFrom,
    this.windowTo,
    this.options = const [],
    this.autoBonus = 0,
    this.cert,
  });

  /// `false` — подарок выключен, блока нет.
  final bool enabled;

  /// `null` — даты рождения в профиле нет.
  final String? bday;
  final int daysLeft;
  final bool verified;
  final bool checking;
  final bool canVerify;
  final String? windowFrom;
  final String? windowTo;
  final List<GiftOption> options;
  final double autoBonus;

  /// Подарок окна, которое идёт сегодня.
  final GiftView? cert;

  factory BirthdayBlock.fromJson(Map<String, dynamic> json) {
    final window = json['window'] is Map ? asMap(json['window']) : null;
    final options = json['options'];
    return BirthdayBlock(
      enabled: json['enabled'] == true,
      bday: asStringOrNull(json['bday']),
      daysLeft: asInt(json['days_left']),
      verified: json['verified'] == true,
      checking: json['checking'] == true,
      canVerify: json['can_verify'] == true,
      windowFrom: window == null ? null : asStringOrNull(window['from']),
      windowTo: window == null ? null : asStringOrNull(window['valid_to']),
      options: options is List
          ? [for (final item in options) GiftOption.fromJson(asMap(item))]
          : const [],
      autoBonus: asMoney(json['auto_bonus']),
      cert: json['cert'] is Map ? GiftView.fromJson(asMap(json['cert'])) : null,
    );
  }
}

/// Открытка для сторис (`GET /me/birthday/card`): сумм и вида подарка в ней нет.
class BirthdayCardData {
  const BirthdayCardData({
    required this.name,
    required this.textTj,
    required this.textRu,
    required this.company,
  });

  final String name;
  final String textTj;
  final String textRu;
  final ChatCompany company;

  String text(String locale) {
    final primary = locale == 'tj' ? textTj : textRu;
    return primary.isNotEmpty ? primary : (locale == 'tj' ? textRu : textTj);
  }

  factory BirthdayCardData.fromJson(Map<String, dynamic> json) {
    return BirthdayCardData(
      name: asString(json['name']),
      textTj: asString(json['text_tj']),
      textRu: asString(json['text_ru']),
      company: ChatCompany.fromJson(asMap(json['company'])),
    );
  }
}

/// Действующая скидка ко дню рождения близкого (`GET /me` → `relative_discount`).
class RelativeDiscount {
  const RelativeDiscount({required this.percent, required this.validTo});

  final double percent;

  /// `ГГГГ-ММ-ДД` — последний день (включительно).
  final String validTo;

  factory RelativeDiscount.fromJson(Map<String, dynamic> json) {
    return RelativeDiscount(
      percent: asMoney(json['percent']),
      validTo: asString(json['valid_to']),
    );
  }
}

/// Близкий человек клиента; все даты — `ГГГГ-ММ-ДД`.
class Relative {
  const Relative({
    required this.id,
    required this.name,
    required this.relation,
    required this.dob,
    required this.nextDiscount,
    this.activeFrom,
    this.canChangeDate = true,
    this.changeFrom,
    this.discountStatus,
    this.discount,
  });

  final int id;
  final String name;
  final String relation; // child | spouse | mother | father | other
  final String dob;
  final String nextDiscount;

  /// С какого дня дата начнёт действовать; `null` — уже действует.
  final String? activeFrom;
  final bool canChangeDate;
  final String? changeFrom;

  /// `issued` | `used` | `expired` | `cancelled`; `null` — скидки сейчас нет.
  final String? discountStatus;
  final RelativeDiscount? discount;

  factory Relative.fromJson(Map<String, dynamic> json) {
    final discount = json['discount'] is Map ? asMap(json['discount']) : null;
    return Relative(
      id: asInt(json['id']),
      name: asString(json['name']),
      relation: asString(json['relation']),
      dob: asString(json['dob']),
      nextDiscount: asString(json['next_discount']),
      activeFrom: asStringOrNull(json['active_from']),
      canChangeDate: json['can_change_date'] != false,
      changeFrom: asStringOrNull(json['change_from']),
      discountStatus: discount == null
          ? null
          : asStringOrNull(discount['status']),
      discount: discount == null ? null : RelativeDiscount.fromJson(discount),
    );
  }
}

/// Раздел «Дни рождения близких»: список и правила магазина.
class RelativesBlock {
  const RelativesBlock({
    required this.percent,
    required this.max,
    required this.beforeDays,
    required this.waitDays,
    required this.relations,
    required this.items,
  });

  final double percent;
  final int max;
  final int beforeDays;
  final int waitDays;
  final List<String> relations;
  final List<Relative> items;

  factory RelativesBlock.fromJson(Map<String, dynamic> json) {
    final relations = json['relations'];
    final items = json['items'];
    return RelativesBlock(
      percent: asMoney(json['percent']),
      max: asInt(json['max']),
      beforeDays: asInt(json['before_days']),
      waitDays: asInt(json['wait_days']),
      relations: relations is List
          ? [for (final item in relations) asString(item)]
          : const [],
      items: items is List
          ? [for (final item in items) Relative.fromJson(asMap(item))]
          : const [],
    );
  }
}

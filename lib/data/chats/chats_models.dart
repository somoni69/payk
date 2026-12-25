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
  const ChatsList({required this.store, this.jobs = const []});

  final StoreChatEntry store;
  final List<JobThread> jobs;

  factory ChatsList.fromJson(Map<String, dynamic> json) {
    final rawJobs = json['jobs'];
    return ChatsList(
      store: StoreChatEntry.fromJson(asMap(json['store'])),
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
    this.minBill = 0,
    this.photo,
  });

  final String key;
  final String type; // 'amount' | 'item'
  final String? nameTj;
  final String? nameRu;
  final double amount;
  final double minBill;
  final String? photo;

  factory GiftOption.fromJson(Map<String, dynamic> json) {
    final type = asString(json['type']);
    return GiftOption(
      key: asString(json['key']),
      type: type.isEmpty ? 'amount' : type,
      nameTj: asStringOrNull(json['name_tj']),
      nameRu: asStringOrNull(json['name_ru']),
      amount: asMoney(json['amount']),
      minBill: asMoney(json['min_bill']),
      photo: asStringOrNull(json['photo']),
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

/// Условия замены сертификата на бонусы.
class GiftAlt {
  const GiftAlt({
    required this.bonus,
    required this.available,
    required this.from,
  });

  final double bonus;
  final bool available;
  final String from;

  factory GiftAlt.fromJson(Map<String, dynamic> json) {
    return GiftAlt(
      bonus: asMoney(json['bonus']),
      available: json['available'] == true,
      from: asString(json['from']),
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
    this.checking = false,
    this.options,
    this.used,
    this.replacedAt,
    this.alt,
    this.company,
    this.threadId,
  });

  final int id;
  final String status; // hidden | issued | used | replaced | expired | cancelled
  final String bday;
  final String validFrom;
  final String validTo;
  final String startsAt;
  final String endsAt;
  final bool checking;
  final List<GiftOption>? options;
  final GiftUsed? used;
  final String? replacedAt;
  final GiftAlt? alt;
  final ChatCompany? company;
  final int? threadId;

  bool get isLive => status == 'hidden' || status == 'issued';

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
      checking: json['checking'] == true,
      options: rawOptions is List
          ? [for (final item in rawOptions) GiftOption.fromJson(asMap(item))]
          : null,
      used: json['used'] is Map ? GiftUsed.fromJson(asMap(json['used'])) : null,
      replacedAt: asStringOrNull(json['replaced_at']),
      alt: json['alt'] is Map ? GiftAlt.fromJson(asMap(json['alt'])) : null,
      company: json['company'] is Map
          ? ChatCompany.fromJson(asMap(json['company']))
          : null,
      threadId: asIntOrNull(json['thread_id']),
    );
  }
}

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
  final String? photo;
  final bool code;
  final bool applied;
  final bool usable;
  final String? note;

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

/// Ответ `POST /me/gifts/{id}/replace`.
class GiftReplaceResult {
  const GiftReplaceResult({required this.bonus, required this.gift});

  final double bonus;
  final GiftView gift;

  factory GiftReplaceResult.fromJson(Map<String, dynamic> json) {
    return GiftReplaceResult(
      bonus: asMoney(json['bonus']),
      gift: GiftView.fromJson(asMap(json['gift'])),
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

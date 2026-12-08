import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/json_parse.dart';
import '../models/models.dart';

/// Чат с магазином выключен владельцем сети (`403 chat_disabled`).
bool isChatDisabledError(Object error) {
  return error is ApiException &&
      error.status == 403 &&
      error.code == 'chat_disabled';
}

/// Подарки и поздравления выключены владельцем сети (`403 bday_disabled`).
bool isBdayDisabledError(Object error) {
  return error is ApiException &&
      error.status == 403 &&
      error.code == 'bday_disabled';
}

/// API чата «клиент — магазин» (`/api/loyalty-app/me/chats`).
class ChatsApi {
  ChatsApi(this._client);

  final ApiClient _client;

  static const _base = '/me/chats';

  Future<ChatsList> list() async {
    final json = await _client.send(_base);
    return ChatsList.fromJson(asMap(json));
  }

  /// Открыть или получить существующий диалог со своим магазином.
  Future<StoreThread> openStore() async {
    final json = await _client.send('$_base/store', method: 'POST');
    return StoreThread.fromJson(asMap(json));
  }

  /// Сообщения диалога; без `after` — вся лента.
  Future<StoreChatPage> messages(int id, {int? after}) async {
    final suffix = (after != null && after > 0) ? '?after=$after' : '';
    final json = await _client.send('$_base/$id/messages$suffix');
    return StoreChatPage.fromJson(asMap(json));
  }

  Future<StoreChatMessage> send(int id, String text) async {
    final json = await _client.send(
      '$_base/$id/messages',
      method: 'POST',
      body: {'text': text},
    );
    return StoreChatMessage.fromJson(asMap(json));
  }

  Future<StoreChatMessage> sendFile(
    int id,
    String filePath, {
    required String kind,
    String? filename,
  }) async {
    final json = await _client.upload(
      '$_base/$id/files',
      filePath,
      field: 'file',
      fields: {'kind': kind},
      filename: filename,
    );
    return StoreChatMessage.fromJson(asMap(json));
  }

  Future<void> read(int id) async {
    await _client.send('$_base/$id/read', method: 'POST');
  }

  /// Ответ на кнопку карточки поздравления без `route`.
  Future<ChatActionResult> action(
    int threadId,
    int messageId,
    String action,
  ) async {
    final json = await _client.send(
      '$_base/$threadId/action',
      method: 'POST',
      body: {'message_id': messageId, 'action': action},
    );
    return ChatActionResult.fromJson(asMap(json));
  }
}

/// API «Моих подарков» (сертификат ко дню рождения и личные подарки от магазина).
class GiftsApi {
  GiftsApi(this._client);

  final ApiClient _client;

  Future<GiftsListResponse> list() async {
    final json = await _client.send('/me/gifts');
    return GiftsListResponse.fromJson(asMap(json));
  }

  Future<CashierCode> code(int id) async {
    final json = await _client.send('/me/gifts/$id/code', method: 'POST');
    final parsed = CashierCode.fromJson(asMap(json));
    if (parsed.code.isEmpty || parsed.qr.isEmpty) {
      throw ApiException(0, 'Сервер не выдал код');
    }
    return parsed;
  }

  Future<GiftReplaceResult> replace(int id) async {
    final json = await _client.send(
      '/me/gifts/$id/replace',
      method: 'POST',
      body: {'confirm': true},
    );
    return GiftReplaceResult.fromJson(asMap(json));
  }

  Future<PersonalGiftsResponse> personalList() async {
    final json = await _client.send('/me/personal-gifts');
    return PersonalGiftsResponse.fromJson(asMap(json));
  }

  Future<CashierCode> personalCode(int id) async {
    final json = await _client.send(
      '/me/personal-gifts/$id/code',
      method: 'POST',
    );
    final parsed = CashierCode.fromJson(asMap(json));
    if (parsed.code.isEmpty || parsed.qr.isEmpty) {
      throw ApiException(0, 'Сервер не выдал код');
    }
    return parsed;
  }
}

/// API проверки паспорта и исправления даты рождения (`/api/loyalty-app/me/birthday`).
class BirthdayApi {
  BirthdayApi(this._client);

  final ApiClient _client;

  static const _base = '/me/birthday';

  /// «Получить подарок»: карточка `bday_ask` в чате магазина.
  Future<PassportAskResult> ask() async {
    final json = await _client.send('$_base/ask', method: 'POST');
    return PassportAskResult.fromJson(asMap(json));
  }

  /// Отправка фото паспорта на проверку (multipart: `photo`, `consent=true`).
  Future<PassportSubmitResult> passport(
    String filePath, {
    required bool consent,
    String filename = 'passport.jpg',
  }) async {
    final json = await _client.upload(
      '$_base/passport',
      filePath,
      field: 'photo',
      fields: {'consent': consent ? 'true' : 'false'},
      filename: filename,
    );
    return PassportSubmitResult.fromJson(asMap(json));
  }

  /// «Исправить дату рождения» (`YYYY-MM-DD`).
  Future<FixDateResult> fixDate(String birthDate) async {
    final json = await _client.send(
      '$_base/date',
      method: 'POST',
      body: {'birth_date': birthDate},
    );
    return FixDateResult.fromJson(asMap(json));
  }
}

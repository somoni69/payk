import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'chats_api.dart';

final chatsApiProvider = Provider<ChatsApi>((ref) {
  return ChatsApi(ref.watch(apiClientProvider));
});

final giftsApiProvider = Provider<GiftsApi>((ref) {
  return GiftsApi(ref.watch(apiClientProvider));
});

final birthdayApiProvider = Provider<BirthdayApi>((ref) {
  return BirthdayApi(ref.watch(apiClientProvider));
});

/// ID открытого сейчас экрана чата с магазином (чтобы не показывать баннер
/// `store_chat` / `bday_*` поверх этого же чата и сразу обновить переписку).
class ActiveStoreChatNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void setActive(int? threadId) => state = threadId;
}

final activeStoreChatThreadIdProvider =
    NotifierProvider<ActiveStoreChatNotifier, int?>(
      ActiveStoreChatNotifier.new,
    );

/// Счётчик событий для принудительного обновления открытого чата магазина по пушу.
class StoreChatRefreshTickNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final storeChatRefreshTickProvider =
    NotifierProvider<StoreChatRefreshTickNotifier, int>(
      StoreChatRefreshTickNotifier.new,
    );

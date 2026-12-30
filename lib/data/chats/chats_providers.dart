import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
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

final relativesApiProvider = Provider<RelativesApi>((ref) {
  return RelativesApi(ref.watch(apiClientProvider));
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

/// Последний показанный (или загруженный заранее) список «Моих подарков».
class GiftsSnapshot {
  const GiftsSnapshot({
    required this.items,
    required this.personal,
    required this.certsOff,
    required this.personalOff,
  });

  final List<GiftView> items;
  final List<PersonalGiftItem> personal;
  final bool certsOff;
  final bool personalOff;
}

/// Ждущие в магазине личные подарки — первыми, порядок внутри групп сохраняется.
List<PersonalGiftItem> sortPersonalGifts(List<PersonalGiftItem> items) => [
  ...items.where((g) => g.isWaiting),
  ...items.where((g) => !g.isWaiting),
];

/// Кэш «Моих подарков» в памяти: экран открывается сразу с прошлыми данными
/// и тихо обновляет их в фоне, как «Мои чеки».
class GiftsCacheNotifier extends Notifier<GiftsSnapshot?> {
  Future<void>? _prefetching;

  @override
  GiftsSnapshot? build() {
    ref.watch(authEpochProvider);
    _prefetching = null;
    return null;
  }

  void store(GiftsSnapshot snapshot) => state = snapshot;

  /// Заранее загружает подарки; ошибки молча пропускает — экран загрузит сам.
  Future<void> prefetch() {
    if (state != null || !ref.read(sessionProvider).loggedIn) {
      return Future.value();
    }
    return _prefetching ??= _prefetch().whenComplete(() => _prefetching = null);
  }

  Future<void> _prefetch() async {
    final api = ref.read(giftsApiProvider);
    List<GiftView>? items;
    List<PersonalGiftItem>? personal;
    var certsOff = false;
    var personalOff = false;
    await Future.wait<void>([
      api.list().then<void>((v) => items = v.items).catchError((Object e) {
        if (isBdayDisabledError(e)) {
          items = const [];
          certsOff = true;
        }
      }),
      api
          .personalList()
          .then<void>((v) => personal = sortPersonalGifts(v.items))
          .catchError((Object e) {
            if (isBdayDisabledError(e)) {
              personal = const [];
              personalOff = true;
            }
          }),
    ]);
    final loadedItems = items;
    final loadedPersonal = personal;
    if (!ref.mounted || state != null) return;
    if (loadedItems == null || loadedPersonal == null) return;
    state = GiftsSnapshot(
      items: loadedItems,
      personal: loadedPersonal,
      certsOff: certsOff,
      personalOff: personalOff,
    );
  }
}

final giftsCacheProvider =
    NotifierProvider<GiftsCacheNotifier, GiftsSnapshot?>(
  GiftsCacheNotifier.new,
);

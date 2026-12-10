import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/size_offers_logic.dart';
import 'api/api_exception.dart';
import 'auth/google_auth_service.dart';
import 'models/models.dart';
import 'referral/referral_service.dart';
import 'session/session_controller.dart';

export 'auth/google_auth_service.dart';
export 'referral/referral_service.dart';
export 'session/session_controller.dart';

final googleAuthServiceProvider = Provider<GoogleAuthService>((ref) {
  return GoogleAuthService();
});

final referralServiceProvider = Provider<ReferralService>((ref) {
  final service = ReferralService();
  ref.onDispose(service.dispose);
  return service;
});

final programProvider = FutureProvider<ProgramInfo>(
  (ref) => ref.watch(loyaltyApiProvider).program(),
  retry: (_, _) => null,
);

final rulesProvider = FutureProvider<RulesInfo>((ref) {
  return ref.watch(loyaltyApiProvider).rules();
});

/// `true`, пока токены ещё читаются из хранилища при холодном старте.
/// Провайдеры, которые без входа бросают 401, в это время остаются в загрузке:
/// иначе ранний подписчик увидит «Войдите снова», а [AsyncView] с
/// `skipLoadingOnReload` держит эту ошибку на экране и после восстановления.
bool sessionRestoring(Ref ref) =>
    !ref.watch(sessionProvider.select((session) => session.ready));

final meProvider = FutureProvider<Account>((ref) async {
  if (sessionRestoring(ref)) return Completer<Account>().future;
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) {
    throw ApiException(401, 'Войдите снова');
  }
  return ref.watch(loyaltyApiProvider).me();
});

final historyProvider = FutureProvider<List<HistoryEntry>>((ref) async {
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) return const [];
  return ref.watch(loyaltyApiProvider).history();
});

final friendsProvider = FutureProvider<FriendsInfo>((ref) async {
  if (sessionRestoring(ref)) return Completer<FriendsInfo>().future;
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) {
    throw ApiException(401, 'Войдите снова');
  }
  return ref.watch(loyaltyApiProvider).friends();
});

final rafflesProvider = FutureProvider<RafflesResponse>((ref) async {
  if (sessionRestoring(ref)) return Completer<RafflesResponse>().future;
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) {
    throw ApiException(401, 'Войдите снова');
  }
  return ref.watch(loyaltyApiProvider).raffles();
});

final rafflesPreviewProvider = FutureProvider<RafflesResponse?>(
  (ref) async {
    final epoch = ref.watch(authEpochProvider);
    if (epoch == null) return null;
    try {
      return await ref.watch(loyaltyApiProvider).raffles();
    } catch (_) {
      return null;
    }
  },
  retry: (_, _) => null,
);

final sizeOffersProvider = FutureProvider<List<SizeOffer>>((ref) async {
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) return const [];
  final res = await ref.watch(loyaltyApiProvider).sizeOffers(markRead: true);
  return res.items;
});

final sizeOffersPreviewProvider = FutureProvider<SizeOffersResponse>(
  (ref) async {
    final epoch = ref.watch(authEpochProvider);
    if (epoch == null) {
      return SizeOffersResponse(items: const [], serverNow: DateTime.now());
    }
    try {
      return await ref.watch(loyaltyApiProvider).sizeOffers(markRead: false);
    } catch (_) {
      return SizeOffersResponse(items: const [], serverNow: DateTime.now());
    }
  },
  retry: (_, _) => null,
);

sealed class OfferClaimOutcome {
  const OfferClaimOutcome();
}

class OfferClaimSuccess extends OfferClaimOutcome {
  const OfferClaimSuccess(this.offer);
  final SizeOffer offer;
}

class OfferClaimConflict extends OfferClaimOutcome {
  const OfferClaimConflict({required this.status, required this.message});
  final String status;
  final String? message;
}

class OfferClaimRemoved extends OfferClaimOutcome {
  const OfferClaimRemoved(this.message);
  final String? message;
}

class SizeOffersFeedNotifier extends AsyncNotifier<SizeOffersResponse> {
  int _reqSeq = 0;

  @override
  Future<SizeOffersResponse> build() async {
    final epoch = ref.watch(authEpochProvider);
    if (epoch == null) {
      return SizeOffersResponse(items: const [], serverNow: DateTime.now());
    }
    final seq = ++_reqSeq;
    final fresh = await ref.watch(loyaltyApiProvider).sizeOffers(markRead: true);
    if (!ref.mounted || seq != _reqSeq) {
      return state.asData?.value ?? fresh;
    }
    return fresh;
  }

  Future<void> reload() async {
    if (!ref.read(sessionProvider).loggedIn) return;
    final seq = ++_reqSeq;
    final prev = state.asData?.value;
    if (prev == null) {
      state = const AsyncLoading();
    }
    try {
      final fresh = await ref.read(loyaltyApiProvider).sizeOffers(markRead: true);
      if (!ref.mounted || seq != _reqSeq) return;
      final merged = mergeSizeOffers(prev?.items, fresh.items);
      state = AsyncData(SizeOffersResponse(items: merged, serverNow: fresh.serverNow));
    } catch (error, stackTrace) {
      if (!ref.mounted || seq != _reqSeq) return;
      if (prev == null) {
        state = AsyncError(error, stackTrace);
      }
    }
  }

  Future<OfferClaimOutcome> claim(SizeOffer offer, {required DateTime serverClock}) async {
    try {
      final updated = await ref.read(loyaltyApiProvider).claimSizeOffer(offer.id);
      _reqSeq++;
      final current = state.asData?.value;
      if (current != null && ref.mounted) {
        final nextItems = [
          for (final item in current.items)
            if (item.id == offer.id)
              item.copyWith(
                claimed: true,
                promoCode: updated.promoCode ?? item.promoCode,
                status: 'ACTIVE',
                issued: updated.issued,
              )
            else
              item,
        ];
        state = AsyncData(SizeOffersResponse(items: nextItems, serverNow: current.serverNow));
        ref.invalidate(sizeOffersPreviewProvider);
        ref.invalidate(sizeOffersProvider);
      }
      return OfferClaimSuccess(updated);
    } on ApiException catch (error) {
      if (error.status == 409) {
        final nextStatus = statusAfterOfferConflict(
          offer,
          serverClock,
          detail: error.message,
        );
        _reqSeq++;
        final current = state.asData?.value;
        if (current != null && ref.mounted) {
          final nextItems = [
            for (final item in current.items)
              if (item.id == offer.id) item.copyWith(status: nextStatus) else item,
          ];
          state = AsyncData(SizeOffersResponse(items: nextItems, serverNow: current.serverNow));
          ref.invalidate(sizeOffersPreviewProvider);
        }
        return OfferClaimConflict(status: nextStatus, message: error.message);
      }
      if (error.status == 404) {
        _reqSeq++;
        final current = state.asData?.value;
        if (current != null && ref.mounted) {
          final nextItems = current.items.where((item) => item.id != offer.id).toList();
          state = AsyncData(SizeOffersResponse(items: nextItems, serverNow: current.serverNow));
          ref.invalidate(sizeOffersPreviewProvider);
        }
        return OfferClaimRemoved(error.message);
      }
      rethrow;
    }
  }
}

final sizeOffersFeedProvider =
    AsyncNotifierProvider<SizeOffersFeedNotifier, SizeOffersResponse>(
  SizeOffersFeedNotifier.new,
);

const Duration _receiptsFilterTtl = Duration(minutes: 30);

class ReceiptsFilterCache {
  const ReceiptsFilterCache({
    this.memberId,
    this.query = const ReceiptsQuery(),
    required this.savedAt,
  });

  final int? memberId;
  final ReceiptsQuery query;
  final DateTime savedAt;
}

class ReceiptsFilterNotifier extends Notifier<ReceiptsFilterCache> {
  @override
  ReceiptsFilterCache build() {
    ref.watch(authEpochProvider);
    return ReceiptsFilterCache(savedAt: DateTime.now());
  }

  ReceiptsQuery readFor(int? memberId) {
    final now = DateTime.now();
    if (state.memberId != memberId) return const ReceiptsQuery();
    if (now.difference(state.savedAt) > _receiptsFilterTtl) {
      return const ReceiptsQuery();
    }
    return state.query;
  }

  void writeFor(int? memberId, ReceiptsQuery query) {
    state = ReceiptsFilterCache(
      memberId: memberId,
      query: query,
      savedAt: DateTime.now(),
    );
  }
}

final receiptsFilterProvider =
    NotifierProvider<ReceiptsFilterNotifier, ReceiptsFilterCache>(
  ReceiptsFilterNotifier.new,
);

final receiptDetailProvider = FutureProvider.family<ReceiptView, int>((ref, id) async {
  if (sessionRestoring(ref)) return Completer<ReceiptView>().future;
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) {
    throw ApiException(401, 'Войдите снова');
  }
  return ref.watch(loyaltyApiProvider).receipt(id);
});

final messagesProvider = FutureProvider<List<LoyaltyMessageItem>>((ref) async {
  final epoch = ref.watch(authEpochProvider);
  if (epoch == null) return const [];
  return ref.watch(loyaltyApiProvider).messages();
});

/// Первая страница «Моих чеков», уже показанная клиенту или загруженная заранее.
class ReceiptsSnapshot {
  const ReceiptsSnapshot({
    required this.memberId,
    required this.query,
    required this.page,
    required this.items,
    required this.nextBeforeId,
  });

  final int? memberId;
  final ReceiptsQuery query;
  final ReceiptsPage page;
  final List<ReceiptRow> items;
  final int? nextBeforeId;
}

bool sameReceiptsQuery(ReceiptsQuery a, ReceiptsQuery b) =>
    a.search == b.search && a.dFrom == b.dFrom && a.dTo == b.dTo && a.fmt == b.fmt;

/// Кэш чеков в памяти: вкладка «Чеки» открывается сразу с прошлыми данными
/// и тихо обновляет их в фоне, без скелетона.
class ReceiptsCacheNotifier extends Notifier<ReceiptsSnapshot?> {
  Future<void>? _prefetching;

  @override
  ReceiptsSnapshot? build() {
    ref.watch(authEpochProvider);
    _prefetching = null;
    return null;
  }

  ReceiptsSnapshot? readFor(int? memberId, ReceiptsQuery query) {
    final snapshot = state;
    if (snapshot == null) return null;
    if (snapshot.memberId != memberId) return null;
    if (!sameReceiptsQuery(snapshot.query, query)) return null;
    return snapshot;
  }

  void store(ReceiptsSnapshot snapshot) => state = snapshot;

  /// Заранее загружает первую страницу чеков с текущими фильтрами клиента.
  Future<void> prefetch() {
    if (state != null || !ref.read(sessionProvider).loggedIn) {
      return Future.value();
    }
    return _prefetching ??= _prefetch().whenComplete(() => _prefetching = null);
  }

  Future<void> _prefetch() async {
    final memberId = ref.read(meProvider).asData?.value.member.id;
    final query = ref.read(receiptsFilterProvider.notifier).readFor(memberId);
    try {
      final res = await ref.read(loyaltyApiProvider).receipts(
            dFrom: query.dFrom.isEmpty ? null : query.dFrom,
            dTo: query.dTo.isEmpty ? null : query.dTo,
            fmt: query.fmt.isEmpty ? null : query.fmt,
            q: query.search.trim().isEmpty ? null : query.search.trim(),
          );
      if (!ref.mounted || state != null) return;
      state = ReceiptsSnapshot(
        memberId: memberId,
        query: query,
        page: res,
        items: List.unmodifiable(res.items),
        nextBeforeId: res.nextBeforeId,
      );
    } catch (_) {
      // Предзагрузка необязательна: вкладка загрузит чеки сама.
    }
  }
}

final receiptsCacheProvider =
    NotifierProvider<ReceiptsCacheNotifier, ReceiptsSnapshot?>(
  ReceiptsCacheNotifier.new,
);

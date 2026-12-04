import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'jobs_api.dart';

final jobsApiProvider = Provider<JobsApi>((ref) {
  return JobsApi(ref.watch(apiClientProvider));
});

/// `GET /api/loyalty-app/jobs/state` (без токена).
/// Запрашивается при старте приложения и при возврате из фона.
final jobsStateProvider = FutureProvider<bool>(
  (ref) async {
    try {
      return await ref.watch(jobsApiProvider).state();
    } catch (_) {
      return false;
    }
  },
  retry: (_, _) => null,
);

/// Раздел «Вакансии» включён: приоритет у актуального `/jobs/state`, fallback на `me.jobsEnabled`.
final jobsEnabledProvider = Provider<bool>((ref) {
  final stateAsync = ref.watch(jobsStateProvider);
  if (stateAsync.hasValue) {
    return stateAsync.value == true;
  }
  return ref.watch(meProvider).asData?.value.jobsEnabled ?? false;
});

/// ID открытого сейчас экрана чата по вакансии (чтобы не показывать баннер `job_chat` поверх этого же чата).
class ActiveJobChatNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void setActive(int? threadId) => state = threadId;
}

final activeJobChatThreadIdProvider =
    NotifierProvider<ActiveJobChatNotifier, int?>(ActiveJobChatNotifier.new);

/// Счётчик событий для принудительного обновления открытого чата по входящему foreground-пушу `job_chat`.
class JobChatRefreshTickNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final jobChatRefreshTickProvider =
    NotifierProvider<JobChatRefreshTickNotifier, int>(
      JobChatRefreshTickNotifier.new,
    );

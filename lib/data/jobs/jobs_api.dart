import '../api/api_client.dart';
import '../api/json_parse.dart';
import 'jobs_models.dart';

/// Клиент API раздела «Вакансии» (`/api/loyalty-app/jobs/*`).
class JobsApi {
  JobsApi(this._client);

  final ApiClient _client;
  static const _prefix = '/jobs';

  String _query(Map<String, String> params) {
    if (params.isEmpty) return '';
    return '?${Uri(queryParameters: params).query}';
  }

  Future<bool> state() async {
    final json = asMap(await _client.send('$_prefix/state', auth: false));
    return json['enabled'] == true;
  }

  Future<JobsHome> home() async {
    final json = asMap(await _client.send('$_prefix/home'));
    return JobsHome.fromJson(json);
  }

  Future<void> open() async {
    await _client.send('$_prefix/open', method: 'POST');
  }

  Future<JobsPage> search(JobsSearch params) async {
    final qs = _query(params.toQueryParameters());
    final json = asMap(await _client.send('$_prefix/vacancies$qs'));
    return JobsPage.fromJson(json);
  }

  Future<JobVacancy> vacancy(int id, {double? lat, double? lng}) async {
    final qs = (lat != null && lng != null)
        ? _query({'lat': '$lat', 'lng': '$lng'})
        : '';
    final json = asMap(await _client.send('$_prefix/vacancies/$id$qs'));
    return JobVacancy.fromJson(json);
  }

  /// Превью по ссылке «Поделиться» (`/v/{id}`) — без токена и без телефона компании.
  Future<JobVacancy> share(int id) async {
    final json = asMap(await _client.send('$_prefix/share/$id', auth: false));
    return JobVacancy.fromJson(json);
  }

  Future<JobPhone> phone(int id) async {
    final json = asMap(
      await _client.send('$_prefix/vacancies/$id/phone', method: 'POST'),
    );
    return JobPhone.fromJson(json);
  }

  Future<void> call(int id) async {
    await _client.send('$_prefix/vacancies/$id/call', method: 'POST');
  }

  Future<bool> setFavorite(int id, {required bool on}) async {
    final json = asMap(
      await _client.send(
        '$_prefix/vacancies/$id/favorite',
        method: on ? 'PUT' : 'DELETE',
      ),
    );
    return json['favorite'] == true;
  }

  Future<List<JobItem>> favorites() async {
    final raw = await _client.send('$_prefix/favorites');
    if (raw is! List) return const [];
    return [for (final item in raw) JobItem.fromJson(asMap(item))];
  }

  Future<List<JobSubscription>> subscriptions() async {
    final raw = await _client.send('$_prefix/subscriptions');
    if (raw is! List) return const [];
    return [for (final item in raw) JobSubscription.fromJson(asMap(item))];
  }

  Future<List<JobSubscription>> saveSubscriptions(
    List<JobSubscription> items,
  ) async {
    final raw = await _client.send(
      '$_prefix/subscriptions',
      method: 'PUT',
      body: {'items': [for (final s in items) s.toJson()]},
    );
    if (raw is! List) return const [];
    return [for (final item in raw) JobSubscription.fromJson(asMap(item))];
  }

  Future<JobCompany> company(int storeId) async {
    final json = asMap(await _client.send('$_prefix/companies/$storeId'));
    return JobCompany.fromJson(json);
  }

  Future<bool> blockCompany(int storeId, {required bool on}) async {
    final json = asMap(
      await _client.send(
        '$_prefix/companies/$storeId/block',
        method: on ? 'PUT' : 'DELETE',
      ),
    );
    return json['blocked'] == true;
  }

  Future<void> sendRef(int vacancyId, String code) async {
    await _client.send(
      '$_prefix/ref',
      method: 'POST',
      body: {'vacancy_id': vacancyId, 'code': code},
    );
  }

  Future<void> complainVacancy(int vacancyId, String reason) async {
    await _client.send(
      '$_prefix/vacancies/$vacancyId/complaint',
      method: 'POST',
      body: {'reason': reason},
    );
  }

  // --- Резюме ---

  Future<JobResume> resume() async {
    final json = asMap(await _client.send('$_prefix/resume'));
    return JobResume.fromJson(json);
  }

  Future<JobResume> saveResume(ResumeIn body) async {
    final json = asMap(
      await _client.send('$_prefix/resume', method: 'PUT', body: body.toJson()),
    );
    return JobResume.fromJson(json);
  }

  Future<void> deleteResume() async {
    await _client.send('$_prefix/resume', method: 'DELETE');
  }

  Future<JobFileRow> uploadResumeFile(
    String filePath, {
    required String kind,
    String? filename,
  }) async {
    final json = asMap(
      await _client.upload(
        '$_prefix/resume/files',
        filePath,
        fields: {'kind': kind},
        filename: filename,
        timeout: kind == 'video'
            ? const Duration(minutes: 3)
            : const Duration(seconds: 60),
      ),
    );
    return JobFileRow.fromJson(json);
  }

  Future<void> deleteResumeFile(int id) async {
    await _client.send('$_prefix/resume/files/$id', method: 'DELETE');
  }

  Future<JobFileRow> quickResume(QuickResumeIn body) async {
    final json = asMap(
      await _client.send(
        '$_prefix/resume/quick',
        method: 'POST',
        body: body.toJson(),
      ),
    );
    return JobFileRow.fromJson(json);
  }

  Future<ResumeAiOut> resumeAi(
    QuickResumeIn body, {
    required bool consent,
  }) async {
    final json = asMap(
      await _client.send(
        '$_prefix/resume/ai',
        method: 'POST',
        body: {...body.toJson(), 'consent': consent},
      ),
    );
    return ResumeAiOut.fromJson(json);
  }

  // --- Отклики ---

  Future<ApplyOut> apply(int vacancyId, ApplyIn body) async {
    final json = asMap(
      await _client.send(
        '$_prefix/vacancies/$vacancyId/apply',
        method: 'POST',
        body: body.toJson(),
      ),
    );
    return ApplyOut.fromJson(json);
  }

  Future<List<JobApplication>> applications() async {
    final raw = await _client.send('$_prefix/applications');
    if (raw is! List) return const [];
    return [for (final item in raw) JobApplication.fromJson(asMap(item))];
  }

  Future<void> withdraw(int id) async {
    await _client.send('$_prefix/applications/$id/withdraw', method: 'POST');
  }

  Future<void> confirmInterview(int id) async {
    await _client.send('$_prefix/applications/$id/confirm', method: 'POST');
  }

  // --- Чаты ---

  Future<List<JobThread>> chats() async {
    final raw = await _client.send('$_prefix/chats');
    if (raw is! List) return const [];
    return [for (final item in raw) JobThread.fromJson(asMap(item))];
  }

  Future<JobThread> openChat(int vacancyId) async {
    final json = asMap(
      await _client.send('$_prefix/vacancies/$vacancyId/chat', method: 'POST'),
    );
    return JobThread.fromJson(json);
  }

  Future<JobChatPage> chatMessages(int threadId, {int? after}) async {
    final qs = after != null && after > 0 ? _query({'after': '$after'}) : '';
    final json = asMap(
      await _client.send('$_prefix/chats/$threadId/messages$qs'),
    );
    return JobChatPage.fromJson(json);
  }

  Future<JobChatMessage> sendMessage(int threadId, String text) async {
    final json = asMap(
      await _client.send(
        '$_prefix/chats/$threadId/messages',
        method: 'POST',
        body: {'text': text},
      ),
    );
    return JobChatMessage.fromJson(json);
  }

  Future<JobChatMessage> sendChatFile(
    int threadId,
    String filePath, {
    required String kind,
    String? filename,
  }) async {
    final json = asMap(
      await _client.upload(
        '$_prefix/chats/$threadId/files',
        filePath,
        fields: {'kind': kind},
        filename: filename,
      ),
    );
    return JobChatMessage.fromJson(json);
  }

  Future<JobChatMessage> sharePhone(int threadId) async {
    final json = asMap(
      await _client.send('$_prefix/chats/$threadId/phone', method: 'POST'),
    );
    return JobChatMessage.fromJson(json);
  }

  Future<void> readChat(int threadId) async {
    await _client.send('$_prefix/chats/$threadId/read', method: 'POST');
  }

  Future<void> complainChat(int threadId, String reason) async {
    await _client.send(
      '$_prefix/chats/$threadId/complaint',
      method: 'POST',
      body: {'reason': reason},
    );
  }
}

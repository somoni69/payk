import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/loyalty_api.dart';
import '../models/models.dart';
import '../../core/i18n/locale_controller.dart';
import '../../features/auth/splash_screen.dart';

const _accessKey = 'payk.access';
const _refreshKey = 'payk.refresh';
const _onboardingKey = 'payk.onboarding';

const _secure = FlutterSecureStorage();

class SessionState {
  const SessionState({
    this.accessToken,
    this.refreshToken,
    this.pendingPhone,
    this.registrationToken,
    this.pendingGoogle,
    this.pendingWelcomeBonus,
    this.onboardingSeen = false,
    this.ready = false,
    this.epoch = 0,
  });

  final String? accessToken;
  final String? refreshToken;
  final String? pendingPhone;
  final String? registrationToken;

  /// Ожидание одноразового подтверждения номера после «Продолжить с Google».
  final GooglePending? pendingGoogle;

  /// Сумма подарка, начисленного при регистрации (показываем экран «Подарок» один раз).
  final double? pendingWelcomeBonus;
  final bool onboardingSeen;
  final bool ready;

  /// Номер входа: меняется при входе, выходе и восстановлении сессии,
  /// но не при фоновом обновлении токена через `/refresh`.
  final int epoch;

  bool get loggedIn => accessToken != null && accessToken!.isNotEmpty;

  SessionState copyWith({
    String? accessToken,
    String? refreshToken,
    String? pendingPhone,
    String? registrationToken,
    GooglePending? pendingGoogle,
    double? pendingWelcomeBonus,
    bool? ready,
    bool? onboardingSeen,
    int? epoch,
    bool clearPhone = false,
    bool clearRegistration = false,
    bool clearGoogle = false,
    bool clearWelcomeBonus = false,
  }) {
    return SessionState(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      pendingPhone: clearPhone ? null : (pendingPhone ?? this.pendingPhone),
      registrationToken: clearRegistration
          ? null
          : (registrationToken ?? this.registrationToken),
      pendingGoogle: clearGoogle ? null : (pendingGoogle ?? this.pendingGoogle),
      pendingWelcomeBonus: clearWelcomeBonus
          ? null
          : (pendingWelcomeBonus ?? this.pendingWelcomeBonus),
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      ready: ready ?? this.ready,
      epoch: epoch ?? this.epoch,
    );
  }
}

class SessionController extends Notifier<SessionState> {
  var _restoreScheduled = false;
  var _ending = false;

  @override
  SessionState build() {
    if (!_restoreScheduled) {
      _restoreScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!ref.mounted) return;
        unawaited(_restore());
      });
    }
    return const SessionState();
  }

  LoyaltyApi get _api => ref.read(loyaltyApiProvider);

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool(_onboardingKey) ?? false;
      final stored = await _readTokens(prefs);
      if (!ref.mounted) return;
      state = SessionState(
        ready: true,
        accessToken: stored?.accessToken,
        refreshToken: stored?.refreshToken,
        onboardingSeen: seen,
        epoch: state.epoch + 1,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = SessionState(ready: true, epoch: state.epoch + 1);
    }
  }

  /// Токены читаются из защищённого хранилища. Старая копия в SharedPreferences
  /// переносится туда и сразу стирается.
  Future<TokenPair?> _readTokens(SharedPreferences prefs) async {
    var access = await _secureRead(_accessKey);
    var refresh = await _secureRead(_refreshKey);
    final legacyAccess = prefs.getString(_accessKey);
    final legacyRefresh = prefs.getString(_refreshKey);
    if ((access == null || access.isEmpty) &&
        legacyAccess != null &&
        legacyAccess.isNotEmpty) {
      access = legacyAccess;
    }
    if ((refresh == null || refresh.isEmpty) &&
        legacyRefresh != null &&
        legacyRefresh.isNotEmpty) {
      refresh = legacyRefresh;
    }
    if (access == null ||
        access.isEmpty ||
        refresh == null ||
        refresh.isEmpty) {
      return null;
    }
    if (legacyAccess != null || legacyRefresh != null) {
      final savedAccess = await _secureWrite(_accessKey, access);
      final savedRefresh = await _secureWrite(_refreshKey, refresh);
      if (savedAccess && savedRefresh) {
        await prefs.remove(_accessKey);
        await prefs.remove(_refreshKey);
      }
    }
    return TokenPair(accessToken: access, refreshToken: refresh);
  }

  Future<void> finishOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
    if (!ref.mounted) return;
    state = state.copyWith(onboardingSeen: true);
  }

  Future<void> requestCode(String phone) async {
    final locale = ref.read(localeProvider);
    final challenge = await _api.requestOtp(phone, locale: locale);
    final normalized = challenge.phone.isEmpty ? phone : challenge.phone;
    state = state.copyWith(pendingPhone: normalized, clearRegistration: true);
  }

  /// «Продолжить с Google»: возвращает `true`, если клиент сразу вошёл; `false`, если нужно подтвердить номер.
  Future<bool> loginWithGoogle(String idToken) async {
    final result = await _api.googleLogin(idToken);
    if (!result.needsPhone) {
      final tokens = result.tokens;
      if (tokens == null) throw ApiException(0, 'Неожиданный ответ сервера');
      await _persistLogin(tokens.accessToken, tokens.refreshToken);
      return true;
    }
    state = state.copyWith(
      pendingGoogle: result.pending,
      clearRegistration: true,
    );
    return false;
  }

  void clearPendingGoogle() {
    if (state.pendingGoogle == null) return;
    state = state.copyWith(clearGoogle: true);
  }

  Future<bool> confirmCode(String code) async {
    final phone = state.pendingPhone;
    if (phone == null || phone.isEmpty) {
      throw ApiException(401, 'Запросите код ещё раз');
    }
    final pendingGoogle = state.pendingGoogle;
    try {
      final result = await _api.verify(
        phone,
        code,
        googleTicket: pendingGoogle?.ticket,
      );
      if (result.needsRegistration) {
        state = state.copyWith(registrationToken: result.registrationToken);
        return false;
      }
      final tokens = result.tokens;
      if (tokens == null) throw ApiException(0, 'Неожиданный ответ сервера');
      await _persistLogin(tokens.accessToken, tokens.refreshToken);
      return true;
    } on ApiException catch (error) {
      // Билет Google устарел (401) или этот Google занят другим номером (409):
      // SMS-код не сгорает — снимаем привязку Google, чтобы клиент мог войти по номеру тем же кодом.
      if (pendingGoogle != null && (error.status == 401 || error.status == 409)) {
        state = state.copyWith(clearGoogle: true);
      }
      rethrow;
    }
  }

  Future<double?> completeProfile(RegisterInput input) async {
    final token = state.registrationToken;
    if (token == null || token.isEmpty) {
      throw ApiException(401, 'Подтвердите номер ещё раз');
    }
    final result = await _api.register(input);
    final gift = (result.welcomeBonus ?? 0) > 0 ? result.welcomeBonus : null;
    await _persistLogin(
      result.tokens.accessToken,
      result.tokens.refreshToken,
      welcomeBonus: gift,
    );
    return gift;
  }

  void dismissWelcomeBonus() {
    if (state.pendingWelcomeBonus == null) return;
    state = state.copyWith(clearWelcomeBonus: true);
  }

  Future<void> updateProfile({
    required String firstName,
    required String lastName,
    String? email,
    String? birthDate,
    String? gender,
    String? city,
  }) async {
    await _api.updateMe({
      'first_name': firstName,
      'last_name': lastName,
      if (email != null) 'email': email.isEmpty ? null : email,
      'birth_date': ?birthDate,
      'gender': ?gender,
      'city': ?city,
    });
  }

  Future<void> setMessages(bool value) async {
    await _api.updateMe({'messages': value});
  }

  Future<void> setCoinRounding(bool value) async {
    await _api.updateMe({'auto_round': value});
  }

  Future<void> setPurchaseNotify(bool value) async {
    await _api.updateMe({'purchase_notify': value});
  }

  void applyTokens(String accessToken, String refreshToken) {
    if (state.accessToken == accessToken && state.refreshToken == refreshToken)
      return;
    state = state.copyWith(
      ready: true,
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    unawaited(_write(accessToken, refreshToken));
  }

  void expire() {
    if (!state.loggedIn || _ending) return;
    unawaited(_clearLocal());
  }

  Future<void> deleteAccount() async {
    await _api.deleteAccount();
    await _clearLocal();
  }

  Future<void> logout() async {
    if (_ending) return;
    _ending = true;
    try {
      if (state.loggedIn) {
        try {
          await _api.logout();
        } catch (_) {}
      }
      await _clearLocal();
    } finally {
      _ending = false;
    }
  }

  Future<void> _clearLocal() async {
    await _secureDelete(_accessKey);
    await _secureDelete(_refreshKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessKey);
    await prefs.remove(_refreshKey);
    await prefs.remove(_onboardingKey);
    if (!ref.mounted) return;
    ref.read(splashFinishedProvider.notifier).reset();
    state = SessionState(
      ready: true,
      onboardingSeen: false,
      epoch: state.epoch + 1,
    );
  }

  Future<void> _persistLogin(
    String accessToken,
    String refreshToken, {
    double? welcomeBonus,
  }) async {
    state = state.copyWith(
      ready: true,
      accessToken: accessToken,
      refreshToken: refreshToken,
      epoch: state.epoch + 1,
      pendingWelcomeBonus: welcomeBonus,
      clearWelcomeBonus: welcomeBonus == null,
      onboardingSeen: true,
      clearPhone: true,
      clearRegistration: true,
      clearGoogle: true,
    );
    await _write(accessToken, refreshToken);
  }

  Future<void> _write(String accessToken, String refreshToken) async {
    final savedAccess = await _secureWrite(_accessKey, accessToken);
    final savedRefresh = await _secureWrite(_refreshKey, refreshToken);
    final prefs = await SharedPreferences.getInstance();
    if (savedAccess && savedRefresh) {
      await prefs.remove(_accessKey);
      await prefs.remove(_refreshKey);
    }
    await prefs.setBool(_onboardingKey, true);
  }
}

Future<String?> _secureRead(String key) async {
  try {
    return await _secure.read(key: key);
  } catch (_) {
    return null;
  }
}

Future<bool> _secureWrite(String key, String value) async {
  try {
    await _secure.write(key: key, value: value);
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> _secureDelete(String key) async {
  try {
    await _secure.delete(key: key);
  } catch (_) {}
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// Ключ данных вошедшего клиента: `null` без входа, иначе [SessionState.epoch].
/// Провайдеры данных следят за ним, а не за токеном, чтобы фоновое обновление
/// токена (`/refresh`) не перезапрашивало все экраны заново.
final authEpochProvider = Provider<int?>((ref) {
  return ref.watch(
    sessionProvider.select((session) => session.loggedIn ? session.epoch : null),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(
    readTokens: () {
      final session = ref.read(sessionProvider);
      final access = session.accessToken;
      final refresh = session.refreshToken;
      if (access == null ||
          access.isEmpty ||
          refresh == null ||
          refresh.isEmpty)
        return null;
      return TokenPair(accessToken: access, refreshToken: refresh);
    },
    writeTokens: (accessToken, refreshToken) {
      ref.read(sessionProvider.notifier).applyTokens(accessToken, refreshToken);
    },
    onExpired: () => ref.read(sessionProvider.notifier).expire(),
    readLocale: () => ref.read(localeProvider),
  );
  ref.onDispose(client.close);
  return client;
});

final loyaltyApiProvider = Provider<LoyaltyApi>(
  (ref) => LoyaltyApi(ref.watch(apiClientProvider)),
);

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/server_clock.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/message.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/chats/chats_api.dart';
import '../../data/chats/chats_models.dart';
import '../../data/chats/chats_providers.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/providers.dart';
import '../chats/store_chat_screen.dart';
import '../jobs/widgets/jobs_widgets.dart';
import 'gift_code_widget.dart';
import 'personal_gift_card.dart';

/// Экран «Мои подарки» (`/gifts`):
/// - сертификат ко дню рождения (скрытый / на проверке / активный с QR на 60 с / замена на бонусы);
/// - личные подарки от магазина (ждущие сверху, код на 60 с);
/// - прошлые подарки;
/// - правило «один живой код на экране»: одновременно открыт либо QR сертификата, либо QR одного личного подарка.
class GiftsScreen extends ConsumerStatefulWidget {
  const GiftsScreen({super.key, this.nowProvider});

  final DateTime Function()? nowProvider;

  @override
  ConsumerState<GiftsScreen> createState() => _GiftsScreenState();
}

class _GiftsScreenState extends ConsumerState<GiftsScreen>
    with WidgetsBindingObserver {
  List<GiftView>? _items;
  List<PersonalGiftItem>? _personal;
  String? _error;
  var _certsOff = false;
  var _personalOff = false;
  int? _openPersonalId;
  late int _nowMs = _currentServerMs();
  Timer? _tickTimer;

  int _currentServerMs() {
    final overrideNow = widget.nowProvider?.call();
    return ServerClock.nowMs(deviceNow: overrideNow);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Как в Sabt: прошлые подарки показываем сразу, свежие запрашиваем тихо в фоне.
    final cached = ref.read(giftsCacheProvider);
    if (cached != null) {
      _items = cached.items;
      _personal = cached.personal;
      _certsOff = cached.certsOff;
      _personalOff = cached.personalOff;
    }
    _load();
    _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _nowMs = _currentServerMs());
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
    }
  }

  Future<void> _load() async {
    final api = ref.read(giftsApiProvider);
    GiftsListResponse? certsRes;
    Object? certsErr;
    PersonalGiftsResponse? personalRes;
    Object? personalErr;

    await Future.wait<void>([
      api
          .list()
          .then<void>((v) {
            certsRes = v;
          })
          .catchError((Object e) {
            certsErr = e;
          }),
      api
          .personalList()
          .then<void>((v) {
            personalRes = v;
          })
          .catchError((Object e) {
            personalErr = e;
          }),
    ]);

    if (!mounted) return;

    String? failure;
    List<GiftView> nextCerts = _items ?? const [];
    var certsOff = false;
    if (certsRes != null) {
      ServerClock.noteServerTime(
        certsRes!.now,
        receivedAt: widget.nowProvider?.call(),
      );
      nextCerts = certsRes!.items;
    } else if (certsErr != null && isBdayDisabledError(certsErr!)) {
      nextCerts = const [];
      certsOff = true;
    } else if (certsErr != null) {
      failure = errorText(certsErr!);
    }

    List<PersonalGiftItem> nextPersonal = _personal ?? const [];
    var personalOff = false;
    if (personalRes != null) {
      if (certsRes == null) {
        ServerClock.noteServerTime(
          personalRes!.now,
          receivedAt: widget.nowProvider?.call(),
        );
      }
      // Ждущие в магазине (`sent`) — первыми, порядок внутри групп сохраняется.
      nextPersonal = sortPersonalGifts(personalRes!.items);
    } else if (personalErr != null && isBdayDisabledError(personalErr!)) {
      nextPersonal = const [];
      personalOff = true;
    } else if (personalErr != null) {
      failure ??= errorText(personalErr!);
    }

    setState(() {
      _items = certsRes != null || certsOff ? nextCerts : _items;
      _personal = personalRes != null || personalOff ? nextPersonal : _personal;
      _certsOff = certsOff;
      _personalOff = personalOff;
      _error = failure;
      _nowMs = _currentServerMs();
    });
    final items = _items;
    final personal = _personal;
    if (items != null && personal != null) {
      ref.read(giftsCacheProvider.notifier).store(
            GiftsSnapshot(
              items: items,
              personal: personal,
              certsOff: _certsOff,
              personalOff: _personalOff,
            ),
          );
    }
  }

  void _onGiftChanged() {
    ref.invalidate(meProvider);
    ref.invalidate(historyProvider);
    _load();
  }

  Future<void> _askPassport() async {
    try {
      final res = await ref.read(birthdayApiProvider).ask();
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        await router.push('/chats/${res.threadId}');
      } else {
        await PaykMotion.push<void>(
          context,
          '/chats/${res.threadId}',
          fallback: () => StoreChatScreen(threadId: res.threadId),
        );
      }
      if (mounted) _onGiftChanged();
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      if (err is ApiException &&
          (err.code == 'no_hidden_gift' || err.code == 'check_pending')) {
        _onGiftChanged();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final account = ref.watch(meProvider).asData?.value;
    final allOff = _certsOff && _personalOff;
    final items = _items;
    final personal = _personal;

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildPaykAppBar(
        context,
        title: tr(locale, 'gifts.myTitle'),
        backTooltip: tr(locale, 'common.back'),
      ),
      body: allOff
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: EmptyState(
                  key: const ValueKey('gifts-off'),
                  iconWidget: const Gift3dIcon(size: 46),
                  title: tr(locale, 'gifts.off'),
                  body: '',
                ),
              ),
            )
          : _error != null && (items == null || personal == null)
          ? ErrorState(message: _error!, onRetry: _load)
          : (items == null || personal == null)
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  SkeletonBox(height: 110, radius: 20),
                  SizedBox(height: 12),
                  SkeletonBox(height: 280, radius: 20),
                ],
              ),
            )
          : _buildContent(
              context,
              locale: locale,
              firstName: account?.member.firstName,
              items: items,
              personal: personal,
            ),
    );
  }

  Widget _buildContent(
    BuildContext context, {
    required String locale,
    required String? firstName,
    required List<GiftView> items,
    required List<PersonalGiftItem> personal,
  }) {
    final current = items.isNotEmpty && items.first.isLive ? items.first : null;
    final past = current != null ? items.skip(1).toList() : items;
    final company =
        (current ?? (items.isNotEmpty ? items.first : null))?.company ??
        (personal.isNotEmpty ? personal.first.company : null);

    // Если личный подарок выдали/отменили/истёк, пока его код был открыт — возвращаем код сертификата.
    final livePersonalId = personal.any(
      (g) => g.id == _openPersonalId && g.isWaiting,
    )
        ? _openPersonalId
        : null;

    if (current == null && past.isEmpty && personal.isEmpty) {
      return RefreshIndicator(
        color: PaykColors.primary,
        onRefresh: _load,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: 28 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: EmptyState(
                    key: const ValueKey('gifts-empty'),
                    iconWidget: const Gift3dIcon(size: 46),
                    title: tr(locale, 'gifts.empty'),
                    body: tr(locale, 'gifts.emptyText'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: PaykColors.primary,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          28 + MediaQuery.paddingOf(context).bottom,
        ),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        children: [
          if (current != null) ...[
            // Праздничная шапка показывается только при активном подарке ко дню рождения
            Container(
              key: const ValueKey('gifts-head'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PaykColors.sheet,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: PaykColors.border),
              ),
              child: Row(
                children: [
                  if (company?.logo != null && company!.logo!.trim().isNotEmpty)
                    CompanyLogo(logo: company.logo, size: 54)
                  else
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: PaykColors.brandSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      alignment: Alignment.center,
                      child: const Party3dIcon(size: 38),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(locale, 'gifts.title'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16.5,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: PaykColors.textPrimary,
                          ),
                        ),
                        if (firstName != null &&
                            firstName.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            tr(locale, 'gifts.hello', {
                              'name': firstName.trim(),
                            }),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: PaykColors.textSecondary,
                            ),
                          ),
                        ],
                        if (company != null &&
                            company.name.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            tr(locale, 'gifts.from', {
                              'company': company.name.trim(),
                            }),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaykColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _CurrentGiftCard(
              gift: current,
              locale: locale,
              nowMs: _nowMs,
              codePaused: livePersonalId != null,
              onShowCode: () => setState(() => _openPersonalId = null),
              onChanged: _onGiftChanged,
              onAskPassport: _askPassport,
            ),
          ],

          if (personal.isNotEmpty) ...[
            if (current != null) const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text(
                tr(locale, 'pgift.title'),
                key: const ValueKey('personal-gifts-section'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: PaykColors.textPrimary,
                ),
              ),
            ),
            for (var i = 0; i < personal.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              PersonalGiftCard(
                gift: personal[i],
                locale: locale,
                codeOpen: livePersonalId == personal[i].id,
                onShow: () => setState(() => _openPersonalId = personal[i].id),
                onHide: () => setState(() => _openPersonalId = null),
                onChanged: _onGiftChanged,
              ),
            ],
          ],

          if (past.isNotEmpty) ...[
            if (current != null || personal.isNotEmpty)
              const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text(
                tr(locale, 'gifts.past'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: PaykColors.textPrimary,
                ),
              ),
            ),
            for (var i = 0; i < past.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _PastGiftCard(gift: past[i], locale: locale),
            ],
          ],
        ],
      ),
    );
  }
}

class _CurrentGiftCard extends ConsumerStatefulWidget {
  const _CurrentGiftCard({
    required this.gift,
    required this.locale,
    required this.nowMs,
    required this.codePaused,
    required this.onShowCode,
    required this.onChanged,
    required this.onAskPassport,
  });

  final GiftView gift;
  final String locale;
  final int nowMs;
  final bool codePaused;
  final VoidCallback onShowCode;
  final VoidCallback onChanged;
  final Future<void> Function() onAskPassport;

  @override
  ConsumerState<_CurrentGiftCard> createState() => _CurrentGiftCardState();
}

class _CurrentGiftCardState extends ConsumerState<_CurrentGiftCard> {
  var _opening = false;
  var _replacing = false;

  Future<void> _confirmReplaceFlow(GiftAlt alt) async {
    final locale = widget.locale;
    final bonusText = formatMoneyAuto(alt.bonus);

    final firstOk = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: tr(locale, 'gifts.replace1Title', {'bonus': bonusText}),
      text: tr(locale, 'gifts.replace1Text'),
      confirmLabel: tr(locale, 'gifts.replace1Yes'),
    );
    if (!firstOk || !mounted) return;

    final secondOk = await showJobsConfirmSheet(
      context,
      locale: locale,
      title: tr(locale, 'gifts.replace2Title'),
      text: tr(locale, 'gifts.replace2Text'),
      confirmLabel: tr(locale, 'gifts.replace2Yes'),
      danger: true,
    );
    if (!secondOk || !mounted) return;

    setState(() => _replacing = true);
    try {
      final res = await ref.read(giftsApiProvider).replace(widget.gift.id);
      if (!mounted) return;
      showPaykMessage(
        context,
        tr(locale, 'gifts.replacedToast', {
          'bonus': formatMoneyAuto(res.bonus),
        }),
      );
      widget.onChanged();
    } catch (err) {
      if (!mounted) return;
      showPaykMessage(context, errorText(err));
      if (err is ApiException && err.status == 409) {
        widget.onChanged();
      }
    } finally {
      if (mounted) setState(() => _replacing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gift = widget.gift;
    final locale = widget.locale;

    if (gift.status == 'hidden' && gift.checking) {
      return Container(
        key: const ValueKey('gift-checking'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PaykColors.sheet,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PaykColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Hourglass3dIcon(size: 26),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(locale, 'gifts.checking'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      color: PaykColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            if (gift.threadId != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const ValueKey('gift-to-chat'),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  PaykMotion.push<void>(
                    context,
                    '/chats/${gift.threadId}',
                    fallback: () => StoreChatScreen(threadId: gift.threadId!),
                  );
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.forum_outlined, size: 19),
                label: Text(tr(locale, 'gifts.toChat')),
              ),
            ],
          ],
        ),
      );
    }

    if (gift.status == 'hidden') {
      return Container(
        key: const ValueKey('gift-hidden'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PaykColors.sheet,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PaykColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(locale, 'gifts.hidden'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.35,
                color: PaykColors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const ValueKey('gift-get'),
              onPressed: _opening
                  ? null
                  : () async {
                      setState(() => _opening = true);
                      await widget.onAskPassport();
                      if (mounted) setState(() => _opening = false);
                    },
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _opening
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.forum_outlined, size: 19),
              label: Text(tr(locale, 'gifts.get')),
            ),
          ],
        ),
      );
    }

    final options = gift.options ?? const <GiftOption>[];
    final started = isGiftStarted(gift, nowMs: widget.nowMs);
    final alt = gift.alt;

    return Container(
      key: const ValueKey('gift-issued'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PaykColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  tr(locale, 'gifts.or').toUpperCase(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textMuted,
                  ),
                ),
              ),
            _GiftOptionTile(option: options[i], locale: locale),
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.event_available_outlined,
                  size: 17,
                  color: PaykColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr(locale, 'gifts.until', {
                    'date': formatGiftDate(gift.validTo),
                    'left': giftLeftText(locale, gift, nowMs: widget.nowMs),
                  }),
                  key: const ValueKey('gift-until'),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: PaykColors.textPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          if (started && widget.codePaused) ...[
            const SizedBox(height: 16),
            Container(
              key: const ValueKey('gift-code-paused'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PaykColors.surfaceNested,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PaykColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr(locale, 'gifts.codePaused'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      color: PaykColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const ValueKey('gift-show-cert-code'),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      widget.onShowCode();
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.qr_code_rounded, size: 20),
                    label: Text(tr(locale, 'gifts.certCode')),
                  ),
                ],
              ),
            ),
          ] else if (started)
            GiftCodeWidget(
              key: ValueKey('cert-code-${gift.id}'),
              giftId: gift.id,
              onClosed: widget.onChanged,
            )
          else ...[
            const SizedBox(height: 16),
            Container(
              key: const ValueKey('gift-not-started'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: PaykColors.surfaceNested,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                tr(locale, 'gifts.notStarted', {
                  'date': formatGiftDate(gift.validFrom),
                }),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: PaykColors.textPrimary,
                ),
              ),
            ),
          ],
          if (alt != null) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: PaykColors.border),
            const SizedBox(height: 12),
            if (alt.available)
              OutlinedButton.icon(
                key: const ValueKey('gift-replace-btn'),
                onPressed: _replacing ? null : () => _confirmReplaceFlow(alt),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _replacing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.monetization_on_outlined, size: 19),
                label: Text(
                  tr(locale, 'gifts.replace', {
                    'bonus': formatMoneyAuto(alt.bonus),
                  }),
                ),
              )
            else
              Text(
                tr(locale, 'gifts.replaceFrom', {
                  'date': formatGiftDate(alt.from),
                  'bonus': formatMoneyAuto(alt.bonus),
                }),
                key: const ValueKey('gift-replace-later'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaykColors.textSecondary,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _GiftOptionTile extends StatelessWidget {
  const _GiftOptionTile({required this.option, required this.locale});

  final GiftOption option;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final photoUrl = jobLogoUrl(option.photo);
    final name = giftOptionName(
      nameTj: option.nameTj,
      nameRu: option.nameRu,
      locale: locale,
    );

    return Container(
      key: ValueKey('gift-option-${option.key}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PaykColors.brandSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: photoUrl.isNotEmpty
                ? Image.network(
                    photoUrl,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _OptionIconBox(),
                  )
                : _OptionIconBox(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  giftOptionTerms(locale, option),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: PaykColors.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionIconBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PaykColors.border),
      ),
      alignment: Alignment.center,
      child: const Gift3dIcon(size: 36),
    );
  }
}

class _PastGiftCard extends StatelessWidget {
  const _PastGiftCard({required this.gift, required this.locale});

  final GiftView gift;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final used = gift.status == 'used';
    final replaced = gift.status == 'replaced';
    final icon = used
        ? Icons.check_circle_outline_rounded
        : replaced
        ? Icons.monetization_on_outlined
        : Icons.timer_off_outlined;
    final positive = used || replaced;
    final title = used
        ? tr(locale, 'gifts.used')
        : replaced
        ? tr(locale, 'gifts.replaced')
        : gift.status == 'cancelled'
        ? tr(locale, 'gifts.cancelled')
        : tr(locale, 'gifts.expired');

    var sub = formatGiftDate(gift.bday);
    if (used && gift.used != null) {
      final name = giftOptionName(
        nameTj: gift.used!.nameTj,
        nameRu: gift.used!.nameRu,
        locale: locale,
      );
      final at = gift.used!.at != null ? formatGiftDate(gift.used!.at!) : '';
      final where =
          gift.used!.terminal != null && gift.used!.terminal!.trim().isNotEmpty
          ? tr(locale, 'gifts.usedAt', {
              'date': at,
              'terminal': gift.used!.terminal!.trim(),
            })
          : at;
      sub = [name, where].where((s) => s.isNotEmpty).join(' · ');
    } else if (replaced && gift.replacedAt != null) {
      sub = formatGiftDate(gift.replacedAt!);
    }

    return Container(
      key: ValueKey('gift-past-${gift.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PaykColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: positive ? PaykColors.incomeSoft : PaykColors.surfaceNested,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 20,
              color: positive ? PaykColors.success : PaykColors.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                ),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: PaykColors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

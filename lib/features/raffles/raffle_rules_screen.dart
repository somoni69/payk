import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/formats.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/payk_3d_icon.dart';
import '../../core/widgets/payk_page.dart';
import '../../core/widgets/states.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';

const _orderedRaffleFormats = <String>['RS', 'SM', 'CL'];

String _fmtIsoDate(String raw) {
  final parsed = DateTime.tryParse(raw);
  return parsed == null ? raw : formatShortDate(parsed);
}

/// Экран «Правила розыгрыша» (ТЗ «Розыгрыш ПАЙК», 02.12.2026):
/// период начисления, дата розыгрыша, призы, формула, ставки по отделам и доп. правила.
class RaffleRulesScreen extends ConsumerWidget {
  const RaffleRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    return PaykPage(
      title: tr(locale, 'raffle.rules.title'),
      body: AsyncView(
        value: ref.watch(rafflesProvider),
        onRetry: () => ref.invalidate(rafflesProvider),
        data: (data) {
          final current = data.current;
          return RefreshIndicator(
            color: PaykColors.violet,
            backgroundColor: Colors.white,
            onRefresh: () async {
              ref.invalidate(rafflesProvider);
              try {
                await ref.read(rafflesProvider.future);
              } catch (_) {}
            },
            child: ListView(
              key: const ValueKey('raffle-rules'),
              padding: PaykInsets.list(context, top: 8, bottom: 28),
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              children: [
                if (current == null)
                  SoftPanel(
                    child: EmptyState(
                      iconWidget: const Ticket3dIcon(size: 46),
                      title: tr(locale, 'raffle.rules.none'),
                      body: tr(locale, 'raffle.rules.noneText'),
                    ),
                  )
                else
                  _RulesBody(raffle: current, locale: locale),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RulesBody extends StatelessWidget {
  const _RulesBody({required this.raffle, required this.locale});

  final RaffleInfo raffle;
  final String locale;

  List<String> _stepFormats() {
    final ordered = <String>[
      for (final fmt in _orderedRaffleFormats)
        if ((raffle.steps[fmt] ?? 0) > 0) fmt,
    ];
    for (final entry in raffle.steps.entries) {
      if (entry.value > 0 && !ordered.contains(entry.key)) {
        ordered.add(entry.key);
      }
    }
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    final stepFormats = _stepFormats();
    final formula =
        raffle.ruleLineFor(locale) ??
        tr(locale, 'raffle.rule', {
          'amount': formatMoneyAuto(raffle.stepAmount),
        });
    final drawLabel = raffle.drawOn != null && raffle.drawOn!.trim().isNotEmpty
        ? _fmtIsoDate(raffle.drawOn!)
        : tr(locale, 'raffle.rules.drawSoon');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RulesCard(
          key: const ValueKey('raffle-rules-summary'),
          children: [
            Text(
              raffle.title,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: PaykColors.textPrimary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            _RuleRow(
              label: tr(locale, 'raffle.rules.period'),
              value:
                  '${_fmtIsoDate(raffle.startsOn)} — ${_fmtIsoDate(raffle.endsOn)}',
              tabular: true,
            ),
            const SizedBox(height: 12),
            _RuleRow(
              label: tr(locale, 'raffle.rules.drawOn'),
              value: drawLabel,
              tabular: true,
            ),
            if (raffle.prizes.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              _RuleRow(
                label: tr(locale, 'raffle.prizes'),
                value: raffle.prizes.trim(),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        _RulesCard(
          key: const ValueKey('raffle-rules-formula'),
          children: [
            _RuleRow(
              label: tr(locale, 'raffle.rules.formula'),
              value: formula,
            ),
            if (stepFormats.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                tr(locale, 'raffle.rules.steps'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PaykColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < stepFormats.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Row(
                  key: ValueKey('raffle-step-${stepFormats[i]}'),
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        formatName(locale, stepFormats[i]) ?? stepFormats[i],
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: PaykColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      tr(locale, 'raffle.rules.step', {
                        'amount': formatMoneyAuto(
                          raffle.steps[stepFormats[i]] ?? 0,
                        ),
                      }),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: PaykColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ],
            if (raffle.rules.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              _RuleRow(
                label: tr(locale, 'raffle.rules.extra'),
                value: raffle.rules.trim(),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            tr(locale, 'raffle.rules.how'),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: PaykColors.textSecondary,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _RulesCard extends StatelessWidget {
  const _RulesCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaykColors.sheet,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PaykColors.border, width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x061A1D29), blurRadius: 4, offset: Offset(0, 2)),
          BoxShadow(color: Color(0x0A1A1D29), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.label,
    required this.value,
    this.tabular = false,
  });

  final String label;
  final String value;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: PaykColors.textSecondary,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: PaykColors.textPrimary,
            height: 1.4,
            fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
          ),
        ),
      ],
    );
  }
}

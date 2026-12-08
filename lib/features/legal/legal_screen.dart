import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/payk_page.dart';

enum LegalDocKind { pd, messages, passport }

/// Экран правового документа (`/legal/pd`, `/legal/messages`, `/legal/passport`) — соответствует `loyalty-app`.
class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key, required this.kind});

  final LegalDocKind kind;

  static const _passportPoints = [
    'legal.passport1',
    'legal.passport2',
    'legal.passport3',
    'legal.passport4',
    'legal.passport5',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final titleKey = switch (kind) {
      LegalDocKind.pd => 'legal.pdTitle',
      LegalDocKind.messages => 'legal.messagesTitle',
      LegalDocKind.passport => 'legal.passportTitle',
    };

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildPaykAppBar(
        context,
        title: tr(locale, titleKey),
        backTooltip: tr(locale, 'common.back'),
      ),
      body: SafeArea(
        child: kind == LegalDocKind.passport
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Container(
                    key: const ValueKey('legal-passport'),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: PaykColors.sheet,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: PaykColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: PaykColors.brandSoft,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.verified_user_outlined,
                            size: 24,
                            color: PaykColors.primary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < _passportPoints.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsets.only(top: 8),
                                decoration: const BoxDecoration(
                                  color: PaykColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tr(locale, _passportPoints[i]),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 15,
                                    height: 1.45,
                                    color: PaykColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 18),
                        Text(
                          tr(locale, 'legal.passportDraft'),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            height: 1.4,
                            color: PaykColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            decoration: BoxDecoration(
              color: PaykColors.sheet,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: PaykColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: PaykColors.brandSoft,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.description_outlined,
                    size: 28,
                    color: PaykColors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr(locale, titleKey),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: PaykColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr(locale, 'legal.soon'),
                  key: const ValueKey('legal-soon'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    height: 1.45,
                    color: PaykColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

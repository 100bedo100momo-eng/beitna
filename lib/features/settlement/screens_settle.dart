/// كشف الحساب: مين شلف من جيبه ومين أداه البيت، وزرّ «سدّد لـ…».
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/ledger/ledger_math.dart';
import '../../core/models/models.dart';
import '../../core/time/billing_clock.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../core/ledger/ledger_ops.dart';
import '../../ui/design_system/tokens.dart';
import '../../ui/icons/app_icons.dart';
import '../../core/money.dart';

class SettlementScreen extends ConsumerWidget {
  const SettlementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final household = ref.watch(householdSelectionProvider);
    final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
    final members = ref.watch(membersProvider) ?? const <MemberBalance>[];
    return Scaffold(
      appBar: AppBar(title: const Text('كشف الحساب')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            SurfaceCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    AppIcon(kind: GlyphKind.scale, size: 26, color: AppColors.teal),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('رصيد الخزينة', style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65))),
                          AmountText(minor: householdBalance(entries), size: 22),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (household == null)
              const EmptyState(title: 'لا يوجد بيت', message: 'افتح البيت أولًا')
            else if (members.isEmpty)
              EmptyState(
                title: 'لا يوجد مستحق حتى الآن',
                message: 'بمجرد أن يدفع أحد الزوجين مصروفًا من جيبه يظهر المستحق هنا.',
              )
            else
              for (final member in members)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SurfaceCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(member.label, style: AppText.body(size: 15, weight: FontWeight.w600)),
                              Text(
                                'مصاريفه من الجيب: ${formatMinor(member.pocketSpent)}',
                                style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.65)),
                              ),
                            ],
                          ),
                        ),
                        AmountText(minor: member.entitlement, size: 20, color: member.entitlement == 0 ? AppColors.ink : AppColors.teal),
                        const SizedBox(width: 8),
                        if (member.entitlement > 0)
                          FilledButton(
                            onPressed: () => _settle(ref, member),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.teal,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                            ),
                            child: const Text('سدّد'),
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _settle(WidgetRef ref, MemberBalance member) async {
    final household = ref.read(householdSelectionProvider);
    if (household == null || member.entitlement <= 0) return;
    final store = ref.read(storeProvider);
    final entry = settlementEntry(
      householdId: household,
      userId: ref.read(appUserProvider).valueOrNull?.userId ?? 'local',
      memberId: member.userId,
      amountMinor: member.entitlement,
    );
    await store.upsertEntries([entry]);
  }
}

class MemberBalance {
  const MemberBalance({
    required this.userId,
    required this.label,
    required this.pocketSpent,
    required this.entitlement,
  });

  final String userId;
  final String label;
  final int pocketSpent;
  final int entitlement;
}

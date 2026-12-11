/// The household's accounting rules, in pure Dart.
///
/// The formulas here are the specification of record; `supabase/schema.sql`
/// implements the same rules in SQL (`v_household_balance`, `report_month`) and
/// `test/golden_parity_test.dart` asserts that both produce identical piastre
/// amounts.
///
/// Balance of the treasury (الخزينة):
///
/// ```
/// deposits
/// − expenses paid from the house
/// − settlements (house reimbursing a member)
/// − transfers into goals
/// + transfers out of goals
/// ```
///
/// A reversal row carries the negative of the original amount, so it cancels
/// the original automatically in every formula below. Reversals are never
/// "applied" to the original row: the ledger stays append-only.
library;

import '../money.dart';
import '../models/models.dart';

/// Treasury balance in piastres.
int householdBalance(List<LedgerEntry> entries) {
  final byId = {for (final entry in entries) entry.id: entry};
  var total = 0;
  for (final entry in entries) {
    total += _balanceContribution(entry, byId);
  }
  return total;
}

/// Treasure balance restricted to [householdId] (defensive helper).
int householdBalanceFor(List<LedgerEntry> entries, String householdId) => householdBalance(
  entries.where((entry) => entry.householdId == householdId).toList(),
);

int _balanceContribution(LedgerEntry entry, Map<String, LedgerEntry> byId) {
  if (entry.type != EntryType.reversal) return _contributionOf(entry);
  final original = entry.reversalOf == null ? null : byId[entry.reversalOf];
  if (original == null) return 0;
  return -_contributionOf(original);
}

int _contributionOf(LedgerEntry entry) {
  switch (entry.type) {
    case EntryType.deposit:
      return entry.amountMinor;
    case EntryType.expense:
      // A pocket expense never touched the treasury.
      return entry.isHousePaid ? -entry.amountMinor : 0;
    case EntryType.goalDeposit:
      return -entry.amountMinor;
    case EntryType.goalWithdrawal:
      return entry.amountMinor;
    case EntryType.settlement:
      return -entry.amountMinor;
    case EntryType.reversal:
      return 0;
  }
}

/// What a member has spent from their own pocket, minus what the household has
/// already reimbursed them. Positive means the house owes them.
int memberEntitlement(List<LedgerEntry> entries, String userId) {
  final byId = {for (final entry in entries) entry.id: entry};
  var owed = 0;
  for (final entry in entries) {
    switch (entry.type) {
      case EntryType.expense:
        if (entry.isPocketPaid && entry.userId == userId) {
          owed += entry.amountMinor;
        }
        break;
      case EntryType.settlement:
        if (entry.settlesForUserId == userId) {
          owed -= entry.amountMinor;
        }
        break;
      case EntryType.reversal:
        final original = entry.reversalOf == null ? null : byId[entry.reversalOf];
        if (original == null) break;
        if (original.type == EntryType.expense &&
            original.isPocketPaid &&
            original.userId == userId) {
          // The reimbursement was undone: the amount comes back.
          owed += entry.amountMinor;
        }
        if (original.type == EntryType.settlement &&
            original.settlesForUserId == userId) {
          owed -= entry.amountMinor;
        }
        break;
      default:
        break;
    }
  }
  return owed;
}

/// Total spent from the treasury on expenses.
int housePaidExpenses(List<LedgerEntry> entries) {
  final byId = {for (final entry in entries) entry.id: entry};
  var total = 0;
  for (final entry in entries) {
    if (entry.type != EntryType.expense) continue;
    if (!entry.isHousePaid) continue;
    total += entry.amountMinor;
  }
  for (final entry in entries) {
    if (entry.type != EntryType.reversal) continue;
    final original = entry.reversalOf == null ? null : byId[entry.reversalOf];
    if (original != null && original.type == EntryType.expense && original.isHousePaid) {
      total -= entry.magnitude;
    }
  }
  return total;
}

/// Total spent from members' own pockets.
int pocketPaidExpenses(List<LedgerEntry> entries) {
  final byId = {for (final entry in entries) entry.id: entry};
  var total = 0;
  for (final entry in entries) {
    if (entry.type == EntryType.expense && entry.isPocketPaid) {
      total += entry.amountMinor;
    }
  }
  for (final entry in entries) {
    if (entry.type != EntryType.reversal) continue;
    final original = entry.reversalOf == null ? null : byId[entry.reversalOf];
    if (original != null && original.type == EntryType.expense && original.isPocketPaid) {
      total -= entry.magnitude;
    }
  }
  return total;
}

/// Money currently inside one goal.
int goalBalance(List<LedgerEntry> entries, String goalId) {
  var total = 0;
  for (final entry in entries) {
    if (entry.goalId != goalId) continue;
    switch (entry.type) {
      case EntryType.goalDeposit:
        total += entry.amountMinor;
        break;
      case EntryType.goalWithdrawal:
        total -= entry.amountMinor;
        break;
      case EntryType.reversal:
        // Reversing a deposit adds back a negative amount; reversing a
        // withdrawal adds back a positive one. Either way it cancels.
        total += entry.amountMinor;
        break;
      default:
        break;
    }
  }
  return total;
}

/// `true` when [entry] is a correction of [original] (either direction).
bool isCorrectionOf(LedgerEntry entry, LedgerEntry original) =>
    entry.replacesEntryId == original.id ||
    (entry.type == EntryType.reversal && entry.reversalOf == original.id);

/// Human readable explanation used by the feed, e.g.
/// "عدّلت رنا مصروف الكهربا من ٢٠٠ لـ ٢٥٠ جنيه".
String describeCorrection(LedgerEntry reversal, LedgerEntry replacement) {
  final category = replacement.categoryId ?? '';
  final amount = Money(replacement.amountMinor).abs;
  return 'عدّلت عملية من ${Money(reversal.amountMinor).abs.minor} جنيه لـ '
      '${amount.minor} جنيه';
}

/// `true` when [entry] belongs to [window] (Cairo month bounds).
bool inWindow(LedgerEntry entry, {required int startUtcMs, required int endUtcMs}) =>
    entry.occurredAtMs >= startUtcMs && entry.occurredAtMs < endUtcMs;

/// Sum of positive deposits in [window].
int depositsInWindow(List<LedgerEntry> entries, int startUtcMs, int endUtcMs) {
  var total = 0;
  for (final entry in entries) {
    if (entry.type == EntryType.deposit &&
        entry.occurredAtMs >= startUtcMs &&
        entry.occurredAtMs < endUtcMs) {
      total += entry.amountMinor;
    }
  }
  return total;
}

/// Sum of expenses (house and pocket) in [window], net of reversals.
int expensesInWindow(List<LedgerEntry> entries, int startUtcMs, int endUtcMs) {
  var total = 0;
  for (final entry in entries) {
    if (entry.type == EntryType.expense &&
        entry.occurredAtMs >= startUtcMs &&
        entry.occurredAtMs < endUtcMs) {
      total += entry.amountMinor;
    }
  }
  for (final entry in entries) {
    if (entry.type != EntryType.reversal) continue;
    if (entry.occurredAtMs < startUtcMs || entry.occurredAtMs >= endUtcMs) continue;
    total -= entry.magnitude;
  }
  return total;
}

/// `true` when [amount] is a valid transfer (never negative, never zero).
bool isValidTransfer(int amount) => amount > 0;

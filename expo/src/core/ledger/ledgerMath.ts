/**
 * Household accounting rules in pure TypeScript.
 * Mirrors lib/core/ledger/ledger_math.dart and v_household_balance in schema.sql.
 *
 * Treasury balance = deposits − house-paid expenses − settlements
 *                    − goal deposits + goal withdrawals.
 * Append-only: a reversed original contributes nothing, and the reversal row
 * itself is excluded from the totals ("live" entries only).
 */

export type EntryType =
  | 'deposit'
  | 'expense'
  | 'goal_deposit'
  | 'goal_withdrawal'
  | 'settlement'
  | 'reversal';

export type PaymentSource = 'house' | 'pocket';

export interface LedgerEntry {
  id: string;
  userId: string;
  type: EntryType;
  /** Signed for reversals (carries the negative of the original), positive otherwise. */
  amountMinor: number;
  paymentSource: PaymentSource;
  reversalOf: string | null;
  goalId: string | null;
  settlesForUserId: string | null;
  occurredAtMs: number;
}

/** Entries that still count: not a reversal, and not reversed by a later row. */
export function liveEntries(entries: readonly LedgerEntry[]): LedgerEntry[] {
  const reversed = new Set<string>();
  for (const e of entries) if (e.type === 'reversal' && e.reversalOf) reversed.add(e.reversalOf);
  return entries.filter((e) => e.type !== 'reversal' && !reversed.has(e.id));
}

function contribution(entry: LedgerEntry): number {
  switch (entry.type) {
    case 'deposit':
      return entry.amountMinor;
    case 'expense':
      return entry.paymentSource === 'house' ? -entry.amountMinor : 0;
    case 'goal_deposit':
      return -entry.amountMinor;
    case 'goal_withdrawal':
      return entry.amountMinor;
    case 'settlement':
      return -entry.amountMinor;
    case 'reversal':
      return 0;
  }
}

export function householdBalance(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries).reduce((sum, e) => sum + contribution(e), 0);
}

export function depositsTotal(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries)
    .filter((e) => e.type === 'deposit')
    .reduce((sum, e) => sum + e.amountMinor, 0);
}

export function housePaidExpenses(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries)
    .filter((e) => e.type === 'expense' && e.paymentSource === 'house')
    .reduce((sum, e) => sum + e.amountMinor, 0);
}

export function pocketPaidExpenses(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries)
    .filter((e) => e.type === 'expense' && e.paymentSource === 'pocket')
    .reduce((sum, e) => sum + e.amountMinor, 0);
}

export function settlementsTotal(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries)
    .filter((e) => e.type === 'settlement')
    .reduce((sum, e) => sum + e.amountMinor, 0);
}

export function goalDepositsTotal(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries)
    .filter((e) => e.type === 'goal_deposit')
    .reduce((sum, e) => sum + e.amountMinor, 0);
}

export function goalWithdrawalsTotal(entries: readonly LedgerEntry[]): number {
  return liveEntries(entries)
    .filter((e) => e.type === 'goal_withdrawal')
    .reduce((sum, e) => sum + e.amountMinor, 0);
}

/** What the house owes a member: their pocket spending minus what was reimbursed to them. */
export function memberEntitlement(entries: readonly LedgerEntry[], userId: string): number {
  let owed = 0;
  for (const e of liveEntries(entries)) {
    if (e.type === 'expense' && e.paymentSource === 'pocket' && e.userId === userId) {
      owed += e.amountMinor;
    } else if (e.type === 'settlement' && e.settlesForUserId === userId) {
      owed -= e.amountMinor;
    }
  }
  return owed;
}

/** Money currently inside one goal. */
export function goalBalance(entries: readonly LedgerEntry[], goalId: string): number {
  return liveEntries(entries)
    .filter((e) => e.goalId === goalId)
    .reduce((sum, e) => {
      if (e.type === 'goal_deposit') return sum + e.amountMinor;
      if (e.type === 'goal_withdrawal') return sum - e.amountMinor;
      return sum;
    }, 0);
}

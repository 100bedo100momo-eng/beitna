import { readFileSync } from 'fs';
import { join } from 'path';

import {
  LedgerEntry,
  depositsTotal,
  goalBalance,
  goalDepositsTotal,
  goalWithdrawalsTotal,
  householdBalance,
  housePaidExpenses,
  liveEntries,
  memberEntitlement,
  pocketPaidExpenses,
  settlementsTotal,
} from '../ledger/ledgerMath';

interface RawEntry {
  id: string;
  user_id: string;
  type: LedgerEntry['type'];
  amount_minor: number;
  payment_source: 'house' | 'pocket';
  reversal_of: string | null;
  goal_id: string | null;
  settles_for_user_id: string | null;
  occurred_at_ms: number;
}

interface Golden {
  window: { start_utc_ms: number; end_utc_ms: number };
  entries: RawEntry[];
  expected: Record<string, unknown>;
}

const golden: Golden = JSON.parse(
  readFileSync(join(__dirname, '..', '..', '..', 'test', 'fixtures', 'golden.json'), 'utf8'),
);

const entries: LedgerEntry[] = golden.entries
  .filter(
    (e) =>
      e.occurred_at_ms >= golden.window.start_utc_ms && e.occurred_at_ms < golden.window.end_utc_ms,
  )
  .map((e) => ({
    id: e.id,
    userId: e.user_id,
    type: e.type,
    amountMinor: e.amount_minor,
    paymentSource: e.payment_source,
    reversalOf: e.reversal_of,
    goalId: e.goal_id,
    settlesForUserId: e.settles_for_user_id,
    occurredAtMs: e.occurred_at_ms,
  }));

describe('golden parity (shared with Dart and SQL)', () => {
  const exp = golden.expected as Record<string, number>;

  it('treasury balance matches to the piastre', () => {
    expect(householdBalance(entries)).toBe(exp.balance);
  });
  it('deposits, expenses, net', () => {
    const expenses = housePaidExpenses(entries) + pocketPaidExpenses(entries);
    expect(depositsTotal(entries)).toBe(exp.deposits);
    expect(expenses).toBe(exp.expenses);
    expect(depositsTotal(entries) - expenses).toBe(exp.net);
  });
  it('split by payment source', () => {
    expect(housePaidExpenses(entries)).toBe(exp.house_paid);
    expect(pocketPaidExpenses(entries)).toBe(exp.pocket_paid);
  });
  it('settlements and goals', () => {
    expect(settlementsTotal(entries)).toBe(exp.settlements);
    expect(goalDepositsTotal(entries)).toBe(exp.goal_deposits);
    expect(goalWithdrawalsTotal(entries)).toBe(exp.goal_withdrawals);
    expect(goalBalance(entries, 'g1')).toBe(exp.goal_balance_g1);
  });
  it('member entitlement after settlement', () => {
    expect(memberEntitlement(entries, 'u2')).toBe(exp.entitlement_u2);
  });
  it('reversed original is excluded from live entries', () => {
    const ids = liveEntries(entries).map((e) => e.id);
    expect(ids).not.toContain('e02');
    expect(ids).not.toContain('e06');
    expect(ids).toContain('e07');
  });
});

describe('ledger rules', () => {
  const base = { occurredAtMs: 0, reversalOf: null, goalId: null, settlesForUserId: null };
  const dep = (amount: number): LedgerEntry => ({
    ...base,
    id: `d${amount}`,
    userId: 'u1',
    type: 'deposit',
    amountMinor: amount,
    paymentSource: 'house',
  });
  const exp = (id: string, amount: number, source: 'house' | 'pocket', userId = 'u1'): LedgerEntry => ({
    ...base,
    id,
    userId,
    type: 'expense',
    amountMinor: amount,
    paymentSource: source,
  });

  it('empty ledger is zero', () => {
    expect(householdBalance([])).toBe(0);
  });

  it('pocket expense does not touch the treasury but is owed to the payer', () => {
    const list = [dep(10000), exp('p', 2000, 'pocket', 'u2')];
    expect(householdBalance(list)).toBe(10000);
    expect(memberEntitlement(list, 'u2')).toBe(2000);
    expect(memberEntitlement(list, 'u1')).toBe(0);
  });

  it('house expense can drive the treasury negative (warning case)', () => {
    expect(householdBalance([dep(500), exp('h', 1200, 'house')])).toBe(-700);
  });

  it('reversal removes the original completely', () => {
    const original = exp('o', 20000, 'house');
    const reversal: LedgerEntry = {
      ...base,
      id: 'r',
      userId: 'u1',
      type: 'reversal',
      amountMinor: -20000,
      paymentSource: 'house',
      reversalOf: 'o',
    };
    expect(householdBalance([dep(50000), original, reversal])).toBe(50000);
  });

  it('settlement reduces treasury and clears the entitlement', () => {
    const list: LedgerEntry[] = [
      dep(10000),
      exp('p', 3000, 'pocket', 'u2'),
      { ...base, id: 's', userId: 'u1', type: 'settlement', amountMinor: 3000, paymentSource: 'house', settlesForUserId: 'u2' },
    ];
    expect(householdBalance(list)).toBe(7000);
    expect(memberEntitlement(list, 'u2')).toBe(0);
  });
});

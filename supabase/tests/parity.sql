-- اختبار نظير بين `report_month` في SQL ودوال Dart.
-- يَغذّي الدالة نفس البيانات من `test/fixtures/golden.json` ثم يقارن كل رقم.
-- يُشغَّل بعد `schema.sql`، ويُترك في حالة `rolled back` إن كانت النتائج صحيحة.
begin;

create extension if not exists pgcrypto;

insert into auth.users (id, email, email_confirmed_at, created_at)
values
  ('11111111-1111-7111-8111-111111111111', 'ahmed@example.com', now(), now()),
  ('22222222-2222-7222-8222-222222222222', 'rana@example.com', now(), now())
on conflict (id) do nothing;

insert into public.households (id, name, created_by)
values ('aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'بيتنا', '11111111-1111-7111-8111-111111111111')
on conflict (id) do nothing;

insert into public.household_members (household_id, user_id, role)
values
  ('aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', '11111111-1111-7111-8111-111111111111', 'owner'),
  ('aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', '22222222-2222-7222-8222-222222222222', 'member')
on conflict do nothing;

insert into public.categories (id, household_id, name, kind)
values
  ('33333333-3333-7333-8333-333333333333', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'الكهربا', 'expense'),
  ('44444444-4444-7444-8444-444444444444', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'سوق الخضار', 'expense'),
  ('55555555-5555-7555-8555-555555555555', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'نت', 'expense')
on conflict do nothing;

insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e01', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'deposit', 1000,
  null, 'مرتب أحمد', 'house', '2026-03-01 10:00:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e02', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'expense', 200,
  '33333333-3333-7333-8333-333333333333', 'الكهربا', 'house', '2026-03-02 08:15:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e03', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u2', 'expense', 150,
  '44444444-4444-7444-8444-444444444444', 'سوق الخضار', 'pocket', '2026-03-02 14:30:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e04', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'expense', 70,
  '55555555-5555-7555-8555-555555555555', 'نت', 'house', '2026-03-03 11:00:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e05', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'goal_deposit', 300,
  null, 'جهاز', 'house', '2026-03-04 09:00:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, 'g1', null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e06', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'reversal', -200,
  '33333333-3333-7333-8333-333333333333', 'تراجع الكهربا', 'house', '2026-03-04 09:05:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  'e02', null, null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e07', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'expense', 250,
  '33333333-3333-7333-8333-333333333333', 'الكهربا (عدّل)', 'house', '2026-03-04 09:10:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, 'e02', null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e08', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'settlement', 150,
  null, 'تسوية مع رنا', 'house', '2026-03-05 10:00:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, null, 'u2', false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e09', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u1', 'goal_withdrawal', 100,
  null, 'سحب للطوارئ', 'house', '2026-03-06 12:00:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, 'g1', null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;
insert into public.ledger (id, household_id, user_id, type, amount_minor, category_id,
  note, payment_source, occurred_at, created_at_device, tz_offset_minutes, server_received_at,
  reversal_of, replaces_entry_id, bill_id, goal_id, settles_for_user_id, exceptional, important,
  clock_skew, splits, attachment)
values ('e10', 'aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa', 'u2', 'deposit', 500,
  null, 'مكافأة رنا', 'house', '2026-03-07 16:00:00+00', '2026-03-01 09:00:00+00', 120, '2026-03-01 09:01:00+00',
  null, null, null, null, null, false, false, false, '[]'::jsonb, null)
on conflict (id) do nothing;

do $$
declare v jsonb; cat bigint; got bigint;
begin
  v := public.report_month('aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa',
    timestamptz '2026-03-01 00:00:00+02',
    timestamptz '2026-04-01 00:00:00+02');

  if (v->>'deposits')::bigint <> 1500 then raise exception 'deposits mismatch'; end if;
  if (v->>'expenses')::bigint <> 470 then raise exception 'expenses mismatch'; end if;
  if (v->>'net')::bigint <> 1030 then raise exception 'net mismatch'; end if;
  if (v->>'house_paid')::bigint <> 320 then raise exception 'house_paid mismatch'; end if;
  if (v->>'pocket_paid')::bigint <> 150 then raise exception 'pocket_paid mismatch'; end if;
  if (v->>'settlements')::bigint <> 150 then raise exception 'settlements mismatch'; end if;
  if (v->>'goal_deposits')::bigint <> 300 then raise exception 'goal_deposits mismatch'; end if;
  if (v->>'goal_withdrawals')::bigint <> 100 then raise exception 'goal_withdrawals mismatch'; end if;
  if (v->>'previous_month')::bigint <> 0 then raise exception 'previous_month mismatch'; end if;

  select total into cat from (
    select (x->>'total')::bigint as total from jsonb_array_elements(v->'categories') x
    where x->>'category_id' = '33333333-3333-7333-8333-333333333333') y;
  if cat <> 250 then raise exception 'electric mismatch'; end if;
  select total into cat from (
    select (x->>'total')::bigint as total from jsonb_array_elements(v->'categories') x
    where x->>'category_id' = '44444444-4444-7444-8444-444444444444') y;
  if cat <> 150 then raise exception 'groceries mismatch'; end if;
  select total into cat from (
    select (x->>'total')::bigint as total from jsonb_array_elements(v->'categories') x
    where x->>'category_id' = '55555555-5555-7555-8555-555555555555') y;
  if cat <> 70 then raise exception 'internet mismatch'; end if;

  select (x->>'amount_minor')::bigint into got
  from jsonb_array_elements(v->'top_expenses') x
  order by (x->>'amount_minor')::bigint desc limit 1;
  if got <> 250 then raise exception 'top expense mismatch'; end if;

  if (v->'busiest_day'->>'total_minor')::bigint <> 90 then raise exception 'busiest day mismatch'; end if;
end
$$;

do $$
declare got text;
begin
  got := public.fn_ledger_checksum('aaaaaaaa-aaaa-7aaa-8aaa-aaaaaaaaaaaa',
    timestamptz '2026-03-01 00:00:00+02',
    timestamptz '2026-04-01 00:00:00+02');
  if got <> 'd59395e2d86b18b9c4909983788442b2' then raise exception 'checksum mismatch: %', got; end if;
end
$$;

rollback;

-- ============================================================
-- بيتنا — schema المرجع
-- ============================================================
-- ملف واحد يُنفَّذ كاملًا داخل مشروع Supabase واحد:
--   supabase db push  أو  psql "$DATABASE_URL" -f supabase/schema.sql
--
-- المبادئ:
--   * كل صلاحيات القراءة/الكتابة تُحكم بـ RLS؛ التطبيق لا يملك صلاحيات
--     تجاوزية ولا يثق في الجهاز.
--   * كل تعديل يمرّ بدالة RPC معرّفة هنا (ولا تُكتب الجداول مباشرة من التطبيق).
--   * الدفتر (ledger) ثابت: لا تحديث ولا حذف، فقط إدراج + صفّ تراجع.
--   * المبالغ أعداد صحيحة بالقروش (bigint)، لا floats.
-- ============================================================

begin;

create extension if not exists pgcrypto;
create extension if not exists pg_cron;

-- ------------------------------------------------------------
-- الملفات الشخصية
-- ------------------------------------------------------------
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  character_key text not null default 'member-a',
  hide_amounts_in_push boolean not null default false,
  updated_at timestamptz not null default now()
);

create or replace function public.fn_new_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (user_id, display_name)
  values (new.id, coalesce(new.raw_user_meta ->> 'display_name', ''))
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists trg_new_profile on auth.users;
create trigger trg_new_profile
  after insert on auth.users
  for each row execute function public.fn_new_profile();

-- ------------------------------------------------------------
-- البيوت والأعضاء
-- ------------------------------------------------------------
create table if not exists public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 2 and 60),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  pairing_version integer not null default 1
);

create table if not exists public.household_members (
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  unlinked_at timestamptz,
  primary key (household_id, user_id)
);

-- قاعدة "العضو في بيت نشط واحد" على مستوى السيرفر.
create unique index if not exists household_members_one_active_household
  on public.household_members (user_id)
  where unlinked_at is null;

create index if not exists household_members_household
  on public.household_members (household_id, user_id);

-- ------------------------------------------------------------
-- الفئات
-- ------------------------------------------------------------
create table if not exists public.categories (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 40),
  icon_key text not null default 'dot',
  color_key text not null default 'terracotta',
  kind text not null default 'expense' check (kind in ('expense', 'income', 'mixed')),
  archived boolean not null default false
);

-- ------------------------------------------------------------
-- الدفتر (Append-only)
-- ------------------------------------------------------------
create table if not exists public.ledger (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  type text not null check (type in ('deposit', 'expense', 'goal_deposit',
                                     'goal_withdrawal', 'settlement', 'reversal')),
  amount_minor bigint not null check (amount_minor <> 0),
  category_id uuid references public.categories(id),
  note text,
  payment_source text not null default 'house' check (payment_source in ('house', 'pocket')),
  occurred_at timestamptz not null,
  created_at_device timestamptz not null,
  tz_offset_minutes integer not null check (tz_offset_minutes between -720 and 1080),
  server_received_at timestamptz not null default now(),
  reversal_of uuid references public.ledger(id),
  replaces_entry_id uuid references public.ledger(id),
  bill_id uuid references public.bills(id),
  goal_id uuid references public.goals(id),
  settles_for_user_id uuid references auth.users(id),
  exceptional boolean not null default false,
  important boolean not null default false,
  clock_skew boolean not null default false,
  splits jsonb not null default '[]'::jsonb,
  attachment text
);

create index if not exists ledger_household_time
  on public.ledger (household_id, occurred_at, id);
create index if not exists ledger_reversal_of on public.ledger (reversal_of);
create index if not exists ledger_replaces on public.ledger (replaces_entry_id);
create index if not exists ledger_user on public.ledger (user_id, occurred_at);
create index if not exists ledger_status on public.ledger (household_id, type);

-- رجوع واحد فقط لكل عملية، وصفّ استبدال واحد فقط لكل عملية.
create unique index if not exists ledger_one_reversal_per_entry
  on public.ledger (reversal_of) where reversal_of is not null;
create unique index if not exists ledger_one_replacement_per_entry
  on public.ledger (replaces_entry_id) where replaces_entry_id is not null;

-- ------------------------------------------------------------
-- الفواتير
-- ------------------------------------------------------------
create table if not exists public.bill_templates (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 60),
  icon_key text not null default 'doc',
  category_id uuid references public.categories(id),
  due_mode text not null default 'day_of_month'
    check (due_mode in ('day_of_month', 'last_day_of_month')),
  due_day integer not null default 1 check (due_day between 1 and 31),
  remind_days_before integer not null default 3 check (remind_days_before between 0 and 30),
  estimate_mode text not null default 'average3'
    check (estimate_mode in ('fixed', 'average3')),
  estimate_minor bigint,
  default_source text not null default 'house'
    check (default_source in ('house', 'pocket')),
  version integer not null default 1,
  archived boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists public.bills (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  template_id uuid not null references public.bill_templates(id),
  period text not null check (period ~ '^[0-9]{4}-[0-9]{2}$'),
  amount_minor bigint not null check (amount_minor >= 0),
  due_day integer not null check (due_day between 1 and 31),
  due_at timestamptz not null,
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'duplicate', 'cancelled')),
  paid_entry_id uuid references public.ledger(id),
  duplicate_flag boolean not null default false,
  duplicate_of uuid references public.bills(id),
  created_at timestamptz not null default now(),
  version integer not null default 1
);

-- معرّف الفاتورة المعلّقة عشوائي لا يتكرّر: (template, period) فريدان.
create unique index if not exists bills_template_period_unique
  on public.bills (template_id, period);
create index if not exists bills_due on public.bills (household_id, status, due_at);

-- ------------------------------------------------------------
-- الميزانيات والأهداف
-- ------------------------------------------------------------
create table if not exists public.budgets (
  household_id uuid not null references public.households(id) on delete cascade,
  scope text not null check (scope in ('category', 'total')),
  category_id uuid references public.categories(id),
  limit_minor bigint not null check (limit_minor >= 0),
  version integer not null default 1,
  updated_at timestamptz not null default now(),
  primary key (household_id, scope, category_id)
);

create table if not exists public.goals (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 60),
  target_minor bigint not null check (target_minor > 0),
  current_minor bigint not null default 0,
  version integer not null default 1,
  archived boolean not null default false,
  icon_key text not null default 'jar',
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------
-- التعليقات والإشعارات والأجهزة
-- ------------------------------------------------------------
create table if not exists public.comments (
  id uuid primary key,
  entry_id uuid not null references public.ledger(id) on delete cascade,
  author_id uuid not null references auth.users(id),
  body text not null check (length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now(),
  server_received_at timestamptz not null default now()
);
create index if not exists comments_entry on public.comments (entry_id, created_at);

create table if not exists public.notifications (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  recipient_id uuid not null references auth.users(id),
  kind text not null default 'ledger_activity'
    check (kind in ('ledger_activity', 'bill_due', 'budget_alert', 'pairing_request', 'system')),
  title text not null default '',
  body text not null default '',
  entry_id uuid references public.ledger(id),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  fired_at timestamptz,
  delivered_at timestamptz,
  silent boolean not null default false
);
create index if not exists notifications_recipient on public.notifications (recipient_id, read_at, created_at);

create table if not exists public.devices (
  id uuid primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  platform text not null default 'android',
  fcm_token text,
  last_seen_at timestamptz not null default now(),
  revoked_at timestamptz
);
create index if not exists devices_household on public.devices (household_id, user_id);

-- ------------------------------------------------------------
-- اقتران البيوت
-- ------------------------------------------------------------
create table if not exists public.pairing_codes (
  household_id uuid primary key references public.households(id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  used_at timestamptz,
  attempts integer not null default 0,
  locked_until timestamptz,
  version integer not null default 1
);

create table if not exists public.pairing_attempts (
  code_hash text not null,
  user_id uuid not null references auth.users(id),
  attempted_at timestamptz not null default now(),
  ok boolean not null default false
);

create table if not exists public.household_join_requests (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  display_name text,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'denied', 'expired')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  unique (household_id, user_id)
);

create table if not exists public.unlink_requests (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  requester_id uuid not null references auth.users(id),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'denied', 'expired')),
  created_at timestamptz not null default now(),
  decided_at timestamptz
);

-- ------------------------------------------------------------
-- قواعد الإشارة (RLS)
-- ------------------------------------------------------------
alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.categories enable row level security;
alter table public.ledger enable row level security;
alter table public.bill_templates enable row level security;
alter table public.bills enable row level security;
alter table public.budgets enable row level security;
alter table public.goals enable row level security;
alter table public.comments enable row level security;
alter table public.notifications enable row level security;
alter table public.devices enable row level security;
alter table public.pairing_codes enable row level security;
alter table public.pairing_attempts enable row level security;
alter table public.household_join_requests enable row level security;
alter table public.unlink_requests enable row level security;
alter table public.profiles enable row level security;

-- مساعد مستخدم محمي: هل العضو ينتمي إلى البيت؟
create or replace function public.is_household_member(p_household uuid, p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.household_members
    where household_id = p_household
      and user_id = p_user
      and unlinked_at is null
  );
$$;

create or replace function public.current_households()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select household_id from public.household_members
  where user_id = auth.uid() and unlinked_at is null;
$$;

create policy households_select_member on public.households
  for select to authenticated
  using (public.is_household_member(id, auth.uid()));

create policy household_members_select on public.household_members
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy categories_select on public.categories
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy ledger_select on public.ledger
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy templates_select on public.bill_templates
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy bills_select on public.bills
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy budgets_select on public.budgets
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy goals_select on public.goals
  for select to authenticated
  using (public.is_household_member(household_id, auth.uid()));

create policy comments_select on public.comments
  for select to authenticated
  using (public.is_household_member((select l.household_id from public.ledger l where l.id = comments.entry_id), auth.uid()));

create policy notifications_select on public.notifications
  for select to authenticated
  using (recipient_id = auth.uid());

create policy devices_select on public.devices
  for select to authenticated
  using (user_id = auth.uid() or public.is_household_member(household_id, auth.uid()));

create policy profiles_select on public.profiles
  for select to authenticated
  using (user_id = auth.uid());

-- لا تُمنح صلاحيات كتابة مباشرة على الجداول: كل تعديل يمرّ بدالة RPC
-- (security definer) تتحقق من الصلاحيات داخلها.
revoke insert, update, delete on public.ledger from authenticated;
revoke insert, update, delete on public.households from authenticated;
revoke insert, update, delete on public.categories from authenticated;
revoke insert, update, delete on public.bill_templates from authenticated;
revoke insert, update, delete on public.bills from authenticated;
revoke insert, update, delete on public.budgets from authenticated;
revoke insert, update, delete on public.goals from authenticated;
revoke insert, update, delete on public.comments from authenticated;
revoke insert, update, delete on public.notifications from authenticated;
revoke insert, update, delete on public.pairing_codes from authenticated;
revoke insert, update, delete on public.household_join_requests from authenticated;
revoke insert, update, delete on public.unlink_requests from authenticated;

-- ============================================================
-- الأدوات المشتركة
-- ============================================================

-- قيمة سداسية في الـ hex (0-15).
create or replace function public.fn_hex_nibble(p_char char)
returns integer
language sql
immutable
as $$
  select case
    when p_char between '0' and '9' then ascii(p_char) - 48
    when p_char between 'a' and 'f' then ascii(p_char) - 87
    else 0
  end;
$$;

-- UUID v5 (SHA-1) مطابق لـ lib/core/ids/uuid_v5.dart:
--   namespace = البايتات الخام للـ namespace UUID + اسم UTF-8
--   ثم تُضَبَّط نسخة 5 ومتغیر RFC 4122.
create or replace function public.fn_uuid_v5(p_namespace uuid, p_name text)
returns uuid
language sql
immutable
as $$
  with digest as (
    select encode(digest(decode(replace(p_namespace::text, '-', ''), 'hex') || convert_to(p_name, 'UTF8'), 'sha1'), 'hex') as hex
  )
  select (
    substr(hex, 1, 12)
    || '5'
    || substr(hex, 14, 3)
    || substr('89ab', (public.fn_hex_nibble(substr(hex, 17, 1)) & 3) + 1, 1)
    || substr(hex, 18, 15)
  )::uuid as id
  from digest;
$$;

-- المعرّف المعتقد لفاتورة شهر معيّن (نفس الصيغة بالضبط في التطبيق).
create or replace function public.fn_bill_id(p_template uuid, p_period text)
returns uuid
language sql
immutable
as $$
  select public.fn_uuid_v5('6f1c2a9e-3b7d-4c58-9a41-2d8e5b7c1f30', p_template::text || '|' || p_period);
$$;

-- ------------------------------------------------------------
-- القيم المُحسوبة (مطابقة للدوال في Dart)
-- ------------------------------------------------------------

-- رصيد الخزينة. الصفّ التراجع يُرجَع عبر الأصل، ويشارك في الصيغة نفسها.
create or replace function public.v_household_balance(p_household uuid)
returns jsonb
language sql
stable
as $$
  select jsonb_build_object(
    'balance_minor',
      coalesce(sum(
        case
          when l.type = 'deposit' then l.amount_minor
          when l.type = 'goal_withdrawal' then l.amount_minor
          when l.type = 'expense' and l.payment_source = 'house' then -l.amount_minor
          when l.type = 'settlement' then -l.amount_minor
          when l.type = 'goal_deposit' then -l.amount_minor
          when l.type = 'reversal' then
            case
              when o.type in ('deposit', 'goal_withdrawal') then l.amount_minor
              else -l.amount_minor
            end
          else 0
        end, 0),
    'deposits_minor',
      coalesce(sum(case when l.type = 'deposit' then l.amount_minor else 0 end), 0),
    'house_expenses_minor',
      coalesce(sum(case when l.type = 'expense' and l.payment_source = 'house'
                        then l.amount_minor else 0 end), 0),
    'pocket_expenses_minor',
      coalesce(sum(case when l.type = 'expense' and l.payment_source = 'pocket'
                        then l.amount_minor else 0 end), 0),
    'settlements_minor',
      coalesce(sum(case when l.type = 'settlement' then l.amount_minor else 0 end), 0),
    'goal_deposits_minor',
      coalesce(sum(case when l.type = 'goal_deposit' then l.amount_minor else 0 end), 0),
    'goal_withdrawals_minor',
      coalesce(sum(case when l.type = 'goal_withdrawal' then l.amount_minor else 0 end), 0),
    'entry_count',
      count(*)
  )
  from public.ledger l
  left join public.ledger o on l.type = 'reversal' and o.id = l.reversal_of
  where l.household_id = p_household;
$$;

create or replace function public.v_member_entitlement(p_household uuid, p_user uuid)
returns bigint
language sql
stable
as $$
  select coalesce(sum(
    case
      when l.type = 'expense' and l.payment_source = 'pocket' and l.user_id = p_user
        then l.amount_minor
      when l.type = 'settlement' and l.settles_for_user_id = p_user then -l.amount_minor
      when l.type = 'reversal' and o.type = 'expense' and o.payment_source = 'pocket'
           and o.user_id = p_user then l.amount_minor
      when l.type = 'reversal' and o.type = 'settlement' and o.settles_for_user_id = p_user
           then -l.amount_minor
      else 0
    end), 0)
  from public.ledger l
  left join public.ledger o on l.type = 'reversal' and o.id = l.reversal_of
  where l.household_id = p_household;
$$;

create or replace function public.v_goal_balance(p_goal uuid)
returns bigint
language sql
stable
as $$
  select coalesce(sum(
    case
      when l.type = 'goal_deposit' then l.amount_minor
      when l.type = 'goal_withdrawal' then -l.amount_minor
      when l.type = 'reversal' then l.amount_minor
      else 0
    end), 0)
  from public.ledger l
  where l.goal_id = p_goal;
$$;

-- إجمالي المصروفات في نافذة زمنية (شامل التراجعات).
create or replace function public.fn_month_expense_total(
  p_household uuid, p_start timestamptz, p_end timestamptz)
returns bigint
language sql
stable
as $$
  select coalesce(sum(
    case
      when l.type = 'expense' then l.amount_minor
      when l.type = 'reversal' and o.type = 'expense' then -l.amount_minor
      else 0
    end), 0)
  from public.ledger l
  left join public.ledger o on l.type = 'reversal' and o.id = l.reversal_of
  where l.household_id = p_household
    and l.occurred_at >= p_start and l.occurred_at < p_end;
$$;

create or replace function public.fn_month_deposit_total(
  p_household uuid, p_start timestamptz, p_end timestamptz)
returns bigint
language sql
stable
as $$
  select coalesce(sum(
    case
      when l.type = 'deposit' then l.amount_minor
      when l.type = 'reversal' and o.type = 'deposit' then -l.amount_minor
      else 0
    end), 0)
  from public.ledger l
  left join public.ledger o on l.type = 'reversal' and o.id = l.reversal_of
  where l.household_id = p_household
    and l.occurred_at >= p_start and l.occurred_at < p_end;
$$;

-- بصمة محتوى الشهر: md5 للأسطر المعيارية، مطابقة تمامًا لدالة Dart
-- `ledgerChecksum` في core/sync/reconciliation.dart.
create or replace function public.fn_ledger_checksum(
  p_household uuid, p_start timestamptz, p_end timestamptz)
returns text
language sql
stable
as $$
  select md5(coalesce(string_agg(line, chr(10) order by occurred_at, id), '') )
  from (
    select
      l.id,
      l.type,
      l.amount_minor,
      l.occurred_at,
      l.category_id,
      l.payment_source,
      'synced' as status,
      l.reversal_of,
      l.bill_id,
      l.goal_id,
      l.settles_for_user_id,
      l.clock_skew,
      l.id || '|' || l.type || '|' || l.amount_minor || '|'
        || (extract(epoch from l.occurred_at) * 1000)::bigint || '|'
        || coalesce(l.category_id::text, '') || '|'
        || l.payment_source || '|synced|'
        || coalesce(l.reversal_of::text, '') || '|'
        || coalesce(l.bill_id::text, '') || '|'
        || coalesce(l.goal_id::text, '') || '|'
        || coalesce(l.settles_for_user_id::text, '') || '|'
        || (case when l.clock_skew then '1' else '0' end) || '|'
        || coalesce((
          select string_agg((x.value ->> 'category_id') || ':' || (x.value ->> 'amount_minor'), '|' order by ord)
          from jsonb_array_elements(l.splits) with ordinality as x(value, ord)
        ), '') as line
    from public.ledger l
    where l.household_id = p_household
      and l.occurred_at >= p_start and l.occurred_at < p_end
  ) q;
$$;

-- ============================================================
-- إنشاء البيت وربط الزوج الآخر
-- ============================================================

create or replace function public.create_household(p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
  v_code text;
  v_expires timestamptz;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_name is null or length(btrim(p_name)) < 2 then
    raise exception 'invalid_household_name' using errcode = '22023';
  end if;

  insert into public.households (id, name, created_by)
  values (gen_random_uuid(), btrim(p_name), auth.uid())
  returning id into v_household;

  insert into public.household_members (household_id, user_id, role)
  values (v_household, auth.uid(), 'owner');

  for i in 1..12 loop
    v_code := upper(substr(md5(random()::text || clock_timestamp()::text || i::text), 1, 8));
    begin
      insert into public.pairing_codes (household_id, code_hash, expires_at)
      values (v_household, encode(digest(v_code, 'sha256'), 'hex'), now() + interval '24 hours')
      returning expires_at into v_expires;
      exit;
    exception when unique_violation then
      continue;
    end;
  end loop;

  return jsonb_build_object(
    'ok', true,
    'household_id', v_household,
    'pairing_code', v_code,
    'expires_at', v_expires,
    'member_count', 1
  );
end;
$$;

create or replace function public.regenerate_pairing_code(p_household uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
  v_expires timestamptz;
  v_owner uuid;
begin
  select user_id into v_owner
  from public.household_members
  where household_id = p_household and role = 'owner' and unlinked_at is null;
  if v_owner is null or v_owner <> auth.uid() then
    raise exception 'not_owner' using errcode = '42501';
  end if;

  delete from public.pairing_attempts where ok = false;
  update public.pairing_codes
  set attempts = 0, locked_until = null, used_at = null, version = version + 1
  where household_id = p_household;

  for i in 1..12 loop
    v_code := upper(substr(md5(random()::text || clock_timestamp()::text || i::text), 1, 8));
    begin
      update public.pairing_codes
      set code_hash = encode(digest(v_code, 'sha256'), 'hex'),
          expires_at = now() + interval '24 hours'
      where household_id = p_household
      returning expires_at into v_expires;
      exit;
    exception when unique_violation then
      continue;
    end;
  end loop;

  return jsonb_build_object('ok', true, 'pairing_code', v_code, 'expires_at', v_expires);
end;
$$;

-- معاينة الكود: لا تكشف اسم البيت ولا معرّفه، فقط الحالة.
create or replace function public.preview_pairing_code(p_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_hash text;
  v_row record;
  v_failures int;
begin
  v_hash := encode(digest(upper(btrim(p_code)), 'sha256'), 'hex');
  select * into v_row from public.pairing_codes where code_hash = v_hash;

  if v_row.household_id is null then
    select count(*) into v_failures from public.pairing_attempts
    where code_hash = v_hash and ok = false and attempted_at > now() - interval '15 minutes';
    return jsonb_build_object(
      'ok', false,
      'state', 'invalid',
      'attempts_left', greatest(0, 5 - v_failures)
    );
  end if;

  if v_row.locked_until is not null and v_row.locked_until > now() then
    return jsonb_build_object('ok', false, 'state', 'locked',
      'locked_seconds', greatest(0, (extract(epoch from (v_row.locked_until - now()))::int));
  end if;
  if v_row.used_at is not null then
    return jsonb_build_object('ok', false, 'state', 'used');
  end if;
  if v_row.expires_at <= now() then
    return jsonb_build_object('ok', false, 'state', 'expired');
  end if;

  return jsonb_build_object(
    'ok', true,
    'state', 'valid',
    'seconds_left', greatest(0, (extract(epoch from (v_row.expires_at - now()))::int)
  );
end;
$$;

create or replace function public.request_join(p_code text, p_display_name text default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hash text;
  v_row record;
  v_request_id uuid;
  v_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  v_hash := encode(digest(upper(btrim(p_code)), 'sha256'), 'hex');
  select * into v_row from public.pairing_codes where code_hash = v_hash;

  if v_row.household_id is null then
    insert into public.pairing_attempts (code_hash, user_id, ok) values (v_hash, auth.uid(), false);
    return jsonb_build_object('ok', false, 'error', 'invalid_code');
  end if;

  if v_row.locked_until is not null and v_row.locked_until > now() then
    return jsonb_build_object('ok', false, 'error', 'locked',
      'retry_after_seconds', greatest(0, (extract(epoch from (v_row.locked_until - now()))::int));
  end if;
  if v_row.used_at is not null then
    return jsonb_build_object('ok', false, 'error', 'already_used');
  end if;
  if v_row.expires_at <= now() then
    return jsonb_build_object('ok', false, 'error', 'expired');
  end if;

  insert into public.household_join_requests (household_id, user_id, display_name, status)
  values (v_row.household_id, auth.uid(), p_display_name, 'pending')
  on conflict (household_id, user_id) do update
    set status = 'pending', display_name = coalesce(excluded.display_name, household_join_requests.display_name),
        decided_at = null;

  select id into v_request_id
  from public.household_join_requests
  where household_id = v_row.household_id and user_id = auth.uid();

  select user_id into v_owner
  from public.household_members
  where household_id = v_row.household_id and role = 'owner' and unlinked_at is null;

  if v_owner is not null and v_owner <> auth.uid() then
    insert into public.notifications (household_id, recipient_id, kind, title, body)
    values (v_row.household_id, v_owner, 'pairing_request', 'طلب انضمام',
            coalesce(p_display_name, 'شخص جديد') || ' يطلب دخول البيت')
    on conflict do nothing;
  end if;

  return jsonb_build_object(
    'ok', true,
    'status', 'pending',
    'request_id', v_request_id,
    'expires_at', v_row.expires_at
  );
end;
$$;

create or replace function public.decide_join(p_request_id uuid, p_approve boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row record;
  v_owner uuid;
begin
  select * into v_row from public.household_join_requests where id = p_request_id;
  if v_row.id is null then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  select user_id into v_owner
  from public.household_members
  where household_id = v_row.household_id and role = 'owner' and unlinked_at is null;
  if v_owner is null or v_owner <> auth.uid() then
    raise exception 'not_owner' using errcode = '42501';
  end if;

  if p_approve then
    insert into public.household_members (household_id, user_id, role)
    values (v_row.household_id, v_row.user_id, 'member')
    on conflict (household_id, user_id) do update set unlinked_at = null;
    update public.household_join_requests
    set status = 'approved', decided_at = now()
    where id = p_request_id;
    return jsonb_build_object('ok', true, 'approved', true,
      'household_id', v_row.household_id);
  end if;

  update public.household_join_requests
  set status = 'denied', decided_at = now()
  where id = p_request_id;
  return jsonb_build_object('ok', true, 'approved', false);
end;
$$;

-- ============================================================
-- دفع التعديلات من التطبيق (Idempotent)
-- ============================================================

create or replace function public.push_entry(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
  v_type text;
  v_amount bigint;
  v_occurred timestamptz;
  v_created timestamptz;
  v_splits jsonb := coalesce(p_payload -> 'splits', '[]'::jsonb);
  v_sum bigint := 0;
  v_elem jsonb;
  v_original public.ledger%rowtype;
  v_server_received timestamptz;
  v_duplicate boolean := false;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not (p_payload ? 'id' and p_payload ? 'household_id' and p_payload ? 'type') then
    raise exception 'invalid_payload' using errcode = '22023';
  end if;

  v_household := (p_payload ->> 'household_id')::uuid;
  if not public.is_household_member(v_household, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;

  v_type := p_payload ->> 'type';
  v_amount := (p_payload ->> 'amount_minor')::bigint;
  v_occurred := coalesce(
    (p_payload ->> 'occurred_at')::timestamptz,
    to_timestamp((p_payload ->> 'occurred_at_ms')::bigint / 1000.0)
  );
  v_created := coalesce(
    (p_payload ->> 'created_at_device')::timestamptz,
    to_timestamp((p_payload ->> 'created_at_device_ms')::bigint / 1000.0)
  );

  if v_occurred is null or v_created is null then
    raise exception 'missing_timestamps' using errcode = '22023';
  end if;
  if v_occurred > now() + interval '24 hours' then
    raise exception 'future_timestamp' using errcode = '22007';
  end if;

  case v_type
    when 'deposit' then
      if v_amount <= 0 then raise exception 'invalid_amount' using errcode = '22023'; end if;
    when 'expense' then
      if v_amount <= 0 then raise exception 'invalid_amount' using errcode = '22023'; end if;
      if coalesce(p_payload ->> 'category_id', '') = '' and v_splits = '[]'::jsonb then
        raise exception 'missing_category' using errcode = '22023';
      end if;
    when 'goal_deposit', 'goal_withdrawal', 'settlement' then
      if v_amount <= 0 then raise exception 'invalid_amount' using errcode = '22023'; end if;
    when 'reversal' then
      if v_amount >= 0 then raise exception 'invalid_amount' using errcode = '22023'; end if;
      if coalesce(p_payload ->> 'reversal_of', '') = '' then
        raise exception 'missing_reversal_of' using errcode = '22023';
      end if;
      select * into v_original from public.ledger
      where id = (p_payload ->> 'reversal_of')::uuid;
      if v_original.id is null then
        raise exception 'reversal_target_missing' using errcode = '22023';
      end if;
      if v_original.household_id <> v_household then
        raise exception 'reversal_target_foreign' using errcode = '42501';
      end if;
      if v_original.type = 'reversal' then
        raise exception 'reversal_of_reversal' using errcode = '22023';
      end if;
      if v_original.type = 'expense' and v_original.payment_source = 'pocket'
         and not (p_payload ? 'settles_for_user_id') then
        -- not a rule, just a reminder that reversals keep the source
      end if;
    else
      raise exception 'invalid_type' using errcode = '22023';
  end case;

  if v_type = 'expense' and v_splits <> '[]'::jsonb then
    for v_elem in select value from jsonb_array_elements(v_splits) loop
      v_sum := v_sum + coalesce((v_elem ->> 'amount_minor')::bigint, 0);
    end loop;
    if v_sum <> v_amount then
      raise exception 'splits_do_not_sum' using errcode = '22023';
    end if;
  end if;

  if v_type = 'settlement' and (p_payload ->> 'settles_for_user_id') is null then
    raise exception 'settlement_without_member' using errcode = '22023';
  end if;

  insert into public.ledger (
    id, household_id, user_id, type, amount_minor, category_id, note,
    payment_source, occurred_at, created_at_device, tz_offset_minutes,
    server_received_at, reversal_of, replaces_entry_id, bill_id, goal_id,
    settles_for_user_id, exceptional, important, clock_skew, splits, attachment
  )
  values (
    (p_payload ->> 'id')::uuid,
    v_household,
    auth.uid(),
    v_type,
    v_amount,
    case when p_payload ? 'category_id' then (p_payload ->> 'category_id')::uuid else null end,
    p_payload ->> 'note',
    coalesce(p_payload ->> 'payment_source', 'house'),
    v_occurred,
    v_created,
    coalesce((p_payload ->> 'tz_offset_minutes')::int, 120),
    now(),
    case when p_payload ? 'reversal_of' then (p_payload ->> 'reversal_of')::uuid else null end,
    case when p_payload ? 'replaces_entry_id' then (p_payload ->> 'replaces_entry_id')::uuid else null end,
    case when p_payload ? 'bill_id' then (p_payload ->> 'bill_id')::uuid else null end,
    case when p_payload ? 'goal_id' then (p_payload ->> 'goal_id')::uuid else null end,
    case when p_payload ? 'settles_for_user_id' then (p_payload ->> 'settles_for_user_id')::uuid else null end,
    coalesce((p_payload ->> 'exceptional')::boolean, false),
    coalesce((p_payload ->> 'important')::boolean, false),
    coalesce((p_payload ->> 'clock_skew')::boolean, false),
    v_splits,
    p_payload ->> 'attachment'
  )
  on conflict (id) do update set
    amount_minor = excluded.amount_minor,
    note = excluded.note,
    payment_source = excluded.payment_source,
    occurred_at = excluded.occurred_at,
    tz_offset_minutes = excluded.tz_offset_minutes,
    server_received_at = now(),
    exceptional = excluded.exceptional,
    important = excluded.important,
    clock_skew = excluded.clock_skew,
    splits = excluded.splits,
    attachment = excluded.attachment
  returning server_received_at into v_server_received;

  return jsonb_build_object(
    'ok', true,
    'id', (p_payload ->> 'id')::uuid,
    'duplicate', v_duplicate,
    'server_received_at', v_server_received
  );
exception when unique_violation then
  -- رجوع مزدوج (23505 على reversal_of): يُعدّ نجاحًا، لا خطأ.
  return jsonb_build_object('ok', true, 'id', (p_payload ->> 'id')::uuid, 'duplicate', true);
end;
$$;

create or replace function public.push_category(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if (p_payload ->> 'household_id')::uuid is null
     or not public.is_household_member((p_payload ->> 'household_id')::uuid, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  insert into public.categories (id, household_id, name, icon_key, color_key, kind, archived)
  values (
    (p_payload ->> 'id')::uuid,
    (p_payload ->> 'household_id')::uuid,
    p_payload ->> 'name',
    coalesce(p_payload ->> 'icon_key', 'dot'),
    coalesce(p_payload ->> 'color_key', 'terracotta'),
    coalesce(p_payload ->> 'kind', 'expense'),
    coalesce((p_payload ->> 'archived')::boolean, false)
  )
  on conflict (id) do update set
    name = excluded.name,
    icon_key = excluded.icon_key,
    color_key = excluded.color_key,
    kind = excluded.kind,
    archived = excluded.archived;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.push_template(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rows int;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if not public.is_household_member((p_payload ->> 'household_id')::uuid, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  update public.bill_templates
  set name = p_payload ->> 'name',
      icon_key = coalesce(p_payload ->> 'icon_key', icon_key),
      category_id = case when p_payload ? 'category_id'
                         then (p_payload ->> 'category_id')::uuid else category_id end,
      due_mode = coalesce(p_payload ->> 'due_mode', due_mode),
      due_day = coalesce((p_payload ->> 'due_day')::int, due_day),
      remind_days_before = coalesce((p_payload ->> 'remind_days_before')::int, remind_days_before),
      estimate_mode = coalesce(p_payload ->> 'estimate_mode', estimate_mode),
      estimate_minor = case when p_payload ? 'estimate_minor'
                            then (p_payload ->> 'estimate_minor')::bigint else estimate_minor end,
      default_source = coalesce(p_payload ->> 'default_source', default_source),
      archived = coalesce((p_payload ->> 'archived')::boolean, archived),
      version = version + 1,
      updated_at = now()
  where id = (p_payload ->> 'id')::uuid
    and household_id = (p_payload ->> 'household_id')::uuid
    and version = coalesce((p_payload ->> 'version')::int, version);
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return jsonb_build_object('ok', false, 'conflict', true);
  end if;
  return jsonb_build_object('ok', true, 'conflict', false, 'version', (select version from public.bill_templates where id = (p_payload ->> 'id')::uuid));
end;
$$;

create or replace function public.push_bill(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if not public.is_household_member((p_payload ->> 'household_id')::uuid, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  insert into public.bills (id, household_id, template_id, period, amount_minor, due_day, due_at,
                             status, paid_entry_id, duplicate_flag, duplicate_of, version, created_at)
  values (
    (p_payload ->> 'id')::uuid,
    (p_payload ->> 'household_id')::uuid,
    (p_payload ->> 'template_id')::uuid,
    p_payload ->> 'period',
    (p_payload ->> 'amount_minor')::bigint,
    (p_payload ->> 'due_day')::int,
    (p_payload ->> 'due_at')::timestamptz,
    coalesce(p_payload ->> 'status', 'pending'),
    case when p_payload ? 'paid_entry_id' then (p_payload ->> 'paid_entry_id')::uuid else null end,
    coalesce((p_payload ->> 'duplicate_flag')::boolean, false),
    case when p_payload ? 'duplicate_of' then (p_payload ->> 'duplicate_of')::uuid else null end,
    coalesce((p_payload ->> 'version')::int, 1),
    (p_payload ->> 'created_at')::timestamptz
  )
  on conflict (id) do update set
    amount_minor = excluded.amount_minor,
    due_day = excluded.due_day,
    due_at = excluded.due_at,
    status = excluded.status,
    paid_entry_id = excluded.paid_entry_id,
    duplicate_flag = excluded.duplicate_flag,
    duplicate_of = excluded.duplicate_of,
    version = excluded.version;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.push_budget(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rows int;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if not public.is_household_member((p_payload ->> 'household_id')::uuid, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  update public.budgets
  set limit_minor = (p_payload ->> 'limit_minor')::bigint,
      version = version + 1,
      updated_at = now()
  where household_id = (p_payload ->> 'household_id')::uuid
    and scope = coalesce(p_payload ->> 'scope', 'total')
    and category_id = case when p_payload ? 'category_id'
                            then (p_payload ->> 'category_id')::uuid else category_id end
    and version = coalesce((p_payload ->> 'version')::int, version);
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    insert into public.budgets (household_id, scope, category_id, limit_minor, version, updated_at)
    values ((p_payload ->> 'household_id')::uuid,
            coalesce(p_payload ->> 'scope', 'total'),
            case when p_payload ? 'category_id' then (p_payload ->> 'category_id')::uuid else null end,
            (p_payload ->> 'limit_minor')::bigint, 1, now());
  end if;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.push_goal(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rows int;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if not public.is_household_member((p_payload ->> 'household_id')::uuid, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  update public.goals
  set name = p_payload ->> 'name',
      target_minor = (p_payload ->> 'target_minor')::bigint,
      version = version + 1,
      archived = coalesce((p_payload ->> 'archived')::boolean, archived),
      icon_key = coalesce(p_payload ->> 'icon_key', icon_key),
      updated_at = now()
  where id = (p_payload ->> 'id')::uuid
    and household_id = (p_payload ->> 'household_id')::uuid
    and version = coalesce((p_payload ->> 'version')::int, version);
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    insert into public.goals (id, household_id, name, target_minor, version, archived, icon_key, updated_at)
    values ((p_payload ->> 'id')::uuid,
            (p_payload ->> 'household_id')::uuid,
            p_payload ->> 'name',
            (p_payload ->> 'target_minor')::bigint,
            1,
            coalesce((p_payload ->> 'archived')::boolean, false),
            coalesce(p_payload ->> 'icon_key', 'jar'),
            now());
  end if;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.push_comment(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hh uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  select household_id into v_hh from public.ledger where id = (p_payload ->> 'entry_id')::uuid;
  if v_hh is null or not public.is_household_member(v_hh, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  insert into public.comments (id, entry_id, author_id, body)
  values ((p_payload ->> 'id')::uuid, (p_payload ->> 'entry_id')::uuid, auth.uid(), p_payload ->> 'body')
  on conflict (id) do update set body = excluded.body;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.push_notification(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  insert into public.notifications (id, household_id, recipient_id, kind, title, body, entry_id, silent)
  values ((p_payload ->> 'id')::uuid,
          (p_payload ->> 'household_id')::uuid,
          auth.uid(),
          coalesce(p_payload ->> 'kind', 'system'),
          p_payload ->> 'title',
          p_payload ->> 'body',
          case when p_payload ? 'entry_id' then (p_payload ->> 'entry_id')::uuid else null end,
          coalesce((p_payload ->> 'silent')::boolean, false))
  on conflict (id) do nothing;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.register_device(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if not public.is_household_member((p_payload ->> 'household_id')::uuid, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  insert into public.devices (id, household_id, user_id, platform, fcm_token, last_seen_at)
  values ((p_payload ->> 'id')::uuid,
          (p_payload ->> 'household_id')::uuid,
          auth.uid(),
          coalesce(p_payload ->> 'platform', 'android'),
          p_payload ->> 'fcm_token',
          now())
  on conflict (id) do update set
    fcm_token = excluded.fcm_token,
    last_seen_at = now(),
    revoked_at = null;
  return jsonb_build_object('ok', true);
end;
$$;

-- موزّع العمليات: اسم العملية + الحمولة.
create or replace function public.apply_operation(p_op text, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  case p_op
    when 'entry.upsert' then return public.push_entry(p_payload);
    when 'entry.reversal' then return public.push_entry(p_payload);
    when 'category.upsert' then return public.push_category(p_payload);
    when 'template.upsert' then return public.push_template(p_payload);
    when 'bill.upsert' then return public.push_bill(p_payload);
    when 'budget.upsert' then return public.push_budget(p_payload);
    when 'goal.upsert' then return public.push_goal(p_payload);
    when 'comment.create' then return public.push_comment(p_payload);
    when 'notification.create' then return public.push_notification(p_payload);
    when 'device.register' then return public.register_device(p_payload);
    else return jsonb_build_object('ok', false, 'error', 'unknown_operation');
  end case;
end;
$$;

-- ============================================================
-- مزامنة السحب والوقت والمبادئ
-- ============================================================

create or replace function public.server_time()
returns jsonb
language sql
volatile
as $$
  select jsonb_build_object(
    'server_time_ms', (extract(epoch from now()) * 1000)::bigint,
    'server_time_iso', now() at time zone 'UTC'
  );
$$;

create or replace function public.sync_pull(p_household uuid, p_cursor timestamptz default null, p_limit int default 200)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cursor timestamptz := coalesce(p_cursor, now() - interval '7 days');
  v_rows jsonb := '[]'::jsonb;
  v_next timestamptz := v_cursor;
  r record;
begin
  for r in
    select l.* from public.ledger l
    where l.household_id = p_household and l.server_received_at > v_cursor
    order by l.server_received_at asc, l.id asc
    limit p_limit
  loop
    v_rows := v_rows || jsonb_build_object(
      'table', 'ledger', 'op', 'upsert',
      'data', jsonb_build_object(
        'id', r.id,
        'household_id', r.household_id,
        'user_id', r.user_id,
        'type', r.type,
        'amount_minor', r.amount_minor,
        'category_id', r.category_id,
        'note', r.note,
        'payment_source', r.payment_source,
        'occurred_at_ms', (extract(epoch from r.occurred_at) * 1000)::bigint,
        'created_at_device_ms', (extract(epoch from r.created_at_device) * 1000)::bigint,
        'tz_offset_minutes', r.tz_offset_minutes,
        'server_received_at_ms', (extract(epoch from r.server_received_at) * 1000)::bigint,
        'reversal_of', r.reversal_of,
        'replaces_entry_id', r.replaces_entry_id,
        'bill_id', r.bill_id,
        'goal_id', r.goal_id,
        'settles_for_user_id', r.settles_for_user_id,
        'exceptional', r.exceptional,
        'important', r.important,
        'clock_skew', r.clock_skew,
        'splits', r.splits,
        'attachment', r.attachment
      )
    );
    if r.server_received_at > v_next then v_next := r.server_received_at; end if;
  end loop;

  for r in
    select b.* from public.bills b
    where b.household_id = p_household and b.created_at > v_cursor
    order by b.created_at asc limit p_limit
  loop
    v_rows := v_rows || jsonb_build_object(
      'table', 'bills', 'op', 'upsert',
      'data', jsonb_build_object(
        'id', r.id, 'household_id', r.household_id, 'template_id', r.template_id,
        'period', r.period, 'amount_minor', r.amount_minor, 'due_day', r.due_day,
        'due_at_ms', (extract(epoch from r.due_at) * 1000)::bigint,
        'status', r.status, 'paid_entry_id', r.paid_entry_id,
        'duplicate_flag', r.duplicate_flag, 'duplicate_of', r.duplicate_of,
        'version', r.version, 'created_at_ms', (extract(epoch from r.created_at) * 1000)::bigint
      )
    );
    if r.created_at > v_next then v_next := r.created_at; end if;
  end loop;

  for r in
    select t.* from public.bill_templates t
    where t.household_id = p_household and t.updated_at > v_cursor
    order by t.updated_at asc limit p_limit
  loop
    v_rows := v_rows || jsonb_build_object(
      'table', 'templates', 'op', 'upsert',
      'data', jsonb_build_object(
        'id', r.id, 'household_id', r.household_id, 'name', r.name,
        'icon_key', r.icon_key, 'category_id', r.category_id,
        'due_mode', r.due_mode, 'due_day', r.due_day,
        'remind_days_before', r.remind_days_before, 'estimate_mode', r.estimate_mode,
        'estimate_minor', r.estimate_minor, 'default_source', r.default_source,
        'version', r.version, 'archived', r.archived,
        'updated_at_ms', (extract(epoch from r.updated_at) * 1000)::bigint
      )
    );
    if r.updated_at > v_next then v_next := r.updated_at; end if;
  end loop;

  for r in
    select c.* from public.categories c
    where c.household_id = p_household
    order by c.name asc limit p_limit
  loop
    v_rows := v_rows || jsonb_build_object(
      'table', 'categories', 'op', 'upsert',
      'data', jsonb_build_object(
        'id', r.id, 'household_id', r.household_id, 'name', r.name,
        'icon_key', r.icon_key, 'color_key', r.color_key,
        'kind', r.kind, 'archived', r.archived
      )
    );
  end loop;

  for r in
    select cm.* from public.comments cm
    join public.ledger l on l.id = cm.entry_id
    where l.household_id = p_household and cm.created_at > v_cursor
    order by cm.created_at asc limit p_limit
  loop
    v_rows := v_rows || jsonb_build_object(
      'table', 'comments', 'op', 'upsert',
      'data', jsonb_build_object(
        'id', r.id, 'entry_id', r.entry_id, 'author_id', r.author_id,
        'body', r.body, 'created_at_ms', (extract(epoch from r.created_at) * 1000)::bigint,
        'server_received_at_ms', (extract(epoch from r.server_received_at) * 1000)::bigint
      )
    );
    if r.created_at > v_next then v_next := r.created_at; end if;
  end loop;

  for r in
    select n.* from public.notifications n
    where n.household_id = p_household and n.created_at > v_cursor
    order by n.created_at asc limit p_limit
  loop
    v_rows := v_rows || jsonb_build_object(
      'table', 'notifications', 'op', 'upsert',
      'data', jsonb_build_object(
        'id', r.id, 'household_id', r.household_id, 'recipient_id', r.recipient_id,
        'kind', r.kind, 'title', r.title, 'body', r.body, 'entry_id', r.entry_id,
        'created_at_ms', (extract(epoch from r.created_at) * 1000)::bigint,
        'read_at_ms', (extract(epoch from r.read_at) * 1000)::bigint
      )
    );
    if r.created_at > v_next then v_next := r.created_at; end if;
  end loop;

  return jsonb_build_object('rows', v_rows, 'next_cursor', v_next);
end;
$$;

create or replace function public.household_summary(p_household uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'household_id', h.id,
    'name', h.name,
    'members', coalesce((
      select jsonb_agg(jsonb_build_object('user_id', m.user_id,
               'role', m.role, 'display_name', coalesce(p.display_name, 'عضو'),
               'joined_at', (extract(epoch from m.joined_at) * 1000)::bigint))
      from public.household_members m
      join public.profiles p on p.user_id = m.user_id
      where m.household_id = h.id and m.unlinked_at is null
    ), '[]'::jsonb),
    'balance', public.v_household_balance(h.id),
    'pending_bills', coalesce((
      select count(*) from public.bills b
      where b.household_id = h.id and b.status = 'pending'
    ), 0),
    'next_bill', coalesce((
      select jsonb_build_object('id', b.id, 'period', b.period, 'due_at_ms',
                                (extract(epoch from b.due_at) * 1000)::bigint, 'amount_minor', b.amount_minor)
      from public.bills b
      where b.household_id = h.id and b.status = 'pending'
      order by b.due_at asc limit 1
    ), 'null'::jsonb)
  )
  from public.households h where h.id = p_household;
$$;

-- ============================================================
-- التقارير
-- ============================================================

create or replace function public.report_month(p_household uuid, p_start timestamptz, p_end timestamptz)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
with scoped as (
  select
    l.*,
    case when l.type = 'reversal' then o.type else l.type end as eff_type,
    case when l.type = 'reversal' then o.payment_source else l.payment_source end as eff_source,
    case when l.type = 'reversal' then o.user_id else l.user_id end as eff_user,
    case when l.type = 'reversal' then o.category_id else l.category_id end as eff_category,
    case when l.type = 'reversal' then -l.amount_minor else l.amount_minor end as gross
  from public.ledger l
  left join public.ledger o on l.type = 'reversal' and o.id = l.reversal_of
  where l.household_id = p_household and l.occurred_at >= p_start and l.occurred_at < p_end
),
cat_split as (
  select s.eff_category as category_id, sum(s.gross) as total, count(*) as cnt
  from scoped s
  cross join lateral jsonb_array_elements(s.splits) x
  where s.eff_type = 'expense'
    and s.eff_source in ('house', 'pocket')
    and coalesce((x.value ->> 'amount_minor')::bigint, 0) > 0
  group by s.eff_category
),
cat_single as (
  select s.eff_category as category_id, sum(s.gross) as total, count(*) as cnt
  from scoped s
  where s.eff_type = 'expense'
    and s.eff_source in ('house', 'pocket')
    and s.eff_category is not null
    and jsonb_array_length(s.splits) = 0
  group by s.eff_category
),
cat_all as (
  select category_id, sum(total) as total, sum(cnt) as cnt
  from (select * from cat_split union all select * from cat_single) u
  group by category_id
),
cat_ids as (
  select distinct eff_category as id
  from scoped
  where eff_type = 'expense' and eff_source in ('house', 'pocket')
),
spender as (
  select
    s.eff_user as user_id,
    sum(case when s.eff_type = 'expense' and s.eff_source in ('house','pocket') then s.gross else 0 end) as spent,
    sum(case when s.eff_type = 'deposit' then s.gross else 0 end) as deposited
  from scoped s
  group by s.eff_user
),
day_totals as (
  select
    (date_trunc('day', s.occurred_at at time zone 'Africa/Cairo') at time zone 'Africa/Cairo') as day_start,
    sum(case when s.eff_type = 'expense' and s.eff_source in ('house','pocket') then s.gross else 0 end) as total
  from scoped s
  group by 1
),
prev_cat as (
  select
    s.eff_category as category_id,
    sum(s.gross) as total
  from public.ledger l
  left join public.ledger o on l.type = 'reversal' and o.id = l.reversal_of
  cross join lateral (
    select case when l.type = 'reversal' then o.type else l.type end as eff_type,
           case when l.type = 'reversal' then o.category_id else l.category_id end as eff_category,
           case when l.type = 'reversal' then -l.amount_minor else l.amount_minor end as gross
  ) s
  where l.household_id = p_household
    and l.occurred_at >= (p_start - interval '1 month') and l.occurred_at < p_start
    and s.eff_type = 'expense'
    and s.gross > 0
  group by s.eff_category
)
select jsonb_build_object(
  'deposits_minor', coalesce((select sum(gross) from scoped where eff_type='deposit'), 0),
  'expenses_minor', coalesce((select sum(case when eff_type='expense' and eff_source in ('house','pocket') then gross else 0 end) from scoped), 0),
  'net_minor', coalesce((select sum(gross) from scoped where eff_type='deposit'), 0)
             - coalesce((select sum(case when eff_type='expense' and eff_source in ('house','pocket') then gross else 0 end) from scoped), 0),
  'house_paid_minor', coalesce((select sum(gross) from scoped where eff_type='expense' and eff_source='house'), 0),
  'pocket_paid_minor', coalesce((select sum(gross) from scoped where eff_type='expense' and eff_source='pocket'), 0),
  'settlements_minor', coalesce((select sum(gross) from scoped where eff_type='settlement'), 0),
  'goal_deposits_minor', coalesce((select sum(gross) from scoped where eff_type='goal_deposit'), 0),
  'goal_withdrawals_minor', coalesce((select sum(gross) from scoped where eff_type='goal_withdrawal'), 0),
  'categories',
    coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name,
        'total_minor', coalesce(a.total, 0),
        'count', coalesce(a.cnt, 0),
        'previous_minor', coalesce(pc.total, 0)
      ) order by coalesce(a.total, 0) desc)
      from cat_ids i
      join public.categories c on c.id = i.id
      left join cat_all a on a.category_id = c.id
      left join prev_cat pc on pc.category_id = c.id
    ), '[]'::jsonb),
  'spenders',
    coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', s.user_id,
        'spent_minor', s.spent,
        'deposited_minor', s.deposited,
        'share_percent', case when (select sum(gross) from scoped where eff_type='expense' and eff_source in ('house','pocket')) = 0
                                then 0 else ((s.spent * 100) / (select sum(gross) from scoped where eff_type='expense' and eff_source in ('house','pocket')))::int end
      ) order by s.spent desc)
      from spender s
    ), '[]'::jsonb),
  'top_expenses',
    coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', l.id, 'amount_minor', l.amount_minor, 'note', l.note,
        'category_id', l.category_id, 'user_id', l.user_id,
        'occurred_at_ms', (extract(epoch from l.occurred_at) * 1000)::bigint
      ) order by l.amount_minor desc limit 10)
      from scoped l where l.eff_type = 'expense' and l.eff_source in ('house','pocket')
    ), '[]'::jsonb),
  'busiest_day',
    coalesce((
      select jsonb_build_object('start_ms', (extract(epoch from d.day_start) * 1000)::bigint, 'total_minor', d.total)
      from day_totals d order by d.total desc limit 1
    ), 'null'::jsonb),
  'exceptional',
    coalesce((
      select jsonb_agg(jsonb_build_object('id', l.id, 'amount_minor', l.amount_minor, 'note', l.note,
        'category_id', l.category_id, 'occurred_at_ms', (extract(epoch from l.occurred_at) * 1000)::bigint))
      from scoped l where l.eff_type = 'expense' and l.exceptional
    ), '[]'::jsonb),
  'important',
    coalesce((
      select jsonb_agg(jsonb_build_object('id', l.id, 'amount_minor', l.amount_minor, 'note', l.note,
        'category_id', l.category_id, 'occurred_at_ms', (extract(epoch from l.occurred_at) * 1000)::bigint))
      from scoped l where l.eff_type = 'expense' and l.important
    ), '[]'::jsonb),
  'previous_month_minor', public.fn_month_expense_total(p_household, p_start - interval '1 month', p_start),
  'previous_year_minor', public.fn_month_expense_total(p_household, (p_start - interval '1 year'), (p_start - interval '1 year') + interval '1 month')
);
$$;

-- عرض التسوية قبل إنشائها (يُنشئ التطبيق الصفّ ويحفظه عبر RPC).
create or replace function public.preview_settlement(p_household uuid, p_member uuid)
returns jsonb
language sql
stable
as $$
  select jsonb_build_object('amount_minor', public.v_member_entitlement(p_household, p_member));
$$;

-- تسوية مباشرة من السيرفر (تُستخدم في تصحيحات الإدارة).
create or replace function public.settle_member(p_household uuid, p_member uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_amount bigint := public.v_member_entitlement(p_household, p_member);
  v_id uuid := gen_random_uuid();
begin
  if v_amount <= 0 then
    return jsonb_build_object('ok', false, 'error', 'nothing_to_settle');
  end if;
  if not public.is_household_member(p_household, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  insert into public.ledger (id, household_id, user_id, type, amount_minor, payment_source,
                             occurred_at, created_at_device, tz_offset_minutes, settles_for_user_id)
  values (v_id, p_household, auth.uid(), 'settlement', v_amount, 'house', now(), now(), 120, p_member);
  return jsonb_build_object('ok', true, 'id', v_id, 'amount_minor', v_amount);
end;
$$;

-- ------------------------------------------------------------
-- الفواتير
-- ------------------------------------------------------------

-- تسديد فاتورة: يُربط بمصروف فعلي، ويُعلَم الفاتورة الأخرى إن تكرّرت.
create or replace function public.mark_bill_paid(p_bill_id uuid, p_entry_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_bill public.bills%rowtype;
  v_hh uuid;
  v_other uuid;
  v_duplicate boolean := false;
begin
  select * into v_bill from public.bills where id = p_bill_id;
  if v_bill.id is null then
    raise exception 'bill_not_found' using errcode = 'P0002';
  end if;
  v_hh := v_bill.household_id;
  if not public.is_household_member(v_hh, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  select household_id into v_hh from public.ledger where id = p_entry_id;
  if v_hh is null or v_hh <> v_bill.household_id then
    raise exception 'entry_not_in_household' using errcode = '42501';
  end if;
  if (select type from public.ledger where id = p_entry_id) <> 'expense' then
    raise exception 'entry_not_expense' using errcode = '22023';
  end if;

  update public.bills
  set status = 'paid', paid_entry_id = p_entry_id, version = version + 1
  where id = p_bill_id;

  select b.id into v_other
  from public.bills b
  where b.household_id = v_bill.household_id
    and b.template_id = v_bill.template_id
    and b.period = v_bill.period
    and b.status = 'paid'
    and b.id <> p_bill_id;

  if v_other is not null then
    v_duplicate := true;
    update public.bills set duplicate_flag = true, duplicate_of = p_bill_id where id = v_other;
    update public.bills set duplicate_flag = true, duplicate_of = v_other where id = p_bill_id;
  end if;

  return jsonb_build_object('ok', true, 'bill_id', p_bill_id, 'duplicate', v_duplicate);
end;
$$;

-- إنشاء الفواتير المعلّقة لشهر قادم (تُشغَّل عبر pg_cron).
create or replace function public.generate_bill_instances(p_lookahead_days int default 45)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_due timestamptz;
  v_amount bigint;
  v_bill_id uuid;
  v_count int := 0;
  v_month_start date;
begin
  for r in
    select t.id, t.household_id, t.due_mode, t.due_day, t.estimate_mode, t.estimate_minor
    from public.bill_templates t
    where t.archived = false
  loop
    for v_month_start in
      select d::date
      from generate_series(
        date_trunc('month', now())::date,
        (date_trunc('month', now()) + (p_lookahead_days || ' days')::interval)::date,
        interval '1 month'
      ) d
    loop
      if r.due_mode = 'last_day_of_month' then
        v_due := (v_month_start + (interval '1 month - 1 day')) at time zone 'Africa/Cairo';
      else
        v_due := (v_month_start + ((r.due_day - 1) || ' days')::interval) at time zone 'Africa/Cairo';
      end if;
      if v_due < now() - interval '1 day' then continue; end if;

      if r.estimate_mode = 'fixed' and r.estimate_minor is not null then
        v_amount := r.estimate_minor;
      else
        select coalesce(avg(amount_minor), 0) into v_amount
        from public.bills b
        where b.template_id = r.id and b.status = 'paid' and b.amount_minor >= 0
        order by b.created_at desc limit 3;
      end if;
      v_bill_id := public.fn_bill_id(r.id, to_char(v_month_start, 'YYYY-MM'));
      begin
        insert into public.bills (id, household_id, template_id, period, amount_minor, due_day, due_at, status)
        values (v_bill_id, r.household_id, r.id, to_char(v_month_start, 'YYYY-MM'),
                v_amount, r.due_day, v_due, 'pending');
        v_count := v_count + 1;
      exception when unique_violation then
        -- سبق إنشاؤها (جهازان أوفلاين) — اندماج سليم.
        continue;
      end;
    end loop;
  end loop;
  return v_count;
end;
$$;

create or replace function public.bill_reminders()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_count int := 0;
  v_body text;
  v_id uuid;
begin
  for r in
    select b.*, t.name as template_name, c.name as category_name,
           (select count(*) from public.household_members m where m.household_id = b.household_id and m.unlinked_at is null) as member_count
    from public.bills b
    join public.bill_templates t on t.id = b.template_id
    left join public.categories c on c.id = t.category_id
    where b.status = 'pending'
      and b.due_at <= now() + interval '3 days'
      and b.due_at >= now()
  loop
    if r.member_count <= 1 then continue; end if;
    v_body := format('%s · %s', r.template_name, to_char(r.due_at at time zone 'Africa/Cairo', 'EEEE d MMMM'));
    for v_id in
      select m.user_id from public.household_members m
      where m.household_id = r.household_id and m.unlinked_at is null
        and m.user_id <> (select user_id from public.household_members where household_id = r.household_id and role = 'owner' limit 1)
    loop
      insert into public.notifications (id, household_id, recipient_id, kind, title, body)
      values (public.fn_uuid_v5('a1b2c3d4-e5f6-7890-abcd-ef1234567890',
                 'bill_due:' || r.id::text || ':' || v_id::text),
              r.household_id, v_id, 'bill_due', 'فاتورة قادمة', v_body)
      on conflict do nothing;
      v_count := v_count + 1;
    end loop;
  end loop;
  return v_count;
end;
$$;

-- ============================================================
-- قيود الدفتر ونوايت الإشعارات
-- ============================================================

-- الدفتر ثابت: أي محاولة تحديث أو حذف ترفض.
create or replace function public.fn_ledger_is_append_only()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  raise exception 'ledger_is_append_only'
    using errcode = '42501', message = 'لا يمكن تعديل أو حذف صف في الدفتر؛ أضف صف تراجع.';
end;
$$;

drop trigger if exists trg_ledger_append_only on public.ledger;
create trigger trg_ledger_append_only
  before update or delete on public.ledger
  for each row execute function public.fn_ledger_is_append_only();

-- تنبيه الطرف الآخر عند أي عملية (المبالغ تُحذف إن اختار صاحبه ذلك).
create or replace function public.fn_ledger_activity_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_actor text;
  v_amount text;
  v_category text;
  v_time text;
  v_body text;
begin
  if new.type not in ('expense', 'deposit', 'settlement') then
    return new;
  end if;

  select coalesce(p.display_name, 'أحد الزوجين') into v_actor
  from public.profiles p where p.user_id = new.user_id;

  select coalesce(c.name, 'بدون فئة') into v_category
  from public.categories c where c.id = new.category_id;

  v_time := to_char(new.occurred_at at time zone 'Africa/Cairo', 'HH24:MI');

  for r in
    select m.user_id
    from public.household_members m
    where m.household_id = new.household_id
      and m.unlinked_at is null
      and m.user_id <> new.user_id
  loop
    if coalesce((select hide_amounts_in_push from public.profiles where user_id = r.user_id), false) then
      v_amount := '';
    else
      v_amount := ' ' || new.amount_minor::text || ' جنيه';
    end if;

    case new.type
      when 'expense' then
        v_body := v_actor || ' صرف' || v_amount || ' على: ' || v_category || ' · ' || v_time;
      when 'deposit' then
        v_body := v_actor || ' ودع' || v_amount || ' للخزينة · ' || v_time;
      else
        v_body := v_actor || ' سدّد' || v_amount || ' · ' || v_time;
    end case;

    insert into public.notifications (id, household_id, recipient_id, kind, title, body, entry_id)
    values (
      public.fn_uuid_v5('a1b2c3d4-e5f6-7890-abcd-ef1234567890',
        'ledger:' || new.id::text || ':' || r.user_id::text),
      new.household_id,
      r.user_id,
      'ledger_activity',
      'تحديث في الدفتر',
      v_body,
      new.id
    )
    on conflict do nothing;
  end loop;

  return new;
end;
$$;

drop trigger if exists trg_ledger_activity_notification on public.ledger;
create trigger trg_ledger_activity_notification
  after insert on public.ledger
  for each row execute function public.fn_ledger_activity_notification();

-- إعادة حساب تقدّم الهدف بعد أي صفّ مرتبط به.
create or replace function public.fn_goal_recompute()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.goals g
  set current_minor = public.v_goal_balance(g.id)
  where g.id in (select distinct goal_id from public.ledger where goal_id is not null);
  return new;
end;
$$;

drop trigger if exists trg_goal_recompute on public.ledger;
create trigger trg_goal_recompute
  after insert on public.ledger
  for each row execute function public.fn_goal_recompute();

-- ------------------------------------------------------------
-- ارتباطات البيوت
-- ------------------------------------------------------------

create or replace function public.request_unlink(p_household uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  if not public.is_household_member(p_household, auth.uid()) then
    raise exception 'not_a_member' using errcode = '42501';
  end if;
  insert into public.unlink_requests (household_id, requester_id, status)
  values (p_household, auth.uid(), 'pending') returning id into v_id;
  return jsonb_build_object('ok', true, 'request_id', v_id);
end;
$$;

create or replace function public.approve_unlink(p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
begin
  select * into r from public.unlink_requests where id = p_request_id and r.status = 'pending';
  if r.id is null then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  if not public.is_household_member(r.household_id, auth.uid())
     or r.requester_id = auth.uid() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  update public.household_members set unlinked_at = now()
  where household_id = r.household_id and user_id = r.requester_id and unlinked_at is null;
  update public.unlink_requests set status = 'approved', decided_at = now() where id = p_request_id;
  return jsonb_build_object('ok', true, 'approved', true);
end;
$$;

create or replace function public.cancel_unlink(p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.unlink_requests set status = 'cancelled', decided_at = now()
  where id = p_request_id and requester_id = auth.uid();
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.expire_unlinks()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare r record; v_count int := 0;
begin
  for r in
    select u.* from public.unlink_requests u
    where u.status = 'pending' and u.created_at < now() - interval '7 days'
  loop
    update public.household_members set unlinked_at = now()
    where household_id = r.household_id and user_id = r.requester_id and unlinked_at is null;
    update public.unlink_requests set status = 'expired', decided_at = now() where id = r.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- ------------------------------------------------------------
-- الصيانة المجدولة
-- ------------------------------------------------------------

-- انتهاء صلاحية أكواد الاقتران (تُبقي السجل قابلًا للتشخيص).
create or replace function public.expire_pairings()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare r record; v_count int := 0;
begin
  for r in
    select p.* from public.pairing_codes p
    where p.used_at is null and p.expires_at < now()
  loop
    update public.pairing_codes set used_at = now() where household_id = r.household_id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise notice 'pg_cron غير مثبّت في هذا المشروع؛ سيتم تخطّي حزم الجدولة (ويمكن تفعيلها لاحقًا).';
    return;
  end if;

  if exists (select 1 from cron.job where jobname = 'baytna-bills-monthly') then
    perform cron.unschedule('baytna-bills-monthly');
  end if;
  if exists (select 1 from cron.job where jobname = 'baytna-bill-reminders') then
    perform cron.unschedule('baytna-bill-reminders');
  end if;
  if exists (select 1 from cron.job where jobname = 'baytna-expire-pairings') then
    perform cron.unschedule('baytna-expire-pairings');
  end if;
  if exists (select 1 from cron.job where jobname = 'baytna-expire-unlinks') then
    perform cron.unschedule('baytna-expire-unlinks');
  end if;

  perform cron.schedule('baytna-bills-monthly', '0 2 1 * *', 'select public.generate_bill_instances();');
  perform cron.schedule('baytna-bill-reminders', '0 7 * * *', 'select public.bill_reminders();');
  perform cron.schedule('baytna-expire-pairings', '*/15 * * * *', 'select public.expire_pairings();');
  perform cron.schedule('baytna-expire-unlinks', '0 * * * *', 'select public.expire_unlinks();');
end
$$;

-- لا تُتاح هذه الدوال للزوار غير المسجّلين.
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'push_entry','push_category','push_template','push_bill','push_budget','push_goal',
        'push_comment','push_notification','register_device','apply_operation','create_household',
        'regenerate_pairing_code','preview_pairing_code','request_join','decide_join','mark_bill_paid',
        'settle_member','preview_settlement','generate_bill_instances','bill_reminders',
        'report_month','sync_pull','household_summary','server_time','fn_ledger_checksum',
        'request_unlink','approve_unlink','cancel_unlink','expire_unlinks','expire_pairings'
      )
  loop
    -- إزالة الإذن العام (الذي يمنحه supabase الافتراضي لكل الدوال)، ثم منحه
    -- للمستخدمين المصادَق عليهم فقط.
    execute format('revoke execute on function %s from public', r.signature);
    execute format('grant execute on function %s to authenticated', r.signature);
  end loop;
end
$$;

commit;

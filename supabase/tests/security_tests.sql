-- ============================================================
-- اختبارات أمان
-- يُشغَّل داخل مشروع Supabase على قاعدة اختبار:
--   psql "$TEST_DATABASE_URL" -f supabase/tests/security_tests.sql
--
-- كل كتلة تستنفي عملية محظورة، وترفع خطأً إذا نجحت العملية.
-- ============================================================

-- عند التشغيل عبر psql أضف: -v ON_ERROR_STOP=1

-- ------ 0) بيانات اختبار: بيت أحمد ورنا، وأحمد المالك ------
do $$
begin
  perform set_config('role', 'postgres', true);
  insert into public.profiles (user_id, display_name) values
    ('11111111-1111-1111-1111-111111111111', 'أحمد'),
    ('22222222-2222-2222-2222-222222222222', 'رنا')
  on conflict (user_id) do update set display_name = excluded.display_name;

  insert into public.households (id, name, created_by) values
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'بيت أحمد ورنا', '11111111-1111-1111-1111-111111111111')
  on conflict (id) do nothing;

  insert into public.household_members (household_id, user_id, role) values
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'owner'),
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '22222222-2222-2222-2222-222222222222', 'member')
  on conflict (household_id, user_id) do update set role = excluded.role, unlinked_at = null;
end $$;

-- ------ 1) لا كتابة مباشرة في الدفتر ------
do $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

  begin
    insert into public.ledger (id, household_id, user_id, type, amount_minor, occurred_at, created_at_device, tz_offset_minutes)
    values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
            '11111111-1111-1111-1111-111111111111', 'deposit', 200, now(), now(), 120);
    raise exception 'FAIL: direct insert into ledger was allowed';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- ------ 2) لا تعديل مباشر ------
do $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

  begin
    update public.ledger set note = 'تعديل مباشر' where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
    raise exception 'FAIL: direct update of ledger was allowed';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- ------ 3) لا حذف مباشر ------
do $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

  begin
    delete from public.ledger where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
    raise exception 'FAIL: direct delete of ledger was allowed';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- ------ 4) الدفتر ثابت حتى عند صلاحية المالك ------
do $$
begin
  perform set_config('role', 'postgres', true);
  insert into public.ledger (id, household_id, user_id, type, amount_minor, occurred_at, created_at_device, tz_offset_minutes)
  values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
          '11111111-1111-1111-1111-111111111111', 'deposit', 200, now(), now(), 120);

  begin
    update public.ledger set note = 'تعديل مباشر' where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
    raise exception 'FAIL: ledger row was updated';
  exception when raise_exception then
    null;
  end;

  begin
    delete from public.ledger where id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
    raise exception 'FAIL: ledger row was deleted';
  exception when raise_exception then
    null;
  end;
end $$;

-- ------ 5) قراءة بيت آخر مرفوضة ------
do $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);

  begin
    if exists (select 1 from public.ledger where household_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') then
      raise exception 'FAIL: مستخدم بيت آخر قرأ الدفتر';
    end if;
    if exists (select 1 from public.households where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') then
      raise exception 'FAIL: مستخدم بيت آخر قرأ بيانات البيت';
    end if;
  end;
end $$;

-- ------ 6) ربط شخص ببيتين مرفوض ------
do $$
begin
  perform set_config('role', 'postgres', true);
  insert into public.households (id, name, created_by) values
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'بيت تجريبي', '33333333-3333-3333-3333-333333333333');
  begin
    insert into public.household_members (household_id, user_id, role) values
      ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'member');
    insert into public.household_members (household_id, user_id, role) values
      ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '33333333-3333-3333-3333-333333333333', 'member');
    raise exception 'FAIL: عضو رُبط ببيتين نشطين';
  exception when unique_violation then
    null;
  end;
end $$;

-- ------ 7) دفع صف لبيت أجنبي مرفوض ------
do $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);

  begin
    perform public.push_entry(jsonb_build_object(
      'id', 'cccccccc-cccc-cccc-cccc-cccccccccccc',
      'household_id', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      'type', 'deposit', 'amount_minor', 100,
      'occurred_at_ms', (extract(epoch from now()) * 1000)::bigint,
      'created_at_device_ms', (extract(epoch from now()) * 1000)::bigint,
      'tz_offset_minutes', 120
    ));
    raise exception 'FAIL: دُفعت عملية لبيت غير التابع';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- ------ 8) تراجع مزدوج يُعدّ نجاحًا ------
do $$
begin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

  perform public.push_entry(jsonb_build_object(
    'id', 'dddddddd-dddd-dddd-dddd-dddddddddddd',
    'household_id', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'type', 'expense', 'amount_minor', 200,
    'category_id', 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
    'payment_source', 'house',
    'occurred_at_ms', (extract(epoch from now()) * 1000)::bigint,
    'created_at_device_ms', (extract(epoch from now()) * 1000)::bigint,
    'tz_offset_minutes', 120
  ));

  perform public.push_entry(jsonb_build_object(
    'id', 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
    'household_id', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'type', 'reversal',
    'amount_minor', -200,
    'category_id', 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
    'reversal_of', 'dddddddd-dddd-dddd-dddd-dddddddddddd',
    'occurred_at_ms', (extract(epoch from now()) * 1000)::bigint,
    'created_at_device_ms', (extract(epoch from now()) * 1000)::bigint,
    'tz_offset_minutes', 120
  ));

  perform public.push_entry(jsonb_build_object(
    'id', 'ffffffff-ffff-ffff-ffff-ffffffffffff',
    'household_id', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'type', 'reversal',
    'amount_minor', -200,
    'reversal_of', 'dddddddd-dddd-dddd-dddd-dddddddddddd',
    'occurred_at_ms', (extract(epoch from now()) * 1000)::bigint,
    'created_at_device_ms', (extract(epoch from now()) * 1000)::bigint,
    'tz_offset_minutes', 120
  ));

  if (public.push_entry(jsonb_build_object(
    'id', 'ffffffff-ffff-ffff-ffff-ffffffffffff',
    'household_id', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'type', 'reversal',
    'amount_minor', -200,
    'reversal_of', 'dddddddd-dddd-dddd-dddd-dddddddddddd',
    'occurred_at_ms', (extract(epoch from now()) * 1000)::bigint,
    'created_at_device_ms', (extract(epoch from now()) * 1000)::bigint,
    'tz_offset_minutes', 120
  ))->>'duplicate' <> 'true') then
    raise exception 'FAIL: الترجيع الثاني لم يُعامل كنجاح';
  end if;
end $$;

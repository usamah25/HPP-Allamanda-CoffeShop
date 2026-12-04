-- Allamanda HPP — Test suite for migration 0010 (Unified Workspace Seed, Provenance & Copy Previous Month)
begin;

do $test$
declare
  u_owner uuid := gen_random_uuid();
  ws_main uuid;
  res jsonb;
  origin_oct jsonb;
  origin_dec jsonb;
  exp_oct_id uuid;
  exp_oct_cat uuid;
  exp_nov_id uuid;
  exp_nov_cat uuid;
  custom_cat uuid;
  copied_cnt integer;
  cap_cnt integer;
  v_err boolean;
  hpp_dec jsonb;
begin
  insert into auth.users (id, email) values (u_owner, 'unified-owner@allamanda.test');

  perform set_config('request.jwt.claim.sub', u_owner::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', u_owner::text, 'role', 'authenticated')::text, true);
  set local role authenticated;

  -- 1. Create primary workspace with initial Oct-Nov 2026 data (`is_demo = false`)
  ws_main := public.create_workspace_with_initial_data('Allamanda Kopi Bintaro');

  if (select is_demo from public.workspaces where id = ws_main) then
    raise exception 'FAIL [1a]: primary workspace must have is_demo = false';
  end if;
  if (select initial_seed_applied_at from public.workspaces where id = ws_main) is null then
    raise exception 'FAIL [1b]: initial_seed_applied_at must be stamped';
  end if;

  -- 2. Verify all initial rows are tagged `source_type = seed_simulation`
  if (select count(*) from public.expenses where workspace_id = ws_main and source_type = 'seed_simulation') <> 79 then
    raise exception 'FAIL [2a]: expected 79 seed_simulation expenses';
  end if;
  if (select count(*) from public.calculations where workspace_id = ws_main and source_type = 'seed_simulation') <> 17 then
    raise exception 'FAIL [2b]: expected 17 seed_simulation calculations';
  end if;
  if (select count(*) from public.ingredients where workspace_id = ws_main and source_type = 'seed_simulation') <> 13 then
    raise exception 'FAIL [2c]: expected 13 seed_simulation ingredients';
  end if;
  if (select count(*) from public.products where workspace_id = ws_main and source_type = 'seed_simulation') <> 8 then
    raise exception 'FAIL [2d]: expected 8 seed_simulation products';
  end if;
  if (select count(*) from public.resource_costs where workspace_id = ws_main and origin_type = 'seed_simulation') = 0 then
    raise exception 'FAIL [2e]: expected seed_simulation origin_type on resource_costs';
  end if;

  -- 3. Guard: `delete_demo_workspace` MUST reject deleting primary workspace
  v_err := false;
  begin
    perform public.delete_demo_workspace(ws_main);
  exception when others then
    v_err := sqlerrm like '%Hanya workspace demo%';
  end;
  if not v_err then
    raise exception 'FAIL [3]: primary workspace must be protected from delete_demo_workspace';
  end if;

  -- 4. Editing one Oct simulation expense promotes ONLY that row to `user_entry` without touching Nov or siblings
  select id, category_id into exp_oct_id, exp_oct_cat
    from public.expenses
   where workspace_id = ws_main and period = '2026-10-01' and name like 'Token Listrik PLN Prabayar #1%'
   limit 1;

  perform public.save_expense(jsonb_build_object(
    'id', exp_oct_id,
    'workspace_id', ws_main,
    'category_id', exp_oct_cat,
    'name', 'Token Listrik PLN #1 (Dikoreksi)',
    'classification', 'abc_overhead',
    'amount', '1200000',
    'transaction_date', '2026-10-05',
    'period', '2026-10-01',
    'payment_method', 'bank_transfer',
    'is_estimate', false,
    'source_note', 'Struk asli PLN'
  ));

  if (select source_type from public.expenses where id = exp_oct_id) <> 'user_entry' then
    raise exception 'FAIL [4a]: edited seed expense must promote to user_entry';
  end if;
  if (select count(*) from public.expenses where workspace_id = ws_main and period = '2026-10-01' and source_type = 'seed_simulation') <> 38 then
    raise exception 'FAIL [4b]: untouched Oct sibling expenses must stay seed_simulation';
  end if;
  if (select count(*) from public.expenses where workspace_id = ws_main and period = '2026-11-01' and source_type = 'seed_simulation') <> 40 then
    raise exception 'FAIL [4c]: Nov expenses must be completely untouched';
  end if;

  -- 5. Deleting a seed expense + re-running `ensure_initial_oct_nov_2026_seed` is idempotent & does NOT overwrite/re-insert
  select id into exp_nov_id
    from public.expenses
   where workspace_id = ws_main and period = '2026-11-01' and classification = 'unexpected_expense'
   limit 1;
  perform public.delete_expense(exp_nov_id);

  res := public.ensure_initial_oct_nov_2026_seed(ws_main);
  if (res->>'seeded')::boolean then
    raise exception 'FAIL [5a]: re-running initial seed must be no-op (got %)', res;
  end if;
  if (select amount from public.expenses where id = exp_oct_id) <> 1200000 then
    raise exception 'FAIL [5b]: user edit was overwritten by re-seed';
  end if;
  if exists (select 1 from public.expenses where id = exp_nov_id) then
    raise exception 'FAIL [5c]: deleted simulation row was re-inserted';
  end if;

  -- 6. Copy selected Nov expenses to Dec 2026 as editable initial values (`is_estimate=true`, `user_entry`) + idempotent
  select id, category_id into exp_nov_id, exp_nov_cat
    from public.expenses
   where workspace_id = ws_main and period = '2026-11-01' and name like 'Sewa Ruko Area Produksi%'
   limit 1;

  copied_cnt := public.copy_expenses_to_period(
    ws_main,
    '2026-12-01',
    jsonb_build_array(
      jsonb_build_object(
        'source_expense_id', exp_nov_id,
        'category_id', exp_nov_cat,
        'name', 'Sewa Ruko Area Produksi 60% (Des)',
        'classification', 'abc_overhead',
        'amount', '4600000',
        'day_of_month', 31,
        'payment_method', 'bank_transfer',
        'notes', 'Penyesuaian awal Des'
      )
    )
  );
  if copied_cnt <> 1 then
    raise exception 'FAIL [6a]: expected 1 copied expense, got %', copied_cnt;
  end if;

  -- Re-copy same source row into Dec 2026 -> 0 duplicates
  copied_cnt := public.copy_expenses_to_period(
    ws_main,
    '2026-12-01',
    jsonb_build_array(
      jsonb_build_object(
        'source_expense_id', exp_nov_id,
        'category_id', exp_nov_cat,
        'name', 'Sewa Ruko Area Produksi 60% (Des)',
        'classification', 'abc_overhead',
        'amount', '4600000',
        'day_of_month', 31,
        'payment_method', 'bank_transfer'
      )
    )
  );
  if copied_cnt <> 0 then
    raise exception 'FAIL [6b]: duplicate copy should insert 0 rows, got %', copied_cnt;
  end if;

  -- Capacities were auto-carried forward to Dec 2026 so HPP calculation works right away!
  select count(*) into cap_cnt
    from public.activity_capacity
   where workspace_id = ws_main and period = '2026-12-01';
  if cap_cnt <> 6 then
    raise exception 'FAIL [6c]: expected 6 carried-forward capacities for Dec 2026, got %', cap_cnt;
  end if;

  hpp_dec := public.hpp_calculate(
    (select id from public.products where workspace_id = ws_main and name = 'Es Kopi Gula Aren'),
    '2026-12-01'
  );
  if (hpp_dec->>'unit_cost')::numeric <= 0 then
    raise exception 'FAIL [6d]: Dec 2026 HPP should compute immediately after copying expense';
  end if;

  -- 7. `ensure_default_category_allocation` sums to exact 100% for custom operational category
  insert into public.expense_categories (workspace_id, name, default_classification)
  values (ws_main, 'Biaya Custom Uji', 'abc_overhead')
  returning id into custom_cat;

  perform public.ensure_default_category_allocation(ws_main, custom_cat);
  if (select sum(share_pct) from public.expense_category_default_allocations where category_id = custom_cat) <> 100 then
    raise exception 'FAIL [7]: auto default allocation must sum to exactly 100';
  end if;

  -- 8. `period_data_origin` reports mixed Oct vs pure user_entry Dec
  origin_oct := public.period_data_origin(ws_main, '2026-10-01');
  origin_dec := public.period_data_origin(ws_main, '2026-12-01');
  if not (origin_oct->>'has_seed_simulation')::boolean or (origin_oct->>'is_all_seed_simulation')::boolean then
    raise exception 'FAIL [8a]: Oct should be mixed simulation + user_entry: %', origin_oct;
  end if;
  if (origin_dec->>'has_seed_simulation')::boolean or (origin_dec->>'expense_user_count')::integer <> 1 then
    raise exception 'FAIL [8b]: Dec should be pure user_entry: %', origin_dec;
  end if;
end $test$;

select 'ALL UNIFIED WORKSPACE SEED, PROVENANCE & COPY-MONTH TESTS PASSED' as result;
rollback;

-- Allamanda HPP — Test suite for migration 0012 (Repeat Ingredient Purchases)
begin;

do $test$
declare
  u_owner uuid := gen_random_uuid();
  u_other uuid := gen_random_uuid();
  ws_main uuid;
  ing_susu uuid;
  p_latte uuid;
  id_p1 uuid;
  id_p2 uuid;
  id_p3 uuid;
  id_back uuid;
  hpp_1 numeric;
  hpp_2 numeric;
  hpp_after_back numeric;
  hpp_after_del numeric;
  summary_dec jsonb;
  v_err boolean;
begin
  insert into auth.users (id, email) values
    (u_owner, 'purch-owner@allamanda.test'),
    (u_other, 'purch-other@allamanda.test');

  perform set_config('request.jwt.claim.sub', u_owner::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', u_owner::text, 'role', 'authenticated')::text, true);
  set local role authenticated;

  ws_main := public.create_workspace_with_initial_data('Allamanda Kopi Bintaro');
  select id into ing_susu from public.ingredients where workspace_id = ws_main and name = 'Susu Fresh Milk Full Cream';
  select id into p_latte from public.products where workspace_id = ws_main and name = 'Cafe Latte';

  -- Ensure Dec 2026 capacities exist for HPP checks
  perform public.ensure_period_capacities(ws_main, '2026-12-01');

  -- 1. Direct client INSERT into ingredient_purchases must be rejected by RLS
  v_err := false;
  begin
    insert into public.ingredient_purchases (
      workspace_id, ingredient_id, purchased_at, period, qty_input, unit_input, qty_base, total_price, is_estimate, source_note
    ) values (
      ws_main, ing_susu, '2026-12-02', '2026-12-01', 10, 'L', 10000, 220000, false, 'Direct insert test'
    );
  exception when insufficient_privilege then
    v_err := true;
  end;
  if not v_err then
    raise exception 'FAIL [1]: direct client INSERT on ingredient_purchases must fail RLS';
  end if;

  -- 2. Two repeat purchases at the SAME price BOTH get logged and summed accurately
  id_p1 := public.record_ingredient_purchase(jsonb_build_object(
    'workspace_id', ws_main,
    'ingredient_id', ing_susu,
    'qty_input', '10',
    'unit_input', 'L',
    'total_price', '220000',
    'purchased_at', '2026-12-02',
    'source_note', 'Agen Susu #1'
  ));
  id_p2 := public.record_ingredient_purchase(jsonb_build_object(
    'workspace_id', ws_main,
    'ingredient_id', ing_susu,
    'qty_input', '5',
    'unit_input', 'L',
    'total_price', '110000',
    'purchased_at', '2026-12-06',
    'source_note', 'Agen Susu #2 (harga sama Rp22.000/L)'
  ));

  if (select count(*) from public.ingredient_purchases where workspace_id = ws_main and ingredient_id = ing_susu) <> 2 then
    raise exception 'FAIL [2a]: expected 2 repeat purchase rows';
  end if;
  if (select purchase_price / purchase_qty_base from public.ingredients where id = ing_susu) <> 22 then
    raise exception 'FAIL [2b]: expected latest unit cost = 22 Rp/ml';
  end if;
  hpp_1 := (public.hpp_calculate(p_latte, '2026-12-01')->>'unit_cost')::numeric;

  -- 3. Newer purchase at HIGHER price (Rp26.000/L = 26 Rp/ml) updates latest price & raises Cafe Latte HPP
  id_p3 := public.record_ingredient_purchase(jsonb_build_object(
    'workspace_id', ws_main,
    'ingredient_id', ing_susu,
    'qty_input', '10',
    'unit_input', 'L',
    'total_price', '260000',
    'purchased_at', '2026-12-15',
    'source_note', 'Harga naik pertengahan Des'
  ));

  if (select purchase_price / purchase_qty_base from public.ingredients where id = ing_susu) <> 26 then
    raise exception 'FAIL [3a]: expected latest unit cost updated to 26 Rp/ml';
  end if;
  hpp_2 := (public.hpp_calculate(p_latte, '2026-12-01')->>'unit_cost')::numeric;
  if hpp_2 <= hpp_1 then
    raise exception 'FAIL [3b]: Cafe Latte HPP should rise after newer higher milk purchase (% vs %)', hpp_2, hpp_1;
  end if;

  -- 4. Backdated purchase (2026-12-04 @ Rp20.000/L) logs in history & total WITHOUT downgrading newer price!
  id_back := public.record_ingredient_purchase(jsonb_build_object(
    'workspace_id', ws_main,
    'ingredient_id', ing_susu,
    'qty_input', '2',
    'unit_input', 'L',
    'total_price', '40000',
    'purchased_at', '2026-12-04',
    'source_note', 'Nota susulan 4 Des'
  ));
  if (select purchase_price / purchase_qty_base from public.ingredients where id = ing_susu) <> 26 then
    raise exception 'FAIL [4a]: backdated purchase must NOT overwrite newer ingredient price';
  end if;
  hpp_after_back := (public.hpp_calculate(p_latte, '2026-12-01')->>'unit_cost')::numeric;
  if hpp_after_back <> hpp_2 then
    raise exception 'FAIL [4b]: backdated purchase must not alter live HPP';
  end if;

  -- 5. Exact TEXT summary RPC & operational expenses remain completely separate (0 rows added to expenses!)
  summary_dec := public.ingredient_purchase_summary(ws_main, '2026-12-01');
  if (summary_dec->>'total_spent')::numeric <> 630000
     or (summary_dec->>'purchase_count')::int <> 4
     or (summary_dec->>'distinct_ingredients')::int <> 1 then
    raise exception 'FAIL [5a]: Dec purchase summary mismatch: %', summary_dec;
  end if;
  if (select count(*) from public.expenses where workspace_id = ws_main and period = '2026-12-01') <> 0 then
    raise exception 'FAIL [5b]: ingredient purchases must NOT auto-insert into operational expenses';
  end if;

  -- 6. Incompatible unit rejected cleanly
  v_err := false;
  begin
    perform public.record_ingredient_purchase(jsonb_build_object(
      'workspace_id', ws_main,
      'ingredient_id', ing_susu,
      'qty_input', '1',
      'unit_input', 'kg',
      'total_price', '25000',
      'purchased_at', '2026-12-16'
    ));
  exception when raise_exception then
    v_err := sqlerrm like '%tidak cocok%';
  end;
  if not v_err then
    raise exception 'FAIL [6]: incompatible unit (kg for ml ingredient) must fail';
  end if;

  -- 7. Deleting the latest purchase (id_p3) restores ingredient price to previous latest purchase (id_p2 = 22 Rp/ml)
  perform public.delete_ingredient_purchase(id_p3);
  if (select purchase_price / purchase_qty_base from public.ingredients where id = ing_susu) <> 22 then
    raise exception 'FAIL [7a]: deleting latest purchase should revert to 22 Rp/ml';
  end if;
  hpp_after_del := (public.hpp_calculate(p_latte, '2026-12-01')->>'unit_cost')::numeric;
  if hpp_after_del <> hpp_1 then
    raise exception 'FAIL [7b]: HPP should match prior latest purchase after deleting id_p3';
  end if;

  -- 8. Cross-workspace RLS isolation
  perform set_config('request.jwt.claim.sub', u_other::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', u_other::text, 'role', 'authenticated')::text, true);
  if (select count(*) from public.ingredient_purchases where workspace_id = ws_main) <> 0 then
    raise exception 'FAIL [8]: cross-workspace RLS leaked ingredient_purchases';
  end if;
end $test$;

select 'ALL INGREDIENT PURCHASES TESTS PASSED' as result;
rollback;

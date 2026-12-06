-- Confirmed receipt expenses share the active household scope and survive older clients.
create or replace function public.validate_receipt_budget_data(p_data jsonb) returns void
language plpgsql set search_path='' as $$
declare entry record; row_value jsonb; cents numeric;
begin
 if not (p_data ? 'receiptExpenses') then return; end if;
 if jsonb_typeof(p_data->'receiptExpenses') is distinct from 'object' then raise exception 'Invalid receipt expenses'; end if;
 for entry in select * from jsonb_each(p_data->'receiptExpenses') loop
  row_value:=entry.value;
  if jsonb_typeof(row_value) is distinct from 'object' or jsonb_typeof(row_value->'amountCents') is distinct from 'number'
    or coalesce(row_value->>'id','')<>entry.key or length(entry.key) not between 1 and 128
    or coalesce(row_value->>'week','') !~ '^\d{4}-\d{2}-\d{2}$'
    or jsonb_typeof(row_value->'source') is distinct from 'string' or length(row_value->>'source')>500
    then raise exception 'Invalid receipt expense'; end if;
  cents:=(row_value->>'amountCents')::numeric;
  if cents<>trunc(cents) or cents<=0 or cents>100000000 or extract(isodow from (row_value->>'week')::date)<>1 then raise exception 'Invalid receipt amount or week'; end if;
 end loop;
end $$;
revoke all on function public.validate_receipt_budget_data(jsonb) from public,anon,authenticated;
create or replace function public.check_receipt_budget_data() returns trigger language plpgsql security definer set search_path='' as $$
begin perform public.validate_receipt_budget_data(new.data); return new; end $$;
revoke all on function public.check_receipt_budget_data() from public,anon,authenticated;
create trigger user_receipt_budget_check before insert or update on public.user_preferences for each row execute function public.check_receipt_budget_data();
create trigger shared_receipt_budget_check before insert or update on public.household_state for each row execute function public.check_receipt_budget_data();
create or replace function public.save_household_state(p_household uuid,p_data jsonb,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare next_revision bigint; old_data jsonb; preserved jsonb; row_value jsonb;
begin
  perform 1 from public.households where id=p_household for update;
  if coalesce(public.household_role(p_household),'') not in ('admin','editor') then raise exception 'Editing role required' using errcode='42501'; end if;
  if p_data is null or jsonb_typeof(p_data)<>'object' then raise exception 'Invalid state'; end if;
  if exists(select 1 from jsonb_object_keys(p_data) as k where k not in (
    'pantry','preparedMeals','planBudget','planBudgetInitialized','budget','servings','preferences','survey',
    'weeklyExpenses','weeklyReviews','nextWeekHints','cookingHistory','cookedEntries',
    'householdDinerRules','recipeCostEstimates','budgetCostClass','usePlanningStock',
    'pantryShoppingItems','shoppingCategories','shoppingPackageSizes','shoppingTransfers',
    'recurringShoppingItems','recurringWeekLists','shoppingPurchaseLedger','receiptExpenses'
  )) then raise exception 'Private data cannot be shared'; end if;
  if p_data ? 'householdDinerRules' then
    if jsonb_typeof(p_data->'householdDinerRules') is distinct from 'object' then raise exception 'Invalid diner declarations'; end if;
    for row_value in select value from jsonb_each(p_data->'householdDinerRules') loop
      if jsonb_typeof(row_value) is distinct from 'object'
        or jsonb_typeof(row_value->'name') is distinct from 'string'
        or jsonb_typeof(row_value->'participates') is distinct from 'boolean'
        or jsonb_typeof(row_value->'confirmed') is distinct from 'boolean'
        or coalesce(row_value->>'diet','') not in ('Ohne Einschränkung','Vegetarisch','Vegan')
        or jsonb_typeof(row_value->'exclusions') is distinct from 'array'
      then raise exception 'Invalid diner declarations'; end if;
      if exists(select 1 from jsonb_array_elements(row_value->'exclusions') v where jsonb_typeof(v)<>'string') then raise exception 'Invalid diner exclusions'; end if;
    end loop;
  end if;
  if p_data ? 'recipeCostEstimates' then
    if jsonb_typeof(p_data->'recipeCostEstimates') is distinct from 'object' then raise exception 'Invalid cost estimates'; end if;
    for row_value in select value from jsonb_each(p_data->'recipeCostEstimates') loop
      if jsonb_typeof(row_value) is distinct from 'number' then raise exception 'Invalid cost estimates'; end if;
      if (row_value#>>'{}')::numeric < 0 then raise exception 'Invalid cost estimates'; end if;
    end loop;
  end if;
  if p_data ? 'budgetCostClass' and p_data->'budgetCostClass'<>'null'::jsonb and coalesce(p_data->>'budgetCostClass','') not in ('low','medium','high') then raise exception 'Invalid budget cost class'; end if;
  if p_data ? 'usePlanningStock' and jsonb_typeof(p_data->'usePlanningStock') is distinct from 'boolean' then raise exception 'Invalid stock preference'; end if;
  perform public.validate_everyday_shopping(p_data);
  select data into old_data from public.household_state where household_id=p_household and revision=p_revision;
  if not found then raise exception 'Household changed on another device' using errcode='40001'; end if;
  -- Older clients must not erase declarations they cannot display yet.
  select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into preserved from jsonb_each(old_data)
    where key in ('householdDinerRules','recipeCostEstimates','budgetCostClass','usePlanningStock',
    'pantryShoppingItems','shoppingCategories','shoppingPackageSizes','shoppingTransfers',
    'recurringShoppingItems','recurringWeekLists','shoppingPurchaseLedger','receiptExpenses');
  update public.household_state set data=preserved || p_data,revision=revision+1,updated_at=now()
    where household_id=p_household and revision=p_revision returning revision into next_revision;
  if not found then raise exception 'Household changed on another device' using errcode='40001'; end if;
  return next_revision;
end $$;

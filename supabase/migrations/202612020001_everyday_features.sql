begin;
-- Shared declarations are opt-in household data. Personal ratings, notes and
-- personal restrictions remain outside the accepted document keys.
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
    'recurringShoppingItems','recurringWeekLists','shoppingPurchaseLedger'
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
    'recurringShoppingItems','recurringWeekLists','shoppingPurchaseLedger');
  update public.household_state set data=preserved || p_data,revision=revision+1,updated_at=now()
    where household_id=p_household and revision=p_revision returning revision into next_revision;
  if not found then raise exception 'Household changed on another device' using errcode='40001'; end if;
  return next_revision;
end $$;
revoke all on function public.save_household_state(uuid,jsonb,bigint) from public,anon;
grant execute on function public.save_household_state(uuid,jsonb,bigint) to authenticated;

create function public.validate_everyday_shopping(p_data jsonb) returns void
language plpgsql set search_path='' as $$
declare row_value jsonb; list_value jsonb; key_name text;
begin
  if octet_length(p_data::text)>2000000 then raise exception 'Shopping document too large'; end if;
  foreach key_name in array array['shoppingCategories','shoppingPackageSizes','shoppingPurchaseLedger','recurringWeekLists'] loop
    if p_data ? key_name and jsonb_typeof(p_data->key_name) is distinct from 'object' then raise exception 'Invalid shopping map'; end if;
  end loop;
  foreach key_name in array array['pantryShoppingItems','shoppingTransfers','recurringShoppingItems'] loop
    if p_data ? key_name and jsonb_typeof(p_data->key_name) is distinct from 'array' then raise exception 'Invalid shopping list'; end if;
  end loop;
  for row_value in select value from jsonb_each(coalesce(p_data->'shoppingPackageSizes','{}')) loop
    if jsonb_typeof(row_value) is distinct from 'number' then raise exception 'Invalid package size'; end if;
    if (row_value#>>'{}')::numeric<=0 then raise exception 'Invalid package size'; end if;
  end loop;
  for row_value in select value from jsonb_each(coalesce(p_data->'shoppingPurchaseLedger','{}')) loop
    if jsonb_typeof(row_value) is distinct from 'number' then raise exception 'Invalid purchase ledger'; end if;
    if (row_value#>>'{}')::numeric<0 then raise exception 'Invalid purchase ledger'; end if;
  end loop;
  for list_value in select value from jsonb_each(coalesce(p_data->'recurringWeekLists','{}')) loop
    if jsonb_typeof(list_value) is distinct from 'array' then raise exception 'Invalid recurring week'; end if;
  end loop;
  for row_value in
    select value from jsonb_array_elements(coalesce(p_data->'recurringShoppingItems','[]'))
    union all select item.value from jsonb_each(coalesce(p_data->'recurringWeekLists','{}')) w cross join lateral jsonb_array_elements(w.value) item
  loop
    if jsonb_typeof(row_value) is distinct from 'object'
      or jsonb_typeof(row_value->'id') is distinct from 'string'
      or jsonb_typeof(row_value->'ingredientId') is distinct from 'string'
      or jsonb_typeof(row_value->'name') is distinct from 'string'
      or length(trim(row_value->>'name')) not between 1 and 200
      or jsonb_typeof(row_value->'quantity') is distinct from 'number'
      or jsonb_typeof(row_value->'enabled') is distinct from 'boolean'
      or jsonb_typeof(row_value->'skippedWeeks') is distinct from 'array'
      or coalesce(row_value->>'unit','') not in ('g','ml','Stück','Packung')
    then raise exception 'Invalid recurring article'; end if;
    if (row_value->>'quantity')::numeric<=0 then raise exception 'Invalid recurring amount'; end if;
    if exists(select 1 from jsonb_array_elements(row_value->'skippedWeeks') v where jsonb_typeof(v) is distinct from 'string') then raise exception 'Invalid skipped week'; end if;
  end loop;
end $$;
revoke all on function public.validate_everyday_shopping(jsonb) from public,anon,authenticated;

create or replace function public.save_user_preferences(p_data jsonb,p_revision bigint,p_user uuid) returns bigint
language plpgsql security definer set search_path='' as $$
declare next_revision bigint; old_data jsonb; preserved jsonb;
begin
  if auth.uid() is null or p_user is distinct from auth.uid() then raise exception 'Matching account required' using errcode='42501'; end if;
  if p_data is null or jsonb_typeof(p_data)<>'object' then raise exception 'Invalid preferences'; end if;
  perform public.validate_everyday_shopping(p_data);
  insert into public.user_preferences(user_id) values(auth.uid()) on conflict do nothing;
  select data into old_data from public.user_preferences where user_id=auth.uid() and revision=p_revision for update;
  if not found then raise exception 'Preferences changed on another device' using errcode='40001'; end if;
  select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into preserved from jsonb_each(old_data)
    where key in ('recurringShoppingItems','recurringWeekLists','shoppingPurchaseLedger');
  update public.user_preferences set data=preserved || p_data,revision=revision+1,updated_at=now()
    where user_id=auth.uid() and revision=p_revision returning revision into next_revision;
  return next_revision;
end $$;
revoke all on function public.save_user_preferences(jsonb,bigint,uuid) from public,anon;
grant execute on function public.save_user_preferences(jsonb,bigint,uuid) to authenticated;

create table public.household_recipe_wishes (
  household_id uuid not null references public.households(id) on delete cascade,
  week_start date not null check(extract(isodow from week_start)=1),
  recipe_id text not null references public.recipes(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(household_id,week_start,recipe_id)
);
create table public.household_recipe_votes (
  household_id uuid not null,
  week_start date not null,
  recipe_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key(household_id,week_start,recipe_id,user_id),
  foreign key(household_id,week_start,recipe_id) references public.household_recipe_wishes on delete cascade
);
alter table public.household_recipe_wishes enable row level security;
alter table public.household_recipe_votes enable row level security;
create policy member_wishes on public.household_recipe_wishes for select to authenticated using(public.household_role(household_id) is not null);
create policy author_removes_wish on public.household_recipe_wishes for delete to authenticated using(
  public.household_role(household_id) is not null and (created_by=auth.uid() or public.household_role(household_id)='admin'));
create policy member_votes on public.household_recipe_votes for select to authenticated using(public.household_role(household_id) is not null);
create policy own_vote_insert on public.household_recipe_votes for insert to authenticated with check(user_id=auth.uid() and public.household_role(household_id) is not null);
create policy own_vote_delete on public.household_recipe_votes for delete to authenticated using(user_id=auth.uid() and public.household_role(household_id) is not null);
revoke all on public.household_recipe_wishes,public.household_recipe_votes from public,anon,authenticated;
grant select,delete on public.household_recipe_wishes to authenticated;
grant select,insert,delete on public.household_recipe_votes to authenticated;

create function public.suggest_household_recipe(p_household uuid,p_week date,p_recipe text) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.households where id=p_household for update;
  if auth.uid() is null or public.household_role(p_household) is null then raise exception 'Household member required' using errcode='42501'; end if;
  if not exists(select 1 from public.recipes where id=p_recipe and is_published) then raise exception 'Published recipe required' using errcode='42501'; end if;
  if (select count(*) from public.household_recipe_wishes where household_id=p_household and week_start=p_week)>=100
    and not exists(select 1 from public.household_recipe_wishes where household_id=p_household and week_start=p_week and recipe_id=p_recipe)
    then raise exception 'Too many wishes'; end if;
  insert into public.household_recipe_wishes(household_id,week_start,recipe_id,created_by) values(p_household,p_week,p_recipe,auth.uid()) on conflict do nothing;
  insert into public.household_recipe_votes(household_id,week_start,recipe_id,user_id) values(p_household,p_week,p_recipe,auth.uid()) on conflict do nothing;
end $$;
revoke all on function public.suggest_household_recipe(uuid,date,text) from public,anon;
grant execute on function public.suggest_household_recipe(uuid,date,text) to authenticated;
-- Export only the current person's contributions, never other members' votes.
create or replace function public.export_my_account_data() returns jsonb
language plpgsql security definer set search_path='' as $$
declare account_id uuid:=auth.uid(); result jsonb;
begin
  if account_id is null then raise exception 'Account required' using errcode='42501'; end if;
  select jsonb_build_object(
    'format','mise-account-export','version',2,'exported_at',now(),'scope','personal',
    'profile',jsonb_build_object('user_id',u.id,'email',u.email,
      'first_name',coalesce(u.raw_user_meta_data->>'first_name',c.first_name),
      'last_name',coalesce(u.raw_user_meta_data->>'last_name',c.last_name),'customer_number',c.customer_number),
    'preferences',coalesce((select p.data from public.user_preferences p where p.user_id=account_id),'{}'::jsonb),
    'week_plans',coalesce((select jsonb_agg(jsonb_build_object('week_start',w.week_start,'meals',w.meals,'checked',w.checked,'revision',w.revision) order by w.week_start) from public.user_week_plans w where w.user_id=account_id),'[]'::jsonb),
    'household_memberships',coalesce((select jsonb_agg(jsonb_build_object('household_id',h.id,'name',h.name,'role',m.role) order by h.id) from public.household_members m join public.households h on h.id=m.household_id where m.user_id=account_id),'[]'::jsonb),
    'recipe_wishes',coalesce((select jsonb_agg(jsonb_build_object('household_id',w.household_id,'week_start',w.week_start,'recipe_id',w.recipe_id)) from public.household_recipe_wishes w where w.created_by=account_id),'[]'::jsonb),
    'recipe_votes',coalesce((select jsonb_agg(jsonb_build_object('household_id',v.household_id,'week_start',v.week_start,'recipe_id',v.recipe_id)) from public.household_recipe_votes v where v.user_id=account_id),'[]'::jsonb)
  ) into result from auth.users u left join public.customer_profiles c on c.user_id=u.id where u.id=account_id;
  return result;
end $$;
revoke all on function public.export_my_account_data() from public,anon;
grant execute on function public.export_my_account_data() to authenticated;
notify pgrst, 'reload schema';
commit;



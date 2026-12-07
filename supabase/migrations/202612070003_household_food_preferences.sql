begin;
set local lock_timeout='10s';
alter table public.recipes add column if not exists meal_types text[],
  add column if not exists adaptation_rules jsonb not null default '[]'::jsonb;
do $$ begin
  if not exists(select 1 from pg_constraint where conrelid='public.recipes'::regclass and conname='recipes_meal_types_valid') then
    alter table public.recipes add constraint recipes_meal_types_valid check(meal_types is null or
      (cardinality(meal_types)>0 and meal_types <@ array['breakfast','lunch','dinner','snack','dessert']::text[] and array_position(meal_types,null) is null));
  end if;
  if not exists(select 1 from pg_constraint where conrelid='public.recipes'::regclass and conname='recipes_adaptation_rules_array') then
    alter table public.recipes add constraint recipes_adaptation_rules_array check(jsonb_typeof(adaptation_rules)='array');
  end if;
end $$;

create or replace function public.validate_household_food_profile(p_profile jsonb) returns void
language plpgsql set search_path='' as $$
declare key text; values_array jsonb;
begin
  if jsonb_typeof(p_profile) is distinct from 'object'
    or jsonb_typeof(p_profile->'name') is distinct from 'string'
    or length(btrim(p_profile->>'name')) not between 1 and 120
    or jsonb_typeof(p_profile->'participates') is distinct from 'boolean'
    or jsonb_typeof(p_profile->'confirmed') is distinct from 'boolean'
    or coalesce(p_profile->>'diet','') not in ('Ohne Einschränkung','Vegetarisch','Vegan')
    then raise exception 'Invalid shared diner profile'; end if;
  foreach key in array array['exclusions','dislikes','likes'] loop
    values_array:=coalesce(p_profile->key,'[]'::jsonb);
    if jsonb_typeof(values_array) is distinct from 'array' then raise exception 'Invalid food preferences'; end if;
    if jsonb_array_length(values_array)>30 or exists(select 1 from jsonb_array_elements(values_array) v
      where jsonb_typeof(v)<>'string' or length(btrim(v#>>'{}')) not between 1 and 80) then
      raise exception 'Invalid food preference entries'; end if;
  end loop;
  if jsonb_typeof(p_profile->'exclusions') is distinct from 'array' then raise exception 'Missing fixed exclusions'; end if;
end $$;
revoke all on function public.validate_household_food_profile(jsonb) from public,anon,authenticated;

create or replace function public.validate_household_meal_settings(p_settings jsonb) returns void
language plpgsql set search_path='' as $$
declare entry record;
begin
  if jsonb_typeof(p_settings) is distinct from 'object'
    or coalesce(p_settings->>'mode','') not in ('together','adapt','twoMeals')
    or jsonb_typeof(p_settings->'day_diners') is distinct from 'object' then
    raise exception 'Invalid household meal settings'; end if;
  if (select count(*) from jsonb_object_keys(p_settings->'day_diners'))>3660 then raise exception 'Too many meal dates'; end if;
  for entry in select key,value from jsonb_each(p_settings->'day_diners') loop
    if entry.key !~ '^\d{4}-\d{2}-\d{2}$' then raise exception 'Invalid meal date'; end if;
    perform entry.key::date;
    if jsonb_typeof(entry.value)<>'array' then raise exception 'Invalid daily diners'; end if;
    if jsonb_array_length(entry.value)>30 or exists(select 1 from jsonb_array_elements(entry.value) v
      where jsonb_typeof(v)<>'string' or length(v#>>'{}') not between 1 and 120)
      or (select count(distinct value) from jsonb_array_elements(entry.value))<>jsonb_array_length(entry.value) then
      raise exception 'Invalid daily diners'; end if;
  end loop;
end $$;
revoke all on function public.validate_household_meal_settings(jsonb) from public,anon,authenticated;

-- Preserve the installed shopping, receipt, rights and revision checks.
do $$ begin
  if to_regprocedure('public.save_household_state_without_food_preferences(uuid,jsonb,bigint)') is null then
    alter function public.save_household_state(uuid,jsonb,bigint) rename to save_household_state_without_food_preferences;
  end if;
end $$;
revoke all on function public.save_household_state_without_food_preferences(uuid,jsonb,bigint) from public,anon,authenticated;
create or replace function public.save_household_state(p_household uuid,p_data jsonb,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare old_data jsonb; pending jsonb; settings jsonb; profiles jsonb; entry record; profile jsonb; next_revision bigint;
begin
  perform 1 from public.households where id=p_household for update;
  if coalesce(public.household_role(p_household),'') not in ('admin','editor') then raise exception 'Editing role required' using errcode='42501'; end if;
  if jsonb_typeof(p_data) is distinct from 'object' then raise exception 'Invalid shared data'; end if;
  select data into old_data from public.household_state where household_id=p_household and revision=p_revision for update;
  if not found then raise exception 'Household changed on another device' using errcode='40001'; end if;
  settings:=case when p_data ? 'householdMealSettings' then p_data->'householdMealSettings'
    else coalesce(old_data->'householdMealSettings','{"mode":"adapt","day_diners":{}}'::jsonb) end;
  perform public.validate_household_meal_settings(settings);
  pending:=p_data-'householdMealSettings';
  if p_data ? 'householdDinerRules' then
    profiles:=p_data->'householdDinerRules';
    if jsonb_typeof(profiles) is distinct from 'object' then raise exception 'Invalid shared diner profiles'; end if;
    if (select count(*) from jsonb_object_keys(profiles))>30 then raise exception 'Too many diner profiles'; end if;
    for entry in select key,value from jsonb_each(profiles) loop
      profile:=entry.value;
      if jsonb_typeof(profile) is distinct from 'object' then raise exception 'Invalid shared diner profile'; end if;
      -- Old clients know fixed rules but must not erase newly shared tastes.
      if not (profile ? 'dislikes') then profile:=profile||jsonb_build_object('dislikes',coalesce(old_data->'householdDinerRules'->entry.key->'dislikes','[]'::jsonb)); end if;
      if not (profile ? 'likes') then profile:=profile||jsonb_build_object('likes',coalesce(old_data->'householdDinerRules'->entry.key->'likes','[]'::jsonb)); end if;
      perform public.validate_household_food_profile(profile);
      profiles:=jsonb_set(profiles,array[entry.key],profile);
    end loop;
    pending:=jsonb_set(pending,'{householdDinerRules}',profiles);
  end if;
  next_revision:=public.save_household_state_without_food_preferences(p_household,pending,p_revision);
  update public.household_state set data=jsonb_set(data,'{householdMealSettings}',settings) where household_id=p_household and revision=next_revision;
  return next_revision;
end $$;
revoke all on function public.save_household_state(uuid,jsonb,bigint) from public,anon;
grant execute on function public.save_household_state(uuid,jsonb,bigint) to authenticated;

-- A viewer may edit their own explicitly shared profile, never anyone else's
-- declaration, common settings, plan or shopping data. Account ID is not input.
create or replace function public.save_my_household_diner_profile(p_household uuid,p_profile jsonb,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare next_revision bigint; old_data jsonb; profiles jsonb;
begin
  perform 1 from public.households where id=p_household for update;
  if auth.uid() is null or public.household_role(p_household) is null then raise exception 'Membership required' using errcode='42501'; end if;
  perform public.validate_household_food_profile(p_profile);
  if exists(select 1 from jsonb_object_keys(p_profile) k where k not in ('name','participates','confirmed','diet','exclusions','dislikes','likes')) then raise exception 'Invalid own profile fields'; end if;
  select data into old_data from public.household_state where household_id=p_household and revision=p_revision for update;
  if not found then raise exception 'Household changed on another device' using errcode='40001'; end if;
  profiles:=coalesce(old_data->'householdDinerRules','{}'::jsonb)||jsonb_build_object(auth.uid()::text,p_profile);
  update public.household_state set data=jsonb_set(data,'{householdDinerRules}',profiles),revision=revision+1,updated_at=now()
    where household_id=p_household and revision=p_revision returning revision into next_revision;
  return next_revision;
end $$;
revoke all on function public.save_my_household_diner_profile(uuid,jsonb,bigint) from public,anon;
grant execute on function public.save_my_household_diner_profile(uuid,jsonb,bigint) to authenticated;

do $$ begin
  if to_regprocedure('public.admin_save_recipe_without_meal_types(jsonb)') is null then
    alter function public.admin_save_recipe(jsonb) rename to admin_save_recipe_without_meal_types;
  end if;
end $$;
revoke all on function public.admin_save_recipe_without_meal_types(jsonb) from public,anon,authenticated;
create or replace function public.admin_save_recipe(p_recipe jsonb) returns text
language plpgsql security definer set search_path='' as $$
declare rid text; slots text[];
begin
  if not public.is_recipe_admin() then raise exception 'Admin access required' using errcode='42501'; end if;
  if p_recipe ? 'meal_types' then
    if jsonb_typeof(p_recipe->'meal_types') is distinct from 'array' then raise exception 'Meal types required'; end if;
    if jsonb_array_length(p_recipe->'meal_types') not between 1 and 5 or exists(select 1 from jsonb_array_elements(p_recipe->'meal_types') v
      where jsonb_typeof(v)<>'string' or (v#>>'{}') not in ('breakfast','lunch','dinner','snack','dessert')) then raise exception 'Invalid meal types'; end if;
    select array_agg(value order by value) into slots from jsonb_array_elements_text(p_recipe->'meal_types');
  end if;
  rid:=public.admin_save_recipe_without_meal_types(p_recipe);
  if p_recipe ? 'meal_types' then update public.recipes set meal_types=slots where id=rid; end if;
  return rid;
end $$;
revoke all on function public.admin_save_recipe(jsonb) from public,anon;
grant execute on function public.admin_save_recipe(jsonb) to authenticated;
comment on column public.recipes.meal_types is 'Explicit meal occasions. Automatic evening plans require dinner. Null is unreviewed.';
comment on column public.recipes.adaptation_rules is 'Reviewed food-specific adaptations, bound to exact ingredient and instruction signatures. Never a waiver of fixed dietary exclusions.';
notify pgrst,'reload schema';
commit;

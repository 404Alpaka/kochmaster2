-- Editorial recipe completion, 2026-12-07. Images must be uploaded first.
-- Historical plan/menu snapshots are deliberately not rewritten.
begin;
set local lock_timeout = '10s';
lock table public.recipes, public.ingredients, public.recipe_ingredients in share row exclusive mode;

alter table public.recipes
  add column if not exists calories_kcal_per_serving numeric,
  add column if not exists protein_g_per_serving numeric,
  add column if not exists carbs_g_per_serving numeric,
  add column if not exists fat_g_per_serving numeric,
  add column if not exists nutrition_is_estimated boolean not null default true;

create table if not exists public.recipe_editorial_backups (
  batch text not null,
  recipe_id text not null,
  recipe_row jsonb not null,
  ingredient_rows jsonb not null,
  saved_at timestamptz not null default now(),
  primary key(batch,recipe_id)
);
alter table public.recipe_editorial_backups enable row level security;
revoke all on public.recipe_editorial_backups from public,anon,authenticated;

do $editorial$
declare
  pack jsonb := $editorial_data$/* EDITORIAL_DATA */$editorial_data$::jsonb;
  entry jsonb; recipe jsonb; item jsonb; previous jsonb; current_ingredients jsonb;
  key text; ingredient_key text; updated_count integer := 0;
begin
  for entry in select value from jsonb_array_elements(pack->'recipes') loop
    recipe := entry->'recipe'; key := recipe->>'id';
    -- A committed batch is never applied a second time, including after a later
    -- human edit. Backups preserve the exact pre-edit recipe and ingredient rows.
    if exists(select 1 from public.recipe_editorial_backups
      where batch='20261207-complete' and recipe_id=key) then continue; end if;
    select to_jsonb(r) into previous from public.recipes r where id=key;
    select coalesce(jsonb_agg(jsonb_build_object('ingredient_id',ri.ingredient_id,
      'name',i.name,'quantity',ri.quantity,'unit',ri.unit,'step_key',ri.step_key)
      order by ri.ingredient_id collate "C",ri.unit collate "C"),'[]'::jsonb)
      into current_ingredients from public.recipe_ingredients ri
      join public.ingredients i on i.id=ri.ingredient_id where ri.recipe_id=key;
    if (previous-'created_at'-'deleted_at') is distinct from
        ((entry->'expected_row')-'created_at'-'deleted_at')
      or (previous->>'created_at')::timestamptz is distinct from
        (entry->'expected_row'->>'created_at')::timestamptz
      or previous->>'deleted_at' is not null
      or current_ingredients is distinct from entry->'expected_ingredients' then
      raise exception 'Recipe changed since review: % (%)', key, recipe->>'name';
    end if;
    insert into public.recipe_editorial_backups(batch,recipe_id,recipe_row,ingredient_rows)
      select '20261207-complete',key,previous,
        coalesce((select jsonb_agg(to_jsonb(ri)) from public.recipe_ingredients ri where ri.recipe_id=key),'[]'::jsonb);
    delete from public.recipe_ingredients where recipe_id=key;
    for item in select value from jsonb_array_elements(recipe->'ingredients') loop
      ingredient_key := item->>'ingredient_id';
      if exists(select 1 from public.ingredients where id=ingredient_key and name<>item->>'name') then
        raise exception 'Ingredient ID changed meaning: %',ingredient_key;
      end if;
      insert into public.ingredients(id,name) values(ingredient_key,item->>'name') on conflict(id) do nothing;
      insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit,step_key)
        values(key,ingredient_key,(item->>'quantity')::numeric,item->>'unit',item->>'step_key');
    end loop;
    update public.recipes set
      name=recipe->>'name',prep_minutes=(recipe->>'minutes')::integer,
      servings=(recipe->>'servings')::integer,
      steps=array(select jsonb_array_elements_text(recipe->'steps')),
      image_url=recipe->>'image_url',
      categories=array(select jsonb_array_elements_text(recipe->'categories')),
      verified_allergens=array(select jsonb_array_elements_text(recipe->'verified_allergens')),
      verified_diets=array(select jsonb_array_elements_text(recipe->'verified_diets')),
      primary_side=recipe->>'primary_side',dish_type=recipe->>'dish_type',
      main_ingredient=recipe->>'main_ingredient',active_minutes=(recipe->>'active_minutes')::integer,
      preparation_method=recipe->>'preparation_method',flavors=array(select jsonb_array_elements_text(recipe->'flavors')),
      cost_class=recipe->>'cost_class',
      calories_kcal_per_serving=(recipe->>'calories_kcal_per_serving')::numeric,
      protein_g_per_serving=(recipe->>'protein_g_per_serving')::numeric,
      carbs_g_per_serving=(recipe->>'carbs_g_per_serving')::numeric,
      fat_g_per_serving=(recipe->>'fat_g_per_serving')::numeric,
      nutrition_is_estimated=true
    where id=key;
    updated_count := updated_count+1;
  end loop;
  for item in select value from jsonb_array_elements(pack->'remove') loop
    key := item->>'id';
    if exists(select 1 from public.recipe_editorial_backups
      where batch='20261207-remove-test' and recipe_id=key) then continue; end if;
    select to_jsonb(r) into previous from public.recipes r
      where id=key and name=item->>'expected_name' and deleted_at is null;
    if previous is null then raise exception 'Test recipe changed before removal: %',key; end if;
    insert into public.recipe_editorial_backups(batch,recipe_id,recipe_row,ingredient_rows)
      select '20261207-remove-test',key,previous,
        coalesce((select jsonb_agg(to_jsonb(ri)) from public.recipe_ingredients ri where ri.recipe_id=key),'[]'::jsonb);
    update public.recipes set deleted_at=now() where id=key;
  end loop;
  raise notice 'Updated % recipes; the requested test entry is in the recoverable bin.',updated_count;
end $editorial$;

-- Later catalog edits must not keep nutrient values for a different recipe.
do $nutrition_wrapper$
begin
  if to_regprocedure('public.admin_save_recipe_without_nutrition(jsonb)') is null then
    alter function public.admin_save_recipe(jsonb) rename to admin_save_recipe_without_nutrition;
  end if;
end $nutrition_wrapper$;
revoke all on function public.admin_save_recipe_without_nutrition(jsonb) from public,anon,authenticated;
create or replace function public.admin_save_recipe(p_recipe jsonb) returns text
language plpgsql security definer set search_path='' as $$
declare rid text; before_food jsonb; after_food jsonb;
begin
  if not public.is_recipe_admin() then raise exception 'Admin access required' using errcode='42501'; end if;
  select jsonb_build_object('servings',r.servings,'steps',r.steps,'ingredients',
    (select jsonb_agg(jsonb_build_array(ri.ingredient_id,ri.quantity,ri.unit) order by ri.ingredient_id,ri.unit)
      from public.recipe_ingredients ri where ri.recipe_id=r.id))
    into before_food from public.recipes r where id=p_recipe->>'id';
  rid := public.admin_save_recipe_without_nutrition(p_recipe);
  select jsonb_build_object('servings',r.servings,'steps',r.steps,'ingredients',
    (select jsonb_agg(jsonb_build_array(ri.ingredient_id,ri.quantity,ri.unit) order by ri.ingredient_id,ri.unit)
      from public.recipe_ingredients ri where ri.recipe_id=r.id))
    into after_food from public.recipes r where id=rid;
  if before_food is distinct from after_food then
    update public.recipes set calories_kcal_per_serving=null,protein_g_per_serving=null,
      carbs_g_per_serving=null,fat_g_per_serving=null,nutrition_is_estimated=true where id=rid;
  end if;
  return rid;
end $$;
revoke all on function public.admin_save_recipe(jsonb) from public,anon;
grant execute on function public.admin_save_recipe(jsonb) to authenticated;

select count(*) as published_recipes,
  count(*) filter(where image_url is not null) as with_images,
  count(*) filter(where active_minutes is not null and cost_class is not null) as with_time_and_cost,
  count(*) filter(where verified_allergens is not null and verified_diets is not null) as reviewed,
  count(*) filter(where calories_kcal_per_serving is not null and protein_g_per_serving is not null
    and carbs_g_per_serving is not null and fat_g_per_serving is not null) as with_nutrition
from public.recipes where is_published and deleted_at is null;
notify pgrst,'reload schema';
commit;

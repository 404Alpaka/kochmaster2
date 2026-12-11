-- Original Zutio recipes, only new catalog rows. Never replaces existing recipes,
-- images, user data, plan snapshots, permissions, triggers or functions.
begin;
set local lock_timeout = '10s';
select pg_advisory_xact_lock(hashtext('zutio-recipe-expansion-20261207'));

do $zutio_import$
declare
  pack jsonb := $zutio_payload$/* ZUTIO_DATA */$zutio_payload$::jsonb;
  recipe jsonb;
  item jsonb;
  identity jsonb;
  existing_name text;
  recipe_id text;
begin
  if jsonb_array_length(pack->'recipes') <> 120 then
    raise exception 'Expected exactly 120 new recipes';
  end if;
  for recipe in select value from jsonb_array_elements(pack->'recipes') loop
    recipe_id := recipe->>'id';
    -- Stable IDs make repeat execution a no-op, including after editorial changes,
    -- unpublishing or moving an imported recipe to the recoverable bin.
    if exists(select 1 from public.recipes where id=recipe_id) then continue; end if;
    if exists(select 1 from public.recipes where lower(btrim(name))=lower(btrim(recipe->>'name'))) then
      raise exception 'Recipe already exists under another ID: %', recipe->>'name';
    end if;
    for item in select value from jsonb_array_elements(recipe->'ingredients') loop
      select name into existing_name from public.ingredients where id=item->>'ingredient_id';
      if found and existing_name is distinct from item->>'name' then
        raise exception 'Ingredient changed since review: %', item->>'ingredient_id';
      end if;
      insert into public.ingredients(id,name) values(item->>'ingredient_id', item->>'name') on conflict(id) do nothing;
    end loop;
    insert into public.recipes(
      id,name,prep_minutes,servings,steps,is_published,image_url,description,source_metadata,
      primary_side,dish_type,main_ingredient,active_minutes,preparation_method,flavors,cost_class,
      verified_allergens,verified_diets,categories,meal_types,adaptation_rules,
      calories_kcal_per_serving,protein_g_per_serving,carbs_g_per_serving,fat_g_per_serving,nutrition_is_estimated)
    values(
      recipe_id,recipe->>'name',(recipe->>'prep_minutes')::int,(recipe->>'servings')::int,
      array(select jsonb_array_elements_text(recipe->'steps')),true,recipe->>'image_url',recipe->>'description',recipe->'source_metadata',
      recipe->>'primary_side',recipe->>'dish_type',recipe->>'main_ingredient',(recipe->>'active_minutes')::int,
      recipe->>'preparation_method',array(select jsonb_array_elements_text(recipe->'flavors')),recipe->>'cost_class',
      array(select jsonb_array_elements_text(recipe->'verified_allergens')),array(select jsonb_array_elements_text(recipe->'verified_diets')),
      array(select jsonb_array_elements_text(recipe->'categories')),array(select jsonb_array_elements_text(recipe->'meal_types')),
      recipe->'adaptation_rules',(recipe->>'calories_kcal_per_serving')::numeric,(recipe->>'protein_g_per_serving')::numeric,
      (recipe->>'carbs_g_per_serving')::numeric,(recipe->>'fat_g_per_serving')::numeric,true);
    for item in select value from jsonb_array_elements(recipe->'ingredients') loop
      insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit,step_key)
      values(recipe_id,item->>'ingredient_id',(item->>'quantity')::numeric,item->>'unit',item->>'step_key');
    end loop;
  end loop;
end
$zutio_import$;
commit;

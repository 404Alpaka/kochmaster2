-- Original quick recipes and ingredient-based review, 2026-12-05.
-- Does not rewrite existing recipes, plans, photos or declarations.
-- Repeatable: only newly inserted recipe IDs receive ingredient rows.
begin;
do $catalog$
declare
  pack jsonb := $catalog_data$/* CATALOG_DATA */$catalog_data$::jsonb;
  recipe jsonb; item jsonb; reviewed jsonb; ingredient_key text; inserted_key text;
  recipe_key text; current_ingredients jsonb;
begin
  -- Keep concurrent admin edits and ingredient name lookup consistent.
  lock table public.recipes, public.ingredients, public.recipe_ingredients
    in share row exclusive mode;
  for recipe in select value from jsonb_array_elements(pack->'recipes') loop
    recipe_key := recipe->>'id';
    if exists(select 1 from public.recipes where id=recipe_key) then continue; end if;
    insert into public.recipes(id,name,prep_minutes,servings,steps,is_published,
      verified_allergens,verified_diets,categories,primary_side,dish_type,
      main_ingredient,preparation_method)
    values(recipe_key,recipe->>'name',(recipe->>'minutes')::integer,
      (recipe->>'servings')::integer,array(select jsonb_array_elements_text(recipe->'steps')),true,
      array(select jsonb_array_elements_text(recipe->'verified_allergens')),
      array(select jsonb_array_elements_text(recipe->'verified_diets')),
      array(select jsonb_array_elements_text(recipe->'categories')),
      recipe->>'primary_side',recipe->>'dish_type',recipe->>'main_ingredient',
      recipe->>'preparation_method')
    returning id into inserted_key;
    for item in select value from jsonb_array_elements(recipe->'ingredients') loop
      ingredient_key := null;
      -- A preferred ID changing its meaning invalidates this editorial review.
      if exists(select 1 from public.ingredients where id=item->>'ingredient_id'
        and name<>item->>'name') then
        raise exception 'Reviewed ingredient name changed: %', item->>'ingredient_id';
      end if;
      select id into ingredient_key from public.ingredients
        where lower(btrim(name))=lower(btrim(item->>'name'))
        order by (id=item->>'ingredient_id') desc, id collate "C" limit 1;
      if ingredient_key is null then
        ingredient_key := item->>'ingredient_id';
        insert into public.ingredients(id,name) values(ingredient_key,item->>'name');
      end if;
      insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit,step_key)
        values(inserted_key,ingredient_key,(item->>'quantity')::numeric,
          item->>'unit',item->>'step_key');
    end loop;
  end loop;

  for reviewed in select value from jsonb_array_elements(pack->'reviewed_existing') loop
    recipe_key := reviewed->>'id';
    select jsonb_agg(jsonb_build_object('ingredient_id',ri.ingredient_id,
      'name',i.name,'quantity',ri.quantity,'unit',ri.unit) order by ri.ingredient_id collate "C",ri.unit collate "C")
      into current_ingredients from public.recipe_ingredients ri
      join public.ingredients i on i.id=ri.ingredient_id where ri.recipe_id=recipe_key;
    if current_ingredients is distinct from reviewed->'ingredients' then continue; end if;
    update public.recipes set
      verified_allergens=coalesce(verified_allergens,
        array(select jsonb_array_elements_text(reviewed->'verified_allergens'))),
      verified_diets=coalesce(verified_diets,
        array(select jsonb_array_elements_text(reviewed->'verified_diets')))
    where id=recipe_key and is_published and deleted_at is null
      and name=reviewed->>'name' and prep_minutes=(reviewed->>'minutes')::integer
      and servings=(reviewed->>'servings')::integer
      and steps=array(select jsonb_array_elements_text(reviewed->'steps'))
      and (verified_allergens is null or verified_diets is null);
  end loop;
end $catalog$;
select count(*) filter(where id like 'km-quick-%') as quick_swap_recipes,
  count(*) filter(where verified_diets is not null and verified_allergens is not null) as reviewed_recipes
from public.recipes where is_published and deleted_at is null;
commit;

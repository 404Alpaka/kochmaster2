begin;
set local lock_timeout='10s';
lock table public.recipes,public.recipe_ingredients,public.ingredients in share row exclusive mode;
do $features$
declare pack jsonb:=$recipe_feature_data$__RECIPE_FEATURE_DATA__$recipe_feature_data$;
  entry jsonb; current_row public.recipes%rowtype; actual_food jsonb;
begin
  for entry in select value from jsonb_array_elements(pack->'recipes') loop
    select * into current_row from public.recipes where id=entry->>'id';
    if not found then continue; end if;
    if current_row.meal_types is not null then continue; end if;
    if current_row.name<>entry->>'name' then raise exception 'Recipe renamed since meal classification: %',current_row.id; end if;
    select jsonb_build_object('servings',current_row.servings,'steps',current_row.steps,
      'minutes',current_row.prep_minutes,'active_minutes',current_row.active_minutes,
      'ingredients',(select jsonb_agg(jsonb_build_object('ingredient_id',ri.ingredient_id,'name',i.name,
        'quantity',ri.quantity,'unit',ri.unit,'step_key',ri.step_key) order by ri.step_key collate "C")
        from public.recipe_ingredients ri join public.ingredients i on i.id=ri.ingredient_id where ri.recipe_id=current_row.id)) into actual_food;
    if actual_food is distinct from entry->'expected_food' then raise exception 'Recipe food changed since review: %',current_row.id; end if;
    update public.recipes set meal_types=array(select jsonb_array_elements_text(entry->'meal_types')),
      adaptation_rules=case when adaptation_rules='[]'::jsonb then entry->'adaptation_rules' else adaptation_rules end
      where id=current_row.id;
  end loop;
end $features$;
notify pgrst,'reload schema';
commit;
select count(*) as published_recipes,
  count(*) filter(where meal_types is not null) as classified,
  count(*) filter(where 'dinner'=any(meal_types)) as dinner_recipes,
  sum(jsonb_array_length(adaptation_rules)) as reviewed_adaptations
from public.recipes where is_published and deleted_at is null;

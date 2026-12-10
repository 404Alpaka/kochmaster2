-- Individual decisions only. Recipe contents, amounts and unknown flags stay unchanged.
begin;
set local lock_timeout = '10s';
select pg_advisory_xact_lock(hashtext('quick-restriction-review-20261211'));
do $review$
declare
  pack jsonb := $review_payload$/* REVIEW_DATA */$review_payload$::jsonb;
  entry jsonb;
  current_basis jsonb;
  current_allergens text[];
  current_diets text[];
  wanted_allergens text[];
  wanted_diets text[];
  metadata jsonb;
begin
  if jsonb_array_length(pack->'reviews') <> 20 then raise exception 'Expected exactly 20 individual reviews'; end if;
  for entry in select value from jsonb_array_elements(pack->'reviews') loop
    select jsonb_build_object('id',r.id,'name',r.name,'prep_minutes',r.prep_minutes,
        'servings',r.servings,'steps',to_jsonb(r.steps),'ingredients',(
          select jsonb_agg(jsonb_build_object('ingredient_id',ri.ingredient_id,'name',i.name,
            'quantity',ri.quantity,'unit',ri.unit,'step_key',ri.step_key) order by ri.ingredient_id,ri.unit)
          from public.recipe_ingredients ri join public.ingredients i on i.id=ri.ingredient_id where ri.recipe_id=r.id)),
        r.verified_allergens,r.verified_diets,r.source_metadata
      into current_basis,current_allergens,current_diets,metadata
      from public.recipes r where r.id=entry->'expected'->>'id' and r.is_published and r.deleted_at is null for update;
    if not found or current_basis is distinct from entry->'expected' then
      raise exception 'Reviewed recipe changed: %',entry->'expected'->>'name';
    end if;
    wanted_allergens := case when jsonb_typeof(entry->'verified_allergens')='array'
      then array(select jsonb_array_elements_text(entry->'verified_allergens')) else null end;
    wanted_diets := case when jsonb_typeof(entry->'verified_diets')='array'
      then array(select jsonb_array_elements_text(entry->'verified_diets')) else null end;
    if (current_allergens is not null and current_allergens is distinct from wanted_allergens)
      or (current_diets is not null and current_diets is distinct from wanted_diets) then
      raise exception 'Restriction flags changed since review: %',entry->'expected'->>'name';
    end if;
    if metadata->'restriction_review_20261211'=entry->'assessment'
      and current_allergens is not distinct from wanted_allergens
      and current_diets is not distinct from wanted_diets then continue; end if;
    update public.recipes set
      verified_allergens=coalesce(wanted_allergens,verified_allergens),
      verified_diets=coalesce(wanted_diets,verified_diets),
      source_metadata=coalesce(source_metadata,'{}'::jsonb)||jsonb_build_object('restriction_review_20261211',entry->'assessment')
      where id=entry->'expected'->>'id';
  end loop;
end $review$;
commit;
select count(*) as individually_reviewed,
  count(verified_allergens) as complete_allergen_profiles,
  count(verified_diets) as complete_diet_profiles
from public.recipes where source_metadata->'restriction_review_20261211'->>'version'='quick-restriction-review-20261211';

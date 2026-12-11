-- Restore the missing shopping validator without replacing current save functions.
-- Existing preferences, household data, rights and revisions remain intact.
begin;
create or replace function public.validate_everyday_shopping(p_data jsonb) returns void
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

notify pgrst, 'reload schema';
commit;


begin;
do $$
declare owner_id uuid:=gen_random_uuid(); viewer_id uuid:=gen_random_uuid(); outsider_id uuid:=gen_random_uuid(); hid uuid; rev bigint; data jsonb; blocked boolean;
begin
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
    (owner_id,'owner-'||owner_id||'@example.com',now(),'{"first_name":"Owner","last_name":"Test"}'),
    (viewer_id,'viewer-'||viewer_id||'@example.com',now(),'{"first_name":"Viewer","last_name":"Test"}'),
    (outsider_id,'out-'||outsider_id||'@example.com',now(),'{"first_name":"Other","last_name":"Test"}');
  insert into public.recipes(id,name,prep_minutes,servings,steps,is_published) values('everyday-recipe','Pasta',20,2,array['Kochen'],true),('private-draft','Draft',20,2,array['Kochen'],false);
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  execute 'set local role authenticated';
  hid:=public.create_household('Everyday test');
  rev:=public.save_household_state(hid,'{"pantryShoppingItems":[],"shoppingCategories":{},"shoppingPackageSizes":{"rice|g":500},"shoppingTransfers":[],"recurringShoppingItems":[{"id":"milk","ingredientId":"milk","name":"Milch","quantity":1000,"unit":"ml","enabled":true,"skippedWeeks":[]}],"recurringWeekLists":{},"shoppingPurchaseLedger":{"2026-11-30:rice|g":500}}',0);
  rev:=public.save_household_state(hid,'{"pantry":[]}',rev);
  select s.data into data from public.household_state s where household_id=hid;
  if jsonb_array_length(data->'recurringShoppingItems')<>1 or data->'shoppingPurchaseLedger'->>'2026-11-30:rice|g'<>'500' then raise exception 'Legacy client erased shopping data'; end if;
  blocked:=false;
  begin perform public.save_household_state(hid,'{"shoppingPackageSizes":{"rice|g":-1}}',rev); exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Negative pack accepted'; end if;
  blocked:=false;
  begin perform public.save_household_state(hid,'{"shoppingPurchaseLedger":[]}',rev); exception when raise_exception then blocked:=true; end;
  if not blocked then raise exception 'Malformed ledger accepted'; end if;
  blocked:=false;
  begin perform public.save_household_state(hid,'{}',0); exception when serialization_failure then blocked:=true; end;
  if not blocked then raise exception 'Stale shopping revision accepted'; end if;
  perform public.suggest_household_recipe(hid,'2026-11-30','everyday-recipe');
  perform public.suggest_household_recipe(hid,'2026-11-30','everyday-recipe');
  if (select count(*) from public.household_recipe_votes where household_id=hid)<>1 then raise exception 'Duplicate vote'; end if;
  blocked:=false;
  begin perform public.suggest_household_recipe(hid,'2026-11-30','private-draft'); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Private recipe shared'; end if;
  execute 'reset role';
  insert into public.household_members(household_id,user_id,role) values(hid,viewer_id,'viewer');
  perform set_config('request.jwt.claim.sub',viewer_id::text,true);
  execute 'set local role authenticated';
  insert into public.household_recipe_votes values(hid,'2026-11-30','everyday-recipe',viewer_id);
  blocked:=false;
  begin insert into public.household_recipe_votes values(hid,'2026-11-30','everyday-recipe',outsider_id); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Another member vote forged'; end if;
  delete from public.household_recipe_votes where user_id=owner_id;
  delete from public.household_recipe_wishes where household_id=hid;
  if (select count(*) from public.household_recipe_votes where household_id=hid)<>2 or (select count(*) from public.household_recipe_wishes where household_id=hid)<>1 then raise exception 'Other contribution deleted'; end if;
  data:=public.export_my_account_data();
  if jsonb_array_length(data->'recipe_votes')<>1 or jsonb_array_length(data->'recipe_wishes')<>0 then raise exception 'Private export leaked contributions'; end if;
  blocked:=false;
  begin perform public.save_household_state(hid,'{}',rev); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Viewer changed pantry'; end if;
  perform set_config('request.jwt.claim.sub',outsider_id::text,true);
  if exists(select 1 from public.household_recipe_wishes) or exists(select 1 from public.household_recipe_votes) then raise exception 'Outside household read wishes'; end if;
  blocked:=false;
  begin perform public.suggest_household_recipe(hid,'2026-11-30','everyday-recipe'); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Outsider suggested a dish'; end if;
  execute 'reset role';
end $$;
rollback;

begin;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid();
  hid uuid; other_house uuid; rid text; payload jsonb; meals jsonb; exported jsonb; n bigint; before_count bigint; nid uuid; blocked boolean;
  wk date:=date_trunc('week',current_date)::date+7;
begin
  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
    (a,a||'@example.com',now(),'{"first_name":"Alex","last_name":"Test"}'),
    (b,b||'@example.com',now(),'{"first_name":"Kim","last_name":"Test"}'),
    (v,v||'@example.com',now(),'{"first_name":"Sam","last_name":"Test"}'),
    (outsider,outsider||'@example.com',now(),'{"first_name":"Other","last_name":"Test"}');
  perform set_config('request.jwt.claim.sub',a::text,true);
  execute 'set local role authenticated';
  n:=public.save_user_preferences('{"favoriteRecipes":["live-private-a"]}',0,a);
  hid:=public.create_household('Live test');
  execute 'reset role';
  insert into public.household_members(household_id,user_id,role) values(hid,b,'editor'),(hid,v,'viewer');
  insert into public.recipe_admins(user_id) values(a),(outsider);
  execute 'set local role authenticated';
  payload:='{"name":"Live-Rezept","minutes":20,"servings":2,"steps":["Reis garen."],"is_published":true,"categories":["vegan","main"],"ingredients":[{"name":"Live-Testreis","quantity":150,"unit":"g"}]}'::jsonb;
  rid:=public.admin_save_recipe(payload);
  payload:=payload||jsonb_build_object('id',rid);
  meals:=jsonb_build_array(jsonb_build_object('day',0,'recipe_id',rid,'servings',2,'recipe',jsonb_build_object('id',rid,'name','Live-Rezept','ingredients','[]'::jsonb)));
  n:=public.save_user_week_plan(a,wk,meals,'[]',0);
  n:=public.save_household_week(hid,wk,meals,'[]',0);
  select count(*) into n from public.household_notifications;
  if n<>1 then raise exception 'Actor should see only their own notice'; end if;
  if exists(select 1 from public.household_notifications where actor_id<>a) then raise exception 'Household author missing'; end if;
  select id into nid from public.household_notifications limit 1;
  perform public.mark_household_notifications_read(array[nid]);
  if exists(select 1 from public.household_notifications where read_at is null) then raise exception 'Read mark failed'; end if;
  n:=public.save_household_week(hid,wk,meals,'[{"ingredient_id":"rice","unit":"g"}]',1);
  select count(*) into n from public.household_notifications;
  if n<>1 then raise exception 'Shopping checks sent recipe notices'; end if;
  perform public.admin_save_recipe(payload);
  select count(*) into n from public.household_notifications;
  if n<>1 then raise exception 'No-op recipe save sent notice'; end if;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  n:=public.save_user_preferences('{"favoriteRecipes":["foreign-private-secret"]}',0,outsider);
  perform public.admin_save_recipe(payload||'{"steps":["Reis waschen und dann garen."]}'::jsonb);
  perform set_config('request.jwt.claim.sub',a::text,true);
  select count(*) into n from public.household_notifications where kind='catalog_recipe';
  if n<>1 then raise exception 'Catalog edit missing notice'; end if;
  if exists(select 1 from public.household_notifications where kind='catalog_recipe' and actor_id is not null) then raise exception 'External catalog admin identity leaked'; end if;
  if (select wp.meals from public.household_week_plans wp where wp.household_id=hid and wp.week_start=wk)<>meals then raise exception 'Catalog edit overwrote stored plan'; end if;
  exported:=public.export_my_account_data();
  if exported->>'format' is distinct from 'mise-account-export'
    or exported->'profile'->>'user_id' is distinct from a::text
    or exported->'profile'->>'first_name' is distinct from 'Alex'
    or exported->'preferences'->'favoriteRecipes' is distinct from '["live-private-a"]'::jsonb
    or jsonb_array_length(exported->'week_plans') is distinct from 1
    or jsonb_array_length(exported->'household_memberships') is distinct from 1
    or jsonb_array_length(exported->'household_notifications') is distinct from 2
    or exported::text like '%foreign-private-secret%'
    then raise exception 'Personal export missing data or exposing another account'; end if;
  execute 'reset role';
  select count(*) into n from public.household_notifications where household_id=hid;
  if n<>6 then raise exception 'All three members including viewer must receive both events, got %',n; end if;
  if exists(select 1 from public.household_notifications where recipient_id=outsider) then raise exception 'Unrelated user notified'; end if;
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub',v::text,true);
  select count(*) into n from public.household_notifications;
  if n<>2 then raise exception 'Viewer cannot read own notices'; end if;
  if jsonb_array_length(public.export_my_account_data()->'household_notifications')<>2 then raise exception 'Own notification export incomplete'; end if;
  perform public.mark_household_notifications_read(array[nid]);
  if exists(select 1 from public.household_notifications where read_at is not null) then raise exception 'Foreign read ID changed viewer inbox'; end if;
  blocked:=false;
  begin perform public.save_household_week(hid,wk,meals,'[]',2); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Viewer edited shared week'; end if;
  blocked:=false;
  begin perform public.emit_household_recipe_notice(hid,'fake','plan_recipe',rid,wk,'{}','Fake','Fake'); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Client forged notices'; end if;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  select count(*) into n from public.household_notifications;
  if n<>0 then raise exception 'Outsider reads notices'; end if;
  if jsonb_array_length(public.export_my_account_data()->'household_notifications')<>0 then raise exception 'Notification export leaks another inbox'; end if;
  blocked:=false;
  begin insert into public.household_notifications(household_id,recipient_id,event_key,kind,title,body) values(hid,outsider,'fake','plan_recipe','X','X'); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Direct notification insert allowed'; end if;
  execute 'reset role';
  select count(*) into before_count from public.household_notifications;
  perform set_config('request.jwt.claim.sub',b::text,true);
  execute 'set local role authenticated';
  begin
    perform public.save_household_week(hid,wk,jsonb_build_array((meals->0)||'{"servings":3}'::jsonb),'[]',2);
    raise exception 'simulate rollback';
  exception when raise_exception then null; end;
  execute 'reset role';
  select count(*) into n from public.household_notifications;
  if n<>before_count then raise exception 'Rolled-back save left a notification'; end if;
  delete from public.household_members where household_id=hid and user_id=v;
  perform set_config('request.jwt.claim.sub',v::text,true);
  execute 'set local role authenticated';
  select count(*) into n from public.household_notifications;
  if n<>0 then raise exception 'Former member retains notification access'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub','',true);
  execute 'set local role authenticated';
  blocked:=false;
  begin perform public.export_my_account_data(); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Unauthenticated export allowed'; end if;
  execute 'reset role';
  execute 'set local role anon';
  blocked:=false;
  begin perform public.export_my_account_data(); exception when insufficient_privilege then blocked:=true; end;
  if not blocked then raise exception 'Anonymous export allowed'; end if;
  execute 'reset role';
end $$;
rollback;

begin;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
 ('a1111111-1111-4111-8111-111111111111','menu-admin@example.test',now(),'{"first_name":"Menu","last_name":"Test"}'),
 ('b1111111-1111-4111-8111-111111111111','menu-editor@example.test',now(),'{"first_name":"Menu","last_name":"Test"}'),
 ('c1111111-1111-4111-8111-111111111111','menu-viewer@example.test',now(),'{"first_name":"Menu","last_name":"Test"}'),
 ('d1111111-1111-4111-8111-111111111111','menu-outsider@example.test',now(),'{"first_name":"Menu","last_name":"Test"}');
insert into public.households(id,name) values('f1111111-1111-4111-8111-111111111111','Menütests');
insert into public.household_members(household_id,user_id,role) values
 ('f1111111-1111-4111-8111-111111111111','a1111111-1111-4111-8111-111111111111','admin'),
 ('f1111111-1111-4111-8111-111111111111','b1111111-1111-4111-8111-111111111111','editor'),
 ('f1111111-1111-4111-8111-111111111111','c1111111-1111-4111-8111-111111111111','viewer');
create function pg_temp.menu_data() returns jsonb language sql as $$ select '{
  "id":"menu-test","title":"Samstag","date":"2026-12-05","hour":19,"minute":0,"confirmed":true,
  "guests":[{"id":"host","name":"Gastgeber","confirmed":true,"diet":"Ohne Einschränkung","exclusions":[]}],
  "courses":[{"type":"main","portions":1,"recipe":{"id":"rice","name":"Reis","servings":1,"minutes":20,"ingredients":[{"ingredient_id":"rice","name":"Reis","quantity":100,"unit":"g"}],"steps":["Kochen"]}}],
  "tasks":[{"id":"task-1","label":"Tisch decken","assignee_id":"b1111111-1111-4111-8111-111111111111","done":false}]
}'::jsonb $$;
grant execute on function pg_temp.menu_data() to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',true);
select public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',pg_temp.menu_data(),0);
do $$ begin
  if (select count(*) from public.household_menu_events where not deleted)<>1 then raise exception 'Missing menu'; end if;
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',pg_temp.menu_data(),0);
    raise exception 'Duplicate create accepted';
  exception when serialization_failure then null; end;
end $$;
select set_config('request.jwt.claim.sub','b1111111-1111-4111-8111-111111111111',true);
select public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',pg_temp.menu_data() || '{"budget":30}'::jsonb,1);
do $$ begin
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',pg_temp.menu_data(),1);
    raise exception 'Lost update accepted';
  exception when serialization_failure then null; end;
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','bad-task',
      jsonb_set(pg_temp.menu_data() || '{"id":"bad-task"}'::jsonb,'{tasks,0,assignee_id}','"d1111111-1111-4111-8111-111111111111"'),0);
    raise exception 'Outsider assignment accepted';
  exception when insufficient_privilege then null; end;
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','private-data',
      pg_temp.menu_data() || '{"id":"private-data","recipeNotes":{"private":"must not be shared"}}'::jsonb,0);
    raise exception 'Private fields accepted';
  exception when raise_exception then if sqlerrm='Private fields accepted' then raise; end if; end;
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','bad-cost',
      pg_temp.menu_data() || '{"id":"bad-cost","budget":-1}'::jsonb,0);
    raise exception 'Negative budget accepted';
  exception when raise_exception then if sqlerrm='Negative budget accepted' then raise; end if; end;
end $$;
select set_config('request.jwt.claim.sub','c1111111-1111-4111-8111-111111111111',true);
do $$ begin
  if (select count(*) from public.household_menu_events where not deleted)<>1 then raise exception 'Viewer cannot read'; end if;
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',pg_temp.menu_data(),2);
    raise exception 'Viewer wrote menu';
  exception when insufficient_privilege then null; end;
  begin
    perform public.remove_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',2);
    raise exception 'Viewer removed menu';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','d1111111-1111-4111-8111-111111111111',true);
do $$ begin
  if (select count(*) from public.household_menu_events)<>0 then raise exception 'Menu leaked to outsider'; end if;
  begin
    perform public.save_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',pg_temp.menu_data(),2);
    raise exception 'Outsider wrote menu';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','a1111111-1111-4111-8111-111111111111',true);
select public.remove_household_menu_event('f1111111-1111-4111-8111-111111111111','menu-test',2);
do $$ begin
  if (select count(*) from public.household_menu_events where not deleted)<>0 then raise exception 'Deleted menu still active'; end if;
end $$;
reset role;
rollback;

-- Durable household notifications and RLS-protected live subscriptions.
begin;
create table public.household_notifications (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  event_key text not null,
  kind text not null check(kind in ('plan_recipe','catalog_recipe')),
  recipe_id text,
  week_start date,
  days integer[] not null default '{}',
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  unique(recipient_id,event_key)
);
create index household_notifications_recipient_idx on public.household_notifications(recipient_id,created_at desc);
alter table public.household_notifications enable row level security;
revoke all on public.household_notifications from anon,authenticated;
grant select on public.household_notifications to authenticated;
create policy household_notifications_read on public.household_notifications for select to authenticated
  using(recipient_id=auth.uid() and public.household_role(household_id) is not null);

create function public.mark_household_notifications_read(p_ids uuid[] default null) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode='42501'; end if;
  update public.household_notifications set read_at=now()
    where recipient_id=auth.uid() and read_at is null
      and (p_ids is null or id=any(p_ids)) and public.household_role(household_id) is not null;
end $$;
revoke all on function public.mark_household_notifications_read(uuid[]) from public,anon;
grant execute on function public.mark_household_notifications_read(uuid[]) to authenticated;

create function public.emit_household_recipe_notice(p_household uuid,p_event text,p_kind text,
  p_recipe text,p_week date,p_days integer[],p_title text,p_body text) returns void
language plpgsql security definer set search_path='' as $$
begin
  insert into public.household_notifications(household_id,recipient_id,actor_id,event_key,kind,
    recipe_id,week_start,days,title,body)
  select p_household,m.user_id,
    case when exists(select 1 from public.household_members actor where actor.household_id=p_household and actor.user_id=auth.uid()) then auth.uid() else null end,
    p_event,p_kind,p_recipe,p_week,p_days,p_title,p_body
    from public.household_members m where m.household_id=p_household
  on conflict(recipient_id,event_key) do nothing;
end $$;
revoke all on function public.emit_household_recipe_notice(uuid,text,text,text,date,integer[],text,text) from public,anon,authenticated;

create function public.notify_household_plan_recipe_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare previous jsonb; changed_days integer[]; changed_count integer; actor_name text;
  first_recipe text; recipe_name text; before_meal jsonb; after_meal jsonb;
  d integer; day_names text[]:=array['Montag','Dienstag','Mittwoch','Donnerstag','Freitag','Samstag','Sonntag'];
begin
  previous:=case when TG_OP='INSERT' then '[]'::jsonb else old.meals end;
  select array_agg(day order by day) into changed_days from (
    select coalesce((a.value->>'day')::integer,(b.value->>'day')::integer) as day
    from jsonb_array_elements(previous) a(value) full join jsonb_array_elements(new.meals) b(value)
      on a.value->>'day'=b.value->>'day'
    where a.value is distinct from b.value
  ) changes where day between 0 and 6;
  if coalesce(cardinality(changed_days),0)=0 then return new; end if;
  select nullif(btrim(raw_user_meta_data->>'first_name'),'') into actor_name from auth.users where id=auth.uid();
  actor_name:=left(coalesce(actor_name,'Ein Haushaltsmitglied'),80);
  changed_count:=cardinality(changed_days);
  d:=changed_days[1];
  select value into before_meal from jsonb_array_elements(previous) where (value->>'day')::integer=d;
  select value into after_meal from jsonb_array_elements(new.meals) where (value->>'day')::integer=d;
  first_recipe:=coalesce(after_meal->>'recipe_id',after_meal->'recipe'->>'id',before_meal->>'recipe_id');
  recipe_name:=coalesce(after_meal->'recipe'->>'name',before_meal->'recipe'->>'name','ein Gericht');
  perform public.emit_household_recipe_notice(new.household_id,
    'week:'||new.household_id||':'||new.week_start||':'||new.revision,
    'plan_recipe',first_recipe,new.week_start,changed_days,'Wochenplan geändert',
    case when changed_count=1 then actor_name||' hat '||day_names[d+1]||' geändert: '||recipe_name||'.'
      else actor_name||' hat '||changed_count||' Gerichte im Wochenplan geändert.' end);
  return new;
end $$;
revoke all on function public.notify_household_plan_recipe_change() from public,anon,authenticated;
create trigger household_plan_recipe_notice after insert or update on public.household_week_plans
  for each row execute function public.notify_household_plan_recipe_change();

-- Wrap the existing admin transaction to compare complete before/after content.
-- Replacing identical ingredient rows, photos or a no-op save sends no duplicate.
alter function public.admin_save_recipe(jsonb) rename to admin_save_recipe_without_household_notices;
revoke all on function public.admin_save_recipe_without_household_notices(jsonb) from public,anon,authenticated;
create function public.admin_save_recipe(p_recipe jsonb) returns text
language plpgsql security definer set search_path='' as $$
declare rid text; before_value jsonb; after_value jsonb; old_published boolean;
  target record; display_name text;
begin
  if not public.is_recipe_admin() then raise exception 'Admin access required' using errcode='42501'; end if;
  rid:=p_recipe->>'id';
  select is_published, (to_jsonb(r)-'created_at')||jsonb_build_object('ingredient_rows',
    (select jsonb_agg(to_jsonb(ri) order by ri.ingredient_id,ri.unit,ri.step_key) from public.recipe_ingredients ri where ri.recipe_id=r.id))
    into old_published,before_value from public.recipes r where r.id=rid;
  rid:=public.admin_save_recipe_without_household_notices(p_recipe);
  select (to_jsonb(r)-'created_at')||jsonb_build_object('ingredient_rows',
    (select jsonb_agg(to_jsonb(ri) order by ri.ingredient_id,ri.unit,ri.step_key) from public.recipe_ingredients ri where ri.recipe_id=r.id)),r.name
    into after_value,display_name from public.recipes r where r.id=rid and is_published and deleted_at is null;
  if old_published and after_value is not null and before_value is distinct from after_value then
    for target in
      select wp.household_id,min(wp.week_start) as week_start
      from public.household_week_plans wp cross join lateral jsonb_array_elements(wp.meals) meal
      where coalesce(meal->>'recipe_id',meal->'recipe'->>'id')=rid
        and wp.week_start+((meal->>'day')::integer)>=current_date
      group by wp.household_id
    loop
      perform public.emit_household_recipe_notice(target.household_id,
        'catalog:'||rid||':'||txid_current()||':'||target.household_id,
        'catalog_recipe',rid,target.week_start,'{}','Rezept bearbeitet',
        display_name||' wurde im Rezeptkatalog bearbeitet. Euer gespeichertes Wochenrezept bleibt erhalten.');
    end loop;
  end if;
  return rid;
end $$;
revoke all on function public.admin_save_recipe(jsonb) from public,anon;
grant execute on function public.admin_save_recipe(jsonb) to authenticated;

-- Older deployments may have households without the separate data-management
-- or everyday export RPC. Preserve an existing exporter; otherwise supply the
-- same personal scope without requiring the optional wish/profile tables.
do $export_setup$
begin
  if to_regprocedure('public.export_my_account_data()') is not null then
    alter function public.export_my_account_data() rename to export_my_account_data_without_household_notices;
  else
    execute $definition$
      create function public.export_my_account_data_without_household_notices() returns jsonb
      language plpgsql stable security definer set search_path='' as $body$
      declare account_id uuid:=auth.uid(); result jsonb; extra jsonb;
      begin
        if account_id is null or not exists(select 1 from auth.users where id=account_id) then
          raise exception 'Account required' using errcode='42501';
        end if;
        select jsonb_build_object(
          'format','mise-account-export','version',2,'exported_at',now(),'scope','personal',
          'profile',jsonb_build_object('user_id',u.id,'email',u.email,
            'first_name',u.raw_user_meta_data->>'first_name',
            'last_name',u.raw_user_meta_data->>'last_name','customer_number',null),
          'preferences',coalesce((select p.data from public.user_preferences p where p.user_id=account_id),'{}'::jsonb),
          'week_plans',coalesce((select jsonb_agg(jsonb_build_object('week_start',w.week_start,
            'meals',w.meals,'checked',w.checked,'revision',w.revision) order by w.week_start)
            from public.user_week_plans w where w.user_id=account_id),'[]'::jsonb),
          'household_memberships',coalesce((select jsonb_agg(jsonb_build_object(
            'household_id',h.id,'name',h.name,'role',m.role) order by h.id)
            from public.household_members m join public.households h on h.id=m.household_id
            where m.user_id=account_id),'[]'::jsonb),
          'recipe_wishes','[]'::jsonb,'recipe_votes','[]'::jsonb
        ) into result from auth.users u where u.id=account_id;
        if to_regclass('public.customer_profiles') is not null then
          execute 'select jsonb_build_object(''first_name'',coalesce(u.raw_user_meta_data->>''first_name'',c.first_name),
            ''last_name'',coalesce(u.raw_user_meta_data->>''last_name'',c.last_name),''customer_number'',c.customer_number)
            from auth.users u join public.customer_profiles c on c.user_id=u.id where u.id=$1'
            into extra using account_id;
          result:=jsonb_set(result,'{profile}',result->'profile'||coalesce(extra,'{}'::jsonb));
        end if;
        if to_regclass('public.household_recipe_wishes') is not null then
          execute 'select coalesce(jsonb_agg(jsonb_build_object(''household_id'',w.household_id,
            ''week_start'',w.week_start,''recipe_id'',w.recipe_id)),''[]''::jsonb)
            from public.household_recipe_wishes w where w.created_by=$1' into extra using account_id;
          result:=jsonb_set(result,'{recipe_wishes}',extra);
        end if;
        if to_regclass('public.household_recipe_votes') is not null then
          execute 'select coalesce(jsonb_agg(jsonb_build_object(''household_id'',v.household_id,
            ''week_start'',v.week_start,''recipe_id'',v.recipe_id)),''[]''::jsonb)
            from public.household_recipe_votes v where v.user_id=$1' into extra using account_id;
          result:=jsonb_set(result,'{recipe_votes}',extra);
        end if;
        return result;
      end $body$
    $definition$;
  end if;
end $export_setup$;
revoke all on function public.export_my_account_data_without_household_notices() from public,anon,authenticated;
create function public.export_my_account_data() returns jsonb
language sql stable security definer set search_path='' as $$
  select public.export_my_account_data_without_household_notices() || jsonb_build_object(
    'household_notifications',coalesce((select jsonb_agg(to_jsonb(n) order by n.created_at,n.id)
      from public.household_notifications n where n.recipient_id=auth.uid()
        and public.household_role(n.household_id) is not null),'[]'::jsonb))
$$;
revoke all on function public.export_my_account_data() from public,anon;
grant execute on function public.export_my_account_data() to authenticated;

-- INSERT/UPDATE only are subscribed on the client. Never broadcast DELETE rows.
do $$ declare table_name text;
begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    foreach table_name in array array['household_week_plans','household_state','household_notifications','household_menu_events'] loop
      if to_regclass('public.'||table_name) is not null and not exists(
        select 1 from pg_publication_tables p where p.pubname='supabase_realtime' and p.schemaname='public' and p.tablename=table_name) then
        execute format('alter publication supabase_realtime add table public.%I',table_name);
      end if;
    end loop;
  end if;
end $$;
notify pgrst,'reload schema';
commit;

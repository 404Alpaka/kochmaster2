-- One-off repair for a partial SQL Editor installation only.
-- Do not replay on a fresh install. No account data is modified here.
begin;
set local lock_timeout='5s';
set local statement_timeout='30s';
do $guard$
begin
 if (select md5(regexp_replace(prosrc,'[[:space:]]','','g')) from pg_proc
     where oid='public.save_user_preferences(jsonb,bigint,uuid)'::regprocedure)
      is distinct from 'd1e996a9dbe74b46e1d4cfe966c29e71'
    or to_regprocedure('public.validate_everyday_shopping(jsonb)') is null
    or to_regprocedure('public.export_my_account_data_without_household_notices()') is null
 then raise exception 'Unexpected preferences or export installation'; end if;
end $guard$;
create function public.reset_my_account_data(p_revision bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare account_id uuid := auth.uid(); next_revision bigint;
begin
  if account_id is null or not exists(select 1 from auth.users where id = account_id) then
    raise exception 'Account required' using errcode = '42501';
  end if;
  if p_revision is null or p_revision < 0 then
    raise exception 'Invalid revision' using errcode = '22023';
  end if;
  -- Keep revision tombstones so an old device cannot resurrect cleared data.
  insert into public.user_preferences(user_id) values(account_id) on conflict do nothing;
  update public.user_preferences set data = '{}'::jsonb,
    revision = revision + 1, updated_at = now()
    where user_id = account_id and revision = p_revision
    returning revision into next_revision;
  if not found then
    raise exception 'Preferences changed on another device' using errcode = '40001';
  end if;
  update public.user_week_plans set meals = '[]'::jsonb,
    checked = '[]'::jsonb, revision = revision + 1
    where user_id = account_id;
  return next_revision;
end $$;

create function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare account_id uuid := auth.uid(); account_email text;
begin
  select email into account_email from auth.users where id = account_id for update;
  if account_id is null or not found then
    raise exception 'Account required' using errcode = '42501';
  end if;
  -- Use the same household locks as membership/role changes. A shared household
  -- must retain an admin; a one-person household can be removed with its owner.
  perform 1 from public.households h
    join public.household_members m on m.household_id = h.id
    where m.user_id = account_id order by h.id for update of h;
  if exists(
    select 1 from public.household_members mine
    where mine.user_id = account_id and mine.role = 'admin'
      and exists(select 1 from public.household_members other
        where other.household_id = mine.household_id and other.user_id <> account_id)
      and not exists(select 1 from public.household_members other
        where other.household_id = mine.household_id and other.user_id <> account_id and other.role = 'admin')
  ) then
    raise exception 'Transfer household administration first' using errcode = 'P0001';
  end if;
  -- Supabase Storage objects must be transferred or removed through supported
  -- storage management before deleting their owner. Never delete storage rows.
  if exists(select 1 from storage.objects where owner_id = account_id::text or owner = account_id) then
    raise exception 'Account owns storage objects' using errcode = 'P0001';
  end if;
  delete from public.households h
    where exists(select 1 from public.household_members m where m.household_id = h.id and m.user_id = account_id)
      and not exists(select 1 from public.household_members m where m.household_id = h.id and m.user_id <> account_id);
  delete from public.household_invitations where lower(email) = lower(account_email);
  -- FK cascades remove preferences, every private week, customer profile,
  -- recipe-admin membership, and household memberships in the same transaction.
  delete from auth.users where id = account_id;
end $$;

revoke all on function public.reset_my_account_data(bigint), public.delete_my_account()
  from public, anon;
grant execute on function public.reset_my_account_data(bigint), public.delete_my_account()
  to authenticated;
create or replace function public.save_user_preferences(p_data jsonb,p_revision bigint,p_user uuid) returns bigint
language plpgsql security definer set search_path='' as $$
declare next_revision bigint; old_data jsonb; preserved jsonb;
begin
  if auth.uid() is null or p_user is distinct from auth.uid() then raise exception 'Matching account required' using errcode='42501'; end if;
  if p_data is null or jsonb_typeof(p_data)<>'object' then raise exception 'Invalid preferences'; end if;
  perform public.validate_everyday_shopping(p_data);
  insert into public.user_preferences(user_id) values(auth.uid()) on conflict do nothing;
  select data into old_data from public.user_preferences where user_id=auth.uid() and revision=p_revision for update;
  if not found then raise exception 'Preferences changed on another device' using errcode='40001'; end if;
  select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into preserved from jsonb_each(old_data)
    where key in ('recurringShoppingItems','recurringWeekLists','shoppingPurchaseLedger');
  update public.user_preferences set data=preserved || p_data,revision=revision+1,updated_at=now()
    where user_id=auth.uid() and revision=p_revision returning revision into next_revision;
  return next_revision;
end $$;
revoke all on function public.save_user_preferences(jsonb,bigint,uuid) from public,anon;
grant execute on function public.save_user_preferences(jsonb,bigint,uuid) to authenticated;

create table public.household_recipe_wishes (
  household_id uuid not null references public.households(id) on delete cascade,
  week_start date not null check(extract(isodow from week_start)=1),
  recipe_id text not null references public.recipes(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(household_id,week_start,recipe_id)
);
create table public.household_recipe_votes (
  household_id uuid not null,
  week_start date not null,
  recipe_id text not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key(household_id,week_start,recipe_id,user_id),
  foreign key(household_id,week_start,recipe_id) references public.household_recipe_wishes on delete cascade
);
alter table public.household_recipe_wishes enable row level security;
alter table public.household_recipe_votes enable row level security;
create policy member_wishes on public.household_recipe_wishes for select to authenticated using(public.household_role(household_id) is not null);
create policy author_removes_wish on public.household_recipe_wishes for delete to authenticated using(
  public.household_role(household_id) is not null and (created_by=auth.uid() or public.household_role(household_id)='admin'));
create policy member_votes on public.household_recipe_votes for select to authenticated using(public.household_role(household_id) is not null);
create policy own_vote_insert on public.household_recipe_votes for insert to authenticated with check(user_id=auth.uid() and public.household_role(household_id) is not null);
create policy own_vote_delete on public.household_recipe_votes for delete to authenticated using(user_id=auth.uid() and public.household_role(household_id) is not null);
revoke all on public.household_recipe_wishes,public.household_recipe_votes from public,anon,authenticated;
grant select,delete on public.household_recipe_wishes to authenticated;
grant select,insert,delete on public.household_recipe_votes to authenticated;

create function public.suggest_household_recipe(p_household uuid,p_week date,p_recipe text) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.households where id=p_household for update;
  if auth.uid() is null or public.household_role(p_household) is null then raise exception 'Household member required' using errcode='42501'; end if;
  if not exists(select 1 from public.recipes where id=p_recipe and is_published) then raise exception 'Published recipe required' using errcode='42501'; end if;
  if (select count(*) from public.household_recipe_wishes where household_id=p_household and week_start=p_week)>=100
    and not exists(select 1 from public.household_recipe_wishes where household_id=p_household and week_start=p_week and recipe_id=p_recipe)
    then raise exception 'Too many wishes'; end if;
  insert into public.household_recipe_wishes(household_id,week_start,recipe_id,created_by) values(p_household,p_week,p_recipe,auth.uid()) on conflict do nothing;
  insert into public.household_recipe_votes(household_id,week_start,recipe_id,user_id) values(p_household,p_week,p_recipe,auth.uid()) on conflict do nothing;
end $$;
revoke all on function public.suggest_household_recipe(uuid,date,text) from public,anon;
grant execute on function public.suggest_household_recipe(uuid,date,text) to authenticated;
create table public.household_menu_events (
  household_id uuid not null references public.households(id) on delete cascade,
  id text not null check(length(id) between 1 and 150),
  data jsonb not null check(jsonb_typeof(data)='object'),
  revision bigint not null default 1 check(revision>0),
  deleted boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key(household_id,id)
);
alter table public.household_menu_events enable row level security;
revoke all on public.household_menu_events from public,anon,authenticated;
grant select on public.household_menu_events to authenticated;
create policy member_menu_events on public.household_menu_events for select to authenticated
  using(public.household_role(household_id) in ('admin','editor','viewer'));

create function public.save_household_menu_event(p_household uuid,p_id text,p_data jsonb,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare next_revision bigint; row_value jsonb; member_value text; course_type text; target_value jsonb;
  assigned text[]; guest_count integer;
begin
  perform 1 from public.households where id=p_household for update;
  if coalesce(public.household_role(p_household),'') not in ('admin','editor') then
    raise exception 'Editing role required' using errcode='42501'; end if;
  if p_id is null or length(p_id) not between 1 and 150 or p_data is null
    or jsonb_typeof(p_data) is distinct from 'object' or octet_length(p_data::text)>500000
    or p_data->>'id' is distinct from p_id or jsonb_typeof(p_data->'title') is distinct from 'string'
    or length(btrim(p_data->>'title')) not between 1 and 100
    or jsonb_typeof(p_data->'confirmed') is distinct from 'boolean'
    or jsonb_typeof(p_data->'guests') is distinct from 'array'
    or jsonb_typeof(p_data->'courses') is distinct from 'array'
    or jsonb_typeof(p_data->'date') is distinct from 'string'
    or jsonb_typeof(p_data->'hour') is distinct from 'number'
    or jsonb_typeof(p_data->'minute') is distinct from 'number'
  then raise exception 'Invalid menu'; end if;
  if exists(select 1 from jsonb_object_keys(p_data) k where k not in
    ('id','title','date','hour','minute','confirmed','guests','courses','kitchen','tasks','budget')) then
    raise exception 'Unexpected menu data'; end if;
  if jsonb_array_length(p_data->'guests') not between 1 and 60 or jsonb_array_length(p_data->'courses')>30
    or (p_data->>'hour')::integer not between 0 and 23 or (p_data->>'minute')::integer not between 0 and 59
    or to_char((p_data->>'date')::date,'YYYY-MM-DD') is distinct from p_data->>'date'
  then raise exception 'Invalid menu'; end if;
  for row_value in select value from jsonb_array_elements(p_data->'guests') loop
    if jsonb_typeof(row_value->'id') is distinct from 'string'
      or jsonb_typeof(row_value->'name') is distinct from 'string'
      or length(btrim(row_value->>'name')) not between 1 and 80
      or length(row_value->>'id') not between 1 and 150
      or jsonb_typeof(row_value->'confirmed') is distinct from 'boolean'
      or jsonb_typeof(row_value->'exclusions') is distinct from 'array'
      or coalesce(row_value->>'diet','') not in ('Ohne Einschränkung','Vegetarisch','Vegan')
    then raise exception 'Invalid menu guest'; end if;
    if p_data->>'confirmed'='true' and row_value->>'confirmed'<>'true' then raise exception 'Unconfirmed menu guest'; end if;
  end loop;
  select count(distinct value->>'id') into guest_count from jsonb_array_elements(p_data->'guests');
  if guest_count<>jsonb_array_length(p_data->'guests') then raise exception 'Duplicate menu guest'; end if;
  if p_data->>'confirmed'='true' and jsonb_array_length(p_data->'courses')=0 then raise exception 'Empty confirmed menu'; end if;
  for row_value in select value from jsonb_array_elements(p_data->'courses') loop
    if coalesce(row_value->>'type','') not in ('starter','main','dessert')
      or jsonb_typeof(row_value->'recipe') is distinct from 'object'
      or jsonb_typeof(row_value->'portions') is distinct from 'number'
      or jsonb_typeof(row_value->'recipe'->'id') is distinct from 'string'
      or jsonb_typeof(row_value->'recipe'->'name') is distinct from 'string'
      or jsonb_typeof(row_value->'recipe'->'servings') is distinct from 'number'
      or jsonb_typeof(row_value->'recipe'->'ingredients') is distinct from 'array'
      or jsonb_typeof(row_value->'recipe'->'steps') is distinct from 'array'
    then raise exception 'Invalid menu course'; end if;
    if (row_value->>'portions')::numeric<=0 or (row_value->>'portions')::numeric>120 then raise exception 'Invalid menu portions'; end if;
    if (row_value->'recipe'->>'servings')::numeric<=0 or jsonb_array_length(row_value->'recipe'->'ingredients')=0 then raise exception 'Invalid menu recipe'; end if;
    if row_value ? 'cost_per_portion' then
      if jsonb_typeof(row_value->'cost_per_portion') is distinct from 'number' then raise exception 'Invalid menu price'; end if;
      if (row_value->>'cost_per_portion')::numeric<0 or (row_value->>'cost_per_portion')::numeric>1000000 then raise exception 'Invalid menu price'; end if;
    end if;
  end loop;
  if exists(select 1 from jsonb_array_elements(p_data->'courses') c
    where c ? 'variant_id' and (jsonb_typeof(c->'variant_id') is distinct from 'string' or length(c->>'variant_id') not between 1 and 150))
    or (select count(distinct coalesce(value->>'variant_id',value->>'type')) from jsonb_array_elements(p_data->'courses'))<>jsonb_array_length(p_data->'courses') then
    raise exception 'Duplicate or invalid course key'; end if;
  foreach course_type in array array['starter','main','dessert'] loop
    assigned := array[]::text[];
    for row_value in select value from jsonb_array_elements(p_data->'courses') where value->>'type'=course_type loop
      if row_value ? 'guest_ids' and jsonb_typeof(row_value->'guest_ids') is distinct from 'array' then raise exception 'Invalid guest assignment'; end if;
      if row_value ? 'guest_ids' and jsonb_array_length(row_value->'guest_ids')=0 then raise exception 'Empty guest assignment'; end if;
      for target_value in select value from jsonb_array_elements(coalesce(row_value->'guest_ids',
          (select jsonb_agg(value->'id') from jsonb_array_elements(p_data->'guests')))) loop
        member_value := target_value#>>'{}';
        if jsonb_typeof(target_value)<>'string' or member_value=any(assigned)
          or not exists(select 1 from jsonb_array_elements(p_data->'guests') where value->>'id'=member_value) then
          raise exception 'Invalid guest assignment'; end if;
        assigned := array_append(assigned,member_value);
      end loop;
      if cardinality(assigned)=0 then raise exception 'Empty guest assignment'; end if;
    end loop;
    if p_data->>'confirmed'='true' and cardinality(assigned)>0 and cardinality(assigned)<>guest_count then raise exception 'Incomplete guest assignment'; end if;
  end loop;
  if p_data ? 'budget' then
    if jsonb_typeof(p_data->'budget') is distinct from 'number' then raise exception 'Invalid menu budget'; end if;
    if (p_data->>'budget')::numeric<0 or (p_data->>'budget')::numeric>1000000 then raise exception 'Invalid menu budget'; end if;
  end if;
  if p_data ? 'tasks' then
    if jsonb_typeof(p_data->'tasks') is distinct from 'array' or jsonb_array_length(p_data->'tasks')>100 then raise exception 'Invalid menu tasks'; end if;
    for row_value in select value from jsonb_array_elements(p_data->'tasks') loop
      if jsonb_typeof(row_value->'id') is distinct from 'string' or length(row_value->>'id') not between 1 and 150
        or jsonb_typeof(row_value->'label') is distinct from 'string' or length(btrim(row_value->>'label')) not between 1 and 200
        or jsonb_typeof(row_value->'done') is distinct from 'boolean' then raise exception 'Invalid menu task'; end if;
      member_value := row_value->>'assignee_id';
      if member_value is not null and not exists(select 1 from public.household_members
        where household_id=p_household and user_id::text=member_value) then
        raise exception 'Assignee must belong to household' using errcode='42501'; end if;
    end loop;
    if (select count(distinct value->>'id') from jsonb_array_elements(p_data->'tasks'))<>jsonb_array_length(p_data->'tasks') then raise exception 'Duplicate task key'; end if;
  end if;
  if p_revision=0 then
    insert into public.household_menu_events(household_id,id,data) values(p_household,p_id,p_data)
      on conflict do nothing returning revision into next_revision;
  else
    update public.household_menu_events set data=p_data,revision=revision+1,updated_at=now()
      where household_id=p_household and id=p_id and revision=p_revision and not deleted
      returning revision into next_revision;
  end if;
  if next_revision is null then raise exception 'Menu changed on another device' using errcode='40001'; end if;
  return next_revision;
end $$;

create function public.remove_household_menu_event(p_household uuid,p_id text,p_revision bigint) returns bigint
language plpgsql security definer set search_path='' as $$
declare next_revision bigint;
begin
  perform 1 from public.households where id=p_household for update;
  if coalesce(public.household_role(p_household),'') not in ('admin','editor') then raise exception 'Editing role required' using errcode='42501'; end if;
  update public.household_menu_events set deleted=true,revision=revision+1,updated_at=now()
    where household_id=p_household and id=p_id and revision=p_revision and not deleted returning revision into next_revision;
  if next_revision is null then raise exception 'Menu changed on another device' using errcode='40001'; end if;
  return next_revision;
end $$;
revoke all on function public.save_household_menu_event(uuid,text,jsonb,bigint),public.remove_household_menu_event(uuid,text,bigint) from public,anon;
grant execute on function public.save_household_menu_event(uuid,text,jsonb,bigint),public.remove_household_menu_event(uuid,text,bigint) to authenticated;
create table public.household_push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device text not null, subscription jsonb not null,
  timezone text not null default 'UTC', plan boolean not null default true,
  catalog boolean not null default true, enabled boolean not null default true,
  quiet_start int check(quiet_start between 0 and 23), quiet_end int check(quiet_end between 0 and 23),
  created_at timestamptz not null default now(), unique(user_id,device)
);
alter table public.household_push_subscriptions enable row level security;
revoke all on public.household_push_subscriptions from public,anon,authenticated;
grant select,delete on public.household_push_subscriptions to authenticated;
create policy own_push_read on public.household_push_subscriptions for select to authenticated using(user_id=auth.uid());
create policy own_push_delete on public.household_push_subscriptions for delete to authenticated using(user_id=auth.uid());

create function public.register_household_push(p_device text,p_subscription jsonb,p_timezone text,
 p_plan boolean default true,p_catalog boolean default true,p_quiet_start int default 22,p_quiet_end int default 7) returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode='42501'; end if;
  if length(p_device) not between 1 and 100 or not exists(select 1 from pg_timezone_names where name=p_timezone)
    or coalesce(p_subscription->>'endpoint','') !~ '^https://(fcm\.googleapis\.com|([a-zA-Z0-9-]+\.)*push\.services\.mozilla\.com|([a-zA-Z0-9-]+\.)*push\.apple\.com|([a-zA-Z0-9-]+\.)*notify\.windows\.com)/'
    or length(p_subscription->>'endpoint')>2048
    or coalesce(p_subscription#>>'{keys,p256dh}','') !~ '^[A-Za-z0-9_-]{80,100}={0,2}$'
    or coalesce(p_subscription#>>'{keys,auth}','') !~ '^[A-Za-z0-9_-]{20,30}={0,2}$'
    or (p_quiet_start is null)<>(p_quiet_end is null)
  then raise exception 'Invalid push subscription'; end if;
  -- One browser endpoint must never keep receiving another account's notices.
  delete from public.household_push_subscriptions where subscription->>'endpoint'=p_subscription->>'endpoint' and user_id<>auth.uid();
  insert into public.household_push_subscriptions(user_id,device,subscription,timezone,plan,catalog,quiet_start,quiet_end)
    values(auth.uid(),p_device,p_subscription,p_timezone,p_plan,p_catalog,p_quiet_start,p_quiet_end)
    on conflict(user_id,device) do update set subscription=excluded.subscription,timezone=excluded.timezone,
      plan=excluded.plan,catalog=excluded.catalog,quiet_start=excluded.quiet_start,quiet_end=excluded.quiet_end,enabled=true;
end $$;
revoke all on function public.register_household_push(text,jsonb,text,boolean,boolean,int,int) from public,anon;
grant execute on function public.register_household_push(text,jsonb,text,boolean,boolean,int,int) to authenticated;

create table public.household_push_deliveries (
 id uuid primary key default gen_random_uuid(), notice uuid not null references public.household_notifications(id) on delete cascade,
 subscription uuid not null references public.household_push_subscriptions(id) on delete cascade,
 state text not null default 'pending' check(state in ('pending','processing','sent','failed','cancelled')),
 attempts int not null default 0, available_at timestamptz not null default now(), lease uuid,
 unique(notice,subscription)
);
alter table public.household_push_deliveries enable row level security;
revoke all on public.household_push_deliveries from public,anon,authenticated;
create index household_push_pending on public.household_push_deliveries(available_at) where state in ('pending','processing');
create function public.enqueue_household_push() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.household_push_deliveries(notice,subscription)
   select new.id,s.id from public.household_push_subscriptions s where s.user_id=new.recipient_id and s.enabled
   and ((new.kind='plan_recipe' and s.plan) or (new.kind='catalog_recipe' and s.catalog));
 return new;
end $$;
revoke all on function public.enqueue_household_push() from public,anon,authenticated;
create trigger household_push_enqueue after insert on public.household_notifications for each row execute function public.enqueue_household_push();

create function public.claim_household_push(p_limit int default 50) returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 update public.household_push_deliveries d set state='cancelled' from public.household_notifications n,public.household_push_subscriptions s
  where d.notice=n.id and d.subscription=s.id and d.state in ('pending','processing')
  and (n.read_at is not null or not s.enabled or n.created_at<now()-interval '7 days'
   or not exists(select 1 from public.household_members m where m.household_id=n.household_id and m.user_id=n.recipient_id)
   or not ((n.kind='plan_recipe' and s.plan) or (n.kind='catalog_recipe' and s.catalog)));
 update public.household_push_deliveries set state='failed' where attempts>=8 and available_at<=now() and state in ('pending','processing');
 with candidates as (
   select d.id from public.household_push_deliveries d join public.household_push_subscriptions s on s.id=d.subscription
    where d.state in ('pending','processing') and d.available_at<=now() and d.attempts<8
    and (s.quiet_start is null or s.quiet_start=s.quiet_end or
      case when s.quiet_start<s.quiet_end then extract(hour from now() at time zone s.timezone) not between s.quiet_start and s.quiet_end-1
      else extract(hour from now() at time zone s.timezone)>=s.quiet_end and extract(hour from now() at time zone s.timezone)<s.quiet_start end)
    order by d.available_at limit greatest(1,least(p_limit,100)) for update of d skip locked
 ), claimed as (
   update public.household_push_deliveries d set state='processing',attempts=attempts+1,
     available_at=now()+interval '5 minutes',lease=gen_random_uuid() from candidates c where d.id=c.id returning d.*
 ) select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'lease',d.lease,'subscription',s.subscription,
    'notice',n.id,'title',n.title,'body',n.body)),'[]') into result from claimed d
    join public.household_push_subscriptions s on s.id=d.subscription join public.household_notifications n on n.id=d.notice;
 return result;
end $$;
create function public.finish_household_push(p_id uuid,p_lease uuid,p_success boolean,p_expired boolean default false) returns void
language plpgsql security definer set search_path='' as $$
begin
 if p_expired then update public.household_push_subscriptions set enabled=false where id in
   (select subscription from public.household_push_deliveries where id=p_id and lease=p_lease and state='processing'); end if;
 update public.household_push_deliveries set state=case when p_success then 'sent' when p_expired or attempts>=8 then 'failed' else 'pending' end,
   available_at=now()+make_interval(secs=>least(3600,15*power(2,attempts)::int)),lease=null
   where id=p_id and lease=p_lease and state='processing';
end $$;
revoke all on function public.claim_household_push(int) from public,anon,authenticated;
revoke all on function public.finish_household_push(uuid,uuid,boolean,boolean) from public,anon,authenticated;
grant execute on function public.claim_household_push(int) to service_role;
grant execute on function public.finish_household_push(uuid,uuid,boolean,boolean) to service_role;

do $sync$
begin
 if exists(select from pg_publication where pubname='supabase_realtime' and not puballtables) then
   alter publication supabase_realtime add table public.household_menu_events;
 end if;
end $sync$;
notify pgrst,'reload schema';
commit;

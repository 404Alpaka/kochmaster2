begin;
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
notify pgrst, 'reload schema';
commit;

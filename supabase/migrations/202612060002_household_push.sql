begin;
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
commit;

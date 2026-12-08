begin;

create table public.rewe_catalog_products (
  id text primary key check (id ~ '^[0-9]{3,14}$'),
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create table public.rewe_catalog_price_history (
  id bigint generated always as identity primary key,
  product_id text not null references public.rewe_catalog_products(id),
  market_id text not null check (market_id ~ '^[0-9]{3,12}$'),
  service text not null check (service in ('pickup','delivery')),
  observed_at timestamptz not null,
  data jsonb not null,
  unique (product_id, market_id, service, observed_at)
);
create index rewe_price_lookup on public.rewe_catalog_price_history(market_id, service, product_id, observed_at desc);
create table public.rewe_ingredient_products (
  ingredient_id text not null,
  product_id text not null references public.rewe_catalog_products(id),
  fingerprint text not null,
  status text not null check (status in ('pending','approved','rejected')),
  updated_at timestamptz not null default now(),
  primary key (ingredient_id, product_id)
);
create table public.rewe_catalog_snapshots (
  market_id text not null,
  service text not null check (service in ('pickup','delivery')),
  payload jsonb not null,
  published_at timestamptz not null default now(),
  primary key (market_id, service)
);
create table public.rewe_catalog_jobs (
  id uuid primary key default gen_random_uuid(),
  market_id text not null check (market_id ~ '^[0-9]{3,12}$'),
  service text not null check (service in ('pickup','delivery')),
  market jsonb not null,
  requested_by uuid references auth.users(id) on delete set null,
  status text not null default 'queued' check (status in ('queued','running','ready','partial','failed')),
  progress jsonb,
  attempts int not null default 0,
  requests int not null default 0,
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  lease_until timestamptz
);
create unique index rewe_one_active_import on public.rewe_catalog_jobs(market_id, service) where status in ('queued','running');
create index rewe_job_queue on public.rewe_catalog_jobs(status, updated_at);

-- Service-only storage. Browsers read a validated snapshot through the Edge
-- Function; they cannot modify product prices or initiate provider requests.
alter table public.rewe_catalog_products enable row level security;
alter table public.rewe_catalog_price_history enable row level security;
alter table public.rewe_ingredient_products enable row level security;
alter table public.rewe_catalog_snapshots enable row level security;
alter table public.rewe_catalog_jobs enable row level security;
revoke all on public.rewe_catalog_products, public.rewe_catalog_price_history,
  public.rewe_ingredient_products, public.rewe_catalog_snapshots, public.rewe_catalog_jobs from anon, authenticated;
grant all on public.rewe_catalog_products, public.rewe_catalog_price_history,
  public.rewe_ingredient_products, public.rewe_catalog_snapshots, public.rewe_catalog_jobs to service_role;
grant usage, select on sequence public.rewe_catalog_price_history_id_seq to service_role;

create function public.request_rewe_catalog(p_market jsonb, p_service text, p_user uuid)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare existing uuid;
begin
  if p_user is null or p_market->>'id' !~ '^[0-9]{3,12}$' or p_market->>'retailer' <> 'rewe'
    or p_service not in ('pickup','delivery') then raise exception 'invalid_request'; end if;
  perform pg_advisory_xact_lock(hashtext('rewe-catalog-request'));
  select id into existing from public.rewe_catalog_jobs where market_id = p_market->>'id' and service = p_service
    and status in ('queued','running') limit 1;
  if existing is not null then return existing; end if;
  select id into existing from public.rewe_catalog_jobs where market_id = p_market->>'id' and service = p_service
    and created_at > now() - interval '24 hours' order by created_at desc limit 1;
  if existing is not null then return existing; end if;
  if (select count(*) from public.rewe_catalog_jobs where requested_by = p_user and created_at > now() - interval '1 day') >= 2
     or (select count(*) from public.rewe_catalog_jobs where created_at > now() - interval '1 day') >= 10 then
    raise exception 'catalog_daily_limit';
  end if;
  insert into public.rewe_catalog_jobs(market_id,service,market,requested_by)
    values(p_market->>'id',p_service,p_market,p_user) returning id into existing;
  return existing;
end $$;

create function public.claim_rewe_catalog_job()
returns setof public.rewe_catalog_jobs language plpgsql security definer set search_path = public, pg_temp as $$
begin
  return query
    update public.rewe_catalog_jobs set status='running', lease_until=now()+interval '10 minutes', updated_at=now()
    where id = (select id from public.rewe_catalog_jobs where status='queued'
      or (status='running' and lease_until < now()) order by updated_at limit 1 for update skip locked)
    returning *;
end $$;

create function public.publish_rewe_catalog(p_payload jsonb)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare mid text := p_payload->'market'->>'id'; svc text := p_payload->>'service'; stamp timestamptz;
begin
  if mid is null or mid !~ '^[0-9]{3,12}$' or p_payload->'market'->>'retailer' <> 'rewe'
    or svc not in ('pickup','delivery') or jsonb_typeof(p_payload->'products') <> 'array'
    or jsonb_array_length(p_payload->'products') > 10000 or octet_length(p_payload::text) > 16000000 then
    raise exception 'invalid_catalog'; end if;
  stamp := (p_payload->>'fetched_at')::timestamptz;
  if stamp > now()+interval '5 minutes' then raise exception 'invalid_catalog_date'; end if;
  if exists(select 1 from jsonb_array_elements(p_payload->'products') p where p->>'market_id' is distinct from mid
    or p->>'service' is distinct from svc or p->>'id' !~ '^[0-9]{3,14}$') then raise exception 'catalog_scope_mismatch'; end if;
  perform pg_advisory_xact_lock(hashtext('rewe-catalog-'||mid||'-'||svc));
  if exists(select 1 from public.rewe_catalog_snapshots where market_id=mid and service=svc and published_at>stamp) then
    raise exception 'older_catalog_snapshot'; end if;
  insert into public.rewe_catalog_products(id,data,updated_at)
    select p->>'id',p,stamp from jsonb_array_elements(p_payload->'products') p where true
    on conflict(id) do update set data=excluded.data,updated_at=excluded.updated_at
      where public.rewe_catalog_products.updated_at <= excluded.updated_at;
  insert into public.rewe_catalog_price_history(product_id,market_id,service,observed_at,data)
    select p->>'id',mid,svc,(p->>'observed_at')::timestamptz,p from jsonb_array_elements(p_payload->'products') p where true
    on conflict do nothing;
  insert into public.rewe_ingredient_products(ingredient_id,product_id,fingerprint,status,updated_at)
    select m->>'ingredient_id',m->>'product_id',m->>'fingerprint',m->>'status',stamp
      from jsonb_array_elements(p_payload->'mappings') m where true
    on conflict(ingredient_id,product_id) do update set fingerprint=excluded.fingerprint,
      status=case when excluded.status in ('approved','rejected') then excluded.status
        when public.rewe_ingredient_products.fingerprint=excluded.fingerprint
        and public.rewe_ingredient_products.status in ('approved','rejected') then public.rewe_ingredient_products.status else excluded.status end,
      updated_at=excluded.updated_at;
  -- The snapshot and history are committed together. Failed imports leave the
  -- last published snapshot untouched, with its original observation times.
  insert into public.rewe_catalog_snapshots(market_id,service,payload,published_at)
    values(mid,svc,jsonb_set(p_payload,'{mappings}',coalesce((select jsonb_agg(to_jsonb(m)) from public.rewe_ingredient_products m
      where m.product_id in (select p->>'id' from jsonb_array_elements(p_payload->'products') p)),'[]'::jsonb)),stamp)
    on conflict(market_id,service) do update set payload=excluded.payload,published_at=excluded.published_at;
end $$;
create function public.refresh_rewe_catalog_jobs()
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform pg_advisory_xact_lock(hashtext('rewe-catalog-request'));
  insert into public.rewe_catalog_jobs(market_id,service,market)
    select s.market_id,s.service,s.payload->'market' from public.rewe_catalog_snapshots s
    where s.published_at < now()-interval '24 hours'
      and not exists(select 1 from public.rewe_catalog_jobs j where j.market_id=s.market_id and j.service=s.service
        and (j.status in ('queued','running') or j.created_at>now()-interval '24 hours'))
    order by s.published_at
    limit greatest(0,least(3,10-(select count(*) from public.rewe_catalog_jobs where created_at>now()-interval '24 hours')))
    on conflict do nothing;
end $$;
revoke all on function public.request_rewe_catalog(jsonb,text,uuid),public.claim_rewe_catalog_job(),public.publish_rewe_catalog(jsonb),public.refresh_rewe_catalog_jobs() from public,anon,authenticated;
grant execute on function public.request_rewe_catalog(jsonb,text,uuid),public.claim_rewe_catalog_job(),public.publish_rewe_catalog(jsonb),public.refresh_rewe_catalog_jobs() to service_role;
commit;

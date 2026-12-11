begin;
create table public.market_provider_cache (
  request_key text primary key check (request_key ~ '^v1:[a-z-]+:[a-z-]+:[a-f0-9]{64}$'),
  payload jsonb,
  cached_at timestamptz,
  expires_at timestamptz,
  lease_owner uuid,
  lease_until timestamptz,
  created_at timestamptz not null default now(),
  check (expires_at is null or (cached_at is not null and expires_at>cached_at))
);
create index market_provider_cache_expiry on public.market_provider_cache(expires_at);
alter table public.market_provider_cache enable row level security;
revoke all on public.market_provider_cache from anon,authenticated;
grant all on public.market_provider_cache to service_role;

create function public.claim_market_provider_cache(p_key text,p_owner uuid)
returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
declare claimed text;
begin
  if p_owner is null then raise exception 'cache_owner_required'; end if;
  insert into public.market_provider_cache(request_key,lease_owner,lease_until)
    values(p_key,p_owner,now()+interval '90 seconds')
  on conflict(request_key) do update set lease_owner=excluded.lease_owner,lease_until=excluded.lease_until
    where (public.market_provider_cache.expires_at is null or public.market_provider_cache.expires_at<=now())
      and (public.market_provider_cache.lease_until is null or public.market_provider_cache.lease_until<=now())
  returning request_key into claimed;
  return claimed is not null;
end $$;

create function public.save_market_provider_cache(p_key text,p_owner uuid,p_payload jsonb,p_cached_at timestamptz,p_expires_at timestamptz)
returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
declare saved text;
begin
  if p_expires_at<=p_cached_at or p_cached_at>now()+interval '5 minutes'
    or p_expires_at>now()+interval '8 days' or octet_length(p_payload::text)>2500000 then
    raise exception 'invalid_cache_record'; end if;
  update public.market_provider_cache set payload=p_payload,cached_at=p_cached_at,expires_at=p_expires_at,
    lease_owner=null,lease_until=null where request_key=p_key and lease_owner=p_owner returning request_key into saved;
  return saved is not null;
end $$;
create function public.release_market_provider_cache(p_key text,p_owner uuid)
returns void language sql security definer set search_path=public,pg_temp as $$
  update public.market_provider_cache set lease_owner=null,lease_until=null where request_key=p_key and lease_owner=p_owner;
$$;
create function public.trim_market_provider_cache() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  delete from public.market_provider_cache where (expires_at<now()-interval '7 days'
    or (expires_at is null and created_at<now()-interval '1 day'))
    and (lease_until is null or lease_until<now());
  return new;
end $$;
create trigger trim_market_provider_cache_after_write after insert or update on public.market_provider_cache
  for each statement execute function public.trim_market_provider_cache();
revoke all on function public.claim_market_provider_cache(text,uuid),public.save_market_provider_cache(text,uuid,jsonb,timestamptz,timestamptz),
  public.release_market_provider_cache(text,uuid),public.trim_market_provider_cache() from public,anon,authenticated;
grant execute on function public.claim_market_provider_cache(text,uuid),public.save_market_provider_cache(text,uuid,jsonb,timestamptz,timestamptz),
  public.release_market_provider_cache(text,uuid) to service_role;
commit;

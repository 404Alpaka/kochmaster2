-- Shared, server-only cache. Contains public market searches and offer records.
-- Provider keys and user account IDs never enter these records.
create table if not exists public.market_offer_cache (
  request_key text primary key check (length(request_key) <= 300),
  payload jsonb not null,
  cached_at timestamptz not null default now()
);
alter table public.market_offer_cache enable row level security;
revoke all on public.market_offer_cache from anon, authenticated;
grant all on public.market_offer_cache to service_role;
create index if not exists market_offer_cache_cached_at_idx on public.market_offer_cache(cached_at);

-- Bound persistent cache growth without an extra scheduled job.
create or replace function public.trim_market_offer_cache() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from public.market_offer_cache where cached_at < now() - interval '7 days';
  return new;
end;
$$;
revoke all on function public.trim_market_offer_cache() from public, anon, authenticated;
create trigger trim_market_offer_cache_after_write after insert or update on public.market_offer_cache
for each statement execute function public.trim_market_offer_cache();

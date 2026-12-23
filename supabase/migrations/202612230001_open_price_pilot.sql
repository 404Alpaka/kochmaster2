-- Geltow pilot. Open Prices / Open Food Facts (ODbL 1.0).
-- No receipts, user identifiers, proprietary prices or raw proofs in this feed.
begin;
create schema if not exists zutio_prices;
revoke all on schema zutio_prices from public, anon, authenticated;
create table if not exists zutio_prices.runs (
 request_id bigint primary key, started_at timestamptz not null default now(),
 finished_at timestamptz, status text not null default 'pending', row_count int
);
create table if not exists public.open_price_observations (
 source_id bigint primary key, ean text not null, observed_on date not null,
 cents int not null check(cents>0), store text not null, postcode text not null,
 location_id bigint not null, discounted boolean not null, checked_at timestamptz not null
);
alter table public.open_price_observations enable row level security;
revoke all on public.open_price_observations from public,anon,authenticated;
grant select on public.open_price_observations to anon,authenticated;
drop policy if exists open_prices_read on public.open_price_observations;
create policy open_prices_read on public.open_price_observations for select to anon,authenticated
 using (observed_on between current_date-90 and current_date and checked_at>now()-interval '48 hours');
create or replace function zutio_prices.enqueue() returns void language plpgsql
set search_path = '' as $$
begin
 perform pg_advisory_xact_lock(7261223001);
 if exists(select from zutio_prices.runs where started_at>now()-interval '23 hours') then return; end if;
 insert into zutio_prices.runs(request_id)
 select net.http_get(
  url:='https://prices.openfoodfacts.org/api/v1/prices?lat=52.36&lon=12.97&radius_km=25&currency=EUR&type=PRODUCT&duplicate_of__isnull=true&order_by=-date&size=100',
  headers:='{"User-Agent":"Zutio/1.0 (Geltow price pilot; xeujowhyrwymrgjvfjhz.supabase.co)","Accept":"application/json"}'::jsonb,
  timeout_milliseconds:=20000);
end $$;
create or replace function zutio_prices.collect() returns void language plpgsql
set search_path = '' as $$
declare j record; payload jsonb; n int;
begin
 for j in select r.request_id,r.started_at,h.status_code,h.content from zutio_prices.runs r
 left join net._http_response h on h.id=r.request_id where r.status='pending'
 and (h.id is not null or r.started_at<now()-interval '10 minutes') for update of r skip locked loop
 begin
  if j.status_code is distinct from 200 then raise exception 'request failed'; end if;
  payload:=j.content::jsonb;
  if jsonb_typeof(payload->'items') is distinct from 'array' or payload->>'total' is null then raise exception 'unexpected data'; end if;
  delete from public.open_price_observations;
  insert into public.open_price_observations(source_id,ean,observed_on,cents,store,postcode,location_id,discounted,checked_at)
  select (x->>'id')::bigint,x->>'product_code',(x->>'date')::date,round((x->>'price')::numeric*100)::int,
    left(coalesce(nullif(x#>>'{location,osm_name}',''),'Markt'),85),x#>>'{location,osm_address_postcode}',
    (x->>'location_id')::bigint,coalesce((x->>'price_is_discounted')::boolean,false),j.started_at
  from jsonb_array_elements(payload->'items') x
  where x->>'type'='PRODUCT' and x->>'currency'='EUR' and x->>'duplicate_of' is null
    and coalesce(x->>'price_per','UNIT')='UNIT' and x->>'location_id' ~ '^[0-9]+$'
    and (x->>'date')::date between current_date-90 and current_date
    and x->>'product_code' ~ '^([0-9]{8}|[0-9]{12,14})$'
    and public.valid_product_ean(x->>'product_code')
    and x#>>'{location,osm_address_postcode}' ~ '^[0-9]{5}$'
    and (x->>'price')::numeric between 0.01 and 10000
  limit 100;
  get diagnostics n = row_count;
  update zutio_prices.runs set finished_at=now(),row_count=n,
    status=case when (payload->>'total')::int>100 then 'partial' else 'ok' end where request_id=j.request_id;
 exception when others then
  update zutio_prices.runs set finished_at=now(),status='error:'||coalesce(j.status_code::text,'timeout')||':'||sqlstate where request_id=j.request_id;
 end;
 end loop;
 delete from zutio_prices.runs where started_at<now()-interval '90 days';
end $$;
revoke all on function zutio_prices.enqueue(),zutio_prices.collect() from public,anon,authenticated;
select cron.schedule('zutio-open-prices-25km','10 2 * * *','select zutio_prices.enqueue()');
select cron.schedule('zutio-open-prices-collect','13,25 2 * * *','select zutio_prices.collect()');
select zutio_prices.enqueue();
commit;

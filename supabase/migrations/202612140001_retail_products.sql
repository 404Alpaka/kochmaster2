begin;
-- Only curated public metadata belongs here. User corrections remain in
-- user_preferences and never populate this table automatically.
create function public.valid_product_ean(code text) returns boolean
language sql immutable strict set search_path = '' as $$
 select case when code ~ '^([0-9]{8}|[0-9]{12,14})$' and code !~ '^0+$' then
   (select sum(substr(code,i,1)::int * case when (length(code)-i)%2=1 then 3 else 1 end)
    from generate_series(1,length(code)) i) % 10 = 0 else false end
$$;
create table public.retail_products (
 id uuid primary key default gen_random_uuid(),
 retailer text not null check(retailer in ('REWE','EDEKA','LIDL','ALDI','KAUFLAND')),
 label text not null check(length(trim(label)) between 2 and 120 and label !~ '[[:cntrl:]]'),
 label_key text generated always as (trim(regexp_replace(
   replace(replace(replace(replace(lower(label),'ä','ae'),'ö','oe'),'ü','ue'),'ß','ss'),
   '[^a-z0-9]+',' ','g'))) stored,
 ingredient_id text not null references public.ingredients(id),
 ean text check(public.valid_product_ean(ean)),
 pack_quantity numeric check(pack_quantity > 0 and pack_quantity <= 100000),
 pack_unit text check(pack_unit in ('g','ml','Stück')),
 approved boolean not null default false,
 check((pack_quantity is null)=(pack_unit is null)),
 check(pack_unit <> 'Stück' or trunc(pack_quantity)=pack_quantity),
 check(length(label_key)>0),
 unique(retailer,label_key)
);
create index retail_products_ean on public.retail_products(ean) where approved;
alter table public.retail_products enable row level security;
revoke all on public.retail_products from public,anon,authenticated;
grant select on public.retail_products to anon,authenticated;
grant insert,update,delete on public.retail_products to authenticated;
grant all on public.retail_products to service_role;
create policy read_approved on public.retail_products for select to anon,authenticated using(approved);
create policy review_products on public.retail_products for all to authenticated
 using((select public.is_recipe_admin())) with check((select public.is_recipe_admin()));

-- Import only uniquely reviewed and unchanged REWE products as drafts.
-- REWE product IDs are not barcodes.
insert into public.retail_products(retailer,label,ingredient_id,pack_quantity,pack_unit)
select 'REWE',p.data->>'name',m.ingredient_id,
 case when q.ok then (p.data->>'pack_quantity')::numeric end,
 case when q.ok then p.data->>'pack_unit' end
from public.rewe_catalog_products p
join public.rewe_ingredient_products m on m.product_id=p.id and m.fingerprint=p.data->>'fingerprint'
join public.ingredients i on i.id=m.ingredient_id
cross join lateral (select case when p.data->>'pack_unit' in ('g','ml') and
  p.data->>'pack_quantity' ~ '^[0-9]{1,5}([.][0-9]+)?$'
  then (p.data->>'pack_quantity')::numeric > 0 else false end ok) q
where m.status='approved' and length(trim(p.data->>'name')) between 2 and 120
  and p.data->>'name' ~ '[a-zA-Z0-9]' and p.data->>'name' !~ '[[:cntrl:]]'
  and not exists(select 1 from public.rewe_ingredient_products other
    where other.product_id=p.id and other.ingredient_id<>m.ingredient_id and other.status='approved')
order by p.id on conflict do nothing;
commit;

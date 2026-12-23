begin;
-- Observed online prices only. No branch, guaranteed regular price or promotion.
create table public.retail_reference_prices (
  retailer text not null,
  country text not null check (country='DE'),
  product text not null,
  pack_quantity integer not null check (pack_quantity > 0),
  pack_unit text not null check(pack_unit in ('g','ml')),
  price_cents integer not null check(price_cents > 0),
  currency text not null check(currency='EUR'),
  observed_on date not null,
  source_url text not null check(source_url like 'https://%'),
  ingredient_names text[] not null,
  primary key (retailer,country,product,pack_quantity,pack_unit,observed_on,source_url)
);
alter table public.retail_reference_prices enable row level security;
revoke all on public.retail_reference_prices from public,anon,authenticated;
grant select on public.retail_reference_prices to anon,authenticated;
grant all on public.retail_reference_prices to service_role;
create policy read_reference_prices on public.retail_reference_prices
  for select to anon,authenticated using (observed_on <= current_date);

insert into public.retail_reference_prices
(retailer,country,product,pack_quantity,pack_unit,price_cents,currency,observed_on,source_url,ingredient_names)
select 'REWE','DE',product,qty,unit,cents,'EUR',date '2026-12-23',
 'https://supermarktpreise.com/preise/'||slug||'/rewe/',names
from (values
 ('ja! Markenbutter mild gesäuert',250,'g',99,'butter',array['butter','markenbutter']),
 ('ja! Irische Butter aus Weidemilch',250,'g',179,'butter',array['irische butter','weidebutter']),
 ('ja! H-Milch 1,5 %',1000,'ml',85,'h-milch',array['fettarme milch','milch 1,5 %','h-milch 1,5 %']),
 ('ja! H-Vollmilch 3,5 %',1000,'ml',95,'h-milch',array['milch','vollmilch','h-vollmilch','vollmilch 3,5 %']),
 ('ja! Spaghetti',500,'g',59,'spaghetti',array['spaghetti']),
 ('ja! Dinkel-Spaghetti',500,'g',129,'spaghetti',array['dinkelspaghetti','dinkel-spaghetti']),
 ('ja! Parboiled Spitzenreis Langkornreis',1000,'g',139,'reis',array['reis','langkornreis','parboiled reis']),
 ('ja! Jasmin Reis',1000,'g',199,'reis',array['jasminreis','jasmin reis']),
 ('ja! Weizenmehl Type 405',1000,'g',59,'mehl',array['mehl','weizenmehl','weizenmehl type 405']),
 ('ja! Raffinade-Zucker',1000,'g',99,'zucker',array['zucker','raffinadezucker','haushaltszucker']),
 ('ja! Würfelzucker',1000,'g',139,'zucker',array['würfelzucker'])
) as data(product,qty,unit,cents,slug,names);
commit;
select count(*) as products, sum(price_cents) as cents, count(distinct source_url) as sources
from public.retail_reference_prices where retailer='REWE' and observed_on=date '2026-12-23';

-- Compact ODbL 1.0 projection for the app. Full source rows in zutio_open_food_prices.
begin;
create view public.zutio_open_estimates as
with latest as (
 select distinct on (ean) lower(trim(product)) as name,qty,unit,cents,observed
 from zutio_prices.de_prices
 where observed between current_date-90 and current_date
 order by ean,observed desc,id desc
), normalized as (
 select regexp_replace(name,'^(bio[ -]+|ja! |rewe beste wahl )+','') as ingredient,
 qty,unit,cents,observed from latest
)
select 'Vorino' as source, snapshot as data from zutio_prices.vorino
union all
select 'Open Prices',jsonb_build_object('name',ingredient,'qty',qty,'unit',unit,
 'cents',percentile_cont(0.5) within group(order by cents),'date',max(observed),'products',count(*))
from normalized where length(ingredient) between 2 and 64 group by ingredient,qty,unit;
revoke all on public.zutio_open_estimates from public,anon,authenticated;
grant select on public.zutio_open_estimates to anon,authenticated;
commit;
select count(*) estimates from public.zutio_open_estimates;

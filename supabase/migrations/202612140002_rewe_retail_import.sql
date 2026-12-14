begin;
-- Same key as retail_products.label_key and Dart productKey.
create or replace function public.rewe_receipt_key(label text) returns text
language sql immutable strict set search_path = '' as $$
 select trim(regexp_replace(
   replace(replace(replace(replace(lower(label),'ä','ae'),'ö','oe'),'ü','ue'),'ß','ss'),
   '[^a-z0-9]+',' ','g'))
$$;

-- Re-evaluate the whole group for every affected name across all markets.
create index if not exists rewe_receipt_names on public.rewe_catalog_products
  (public.rewe_receipt_key(data->>'name'));
create index if not exists rewe_receipt_mapping on public.rewe_ingredient_products(product_id,fingerprint);

create or replace function public.import_rewe_retail(names text[] default null)
returns integer language plpgsql security invoker set search_path = '' as $$
declare added integer;
begin
 with products as (
   select p.id, trim(p.data->>'name') label,
     public.rewe_receipt_key(p.data->>'name') k,
     case when public.valid_product_ean(p.data->>'gtin') then p.data->>'gtin' end ean,
     case when p.data->>'pack_unit' in ('g','ml','Stück')
       and p.data->>'pack_quantity' ~ '^[0-9]{1,5}([.][0-9]{1,6})?$'
       then (p.data->>'pack_quantity')::numeric end qty,
     p.data->>'pack_unit' unit,
     case when count(distinct m.ingredient_id) filter(where m.status='approved')=1
       then min(m.ingredient_id) filter(where m.status='approved')
       when count(distinct m.ingredient_id)=1 then min(m.ingredient_id) end ingredient
   from public.rewe_catalog_products p
   left join public.rewe_ingredient_products m on m.product_id=p.id
     and m.fingerprint=p.data->>'fingerprint' and m.status in ('pending','approved')
   where (names is null or public.rewe_receipt_key(p.data->>'name')=any(names))
     and length(trim(p.data->>'name')) between 2 and 120
     and p.data->>'name' !~ '[[:cntrl:]]'
   group by p.id
 ), grouped as (
   select k,min(label) label,min(ingredient) ingredient,
     case when count(distinct ean)=1 and count(ean)=count(*) then min(ean) end ean,
     case when count(qty)=count(*) and min(qty)=max(qty) and min(qty)>0
       and min(unit)=max(unit) and (min(unit)<>'Stück' or trunc(min(qty))=min(qty))
       then min(qty) end qty,min(unit) unit
   from products where k<>''
   group by k having count(ingredient)=count(*) and count(distinct ingredient)=1
 )
 insert into public.retail_products(retailer,label,ingredient_id,ean,pack_quantity,pack_unit,approved)
 select 'REWE',g.label,i.id,g.ean,g.qty,case when g.qty is not null then g.unit end,false
 from grouped g join public.ingredients i on i.id=g.ingredient
 order by g.k on conflict(retailer,label_key) do nothing;
 get diagnostics added = row_count;
 return added;
end $$;
revoke all on function public.import_rewe_retail(text[]) from public,anon,authenticated;
grant execute on function public.import_rewe_retail(text[]) to service_role;

create or replace function public.rewe_retail_after_snapshot() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
 perform public.import_rewe_retail(array(
   select distinct public.rewe_receipt_key(p->>'name')
   from jsonb_array_elements(new.payload->'products') p
 ));
 return new;
exception when others then
 -- A retail import failure must not discard an otherwise valid price snapshot.
 raise warning 'REWE retail import failed [%]',sqlstate;
 return new;
end $$;
revoke all on function public.rewe_retail_after_snapshot() from public,anon,authenticated;
drop trigger if exists rewe_retail_sync on public.rewe_catalog_snapshots;
create trigger rewe_retail_sync after insert or update of payload on public.rewe_catalog_snapshots
 for each row execute function public.rewe_retail_after_snapshot();
select public.import_rewe_retail() as neue_entwuerfe;
-- Receipt aliases from the existing ingredient dictionary. No customer,
-- purchase, price, barcode or inferred pack information is stored here.
with aliases(label,target) as (values
 ('BANANE CHIQUITA','Banane'),('HEIDELBEEREN','Heidelbeeren'),
 ('HIMBEERE','Himbeeren'),('HIMBEEREN','Himbeeren'),
 ('IRISCHE BUTTER','Butter'),('JA! SCHLAGSAHNE','Schlagsahne'),
 ('KIWI GRUEN','Kiwi'),('MASCARPONE 40%','Mascarpone'),
 ('RD-HACKFLEISCH','Rinderhackfleisch, roh'),
 ('SALA.CACCIATORA','Salami'),('SALAMI TRUEFFEL','Salami'),
 ('TOMATE MINI RIS','Tomaten')
)
insert into public.retail_products(retailer,label,ingredient_id,approved)
select 'REWE',a.label,min(i.id),false
from aliases a join public.ingredients i
 on public.rewe_receipt_key(i.name)=public.rewe_receipt_key(a.target)
where not exists(select from public.rewe_catalog_products p
 where public.rewe_receipt_key(p.data->>'name')=public.rewe_receipt_key(a.label))
group by a.label having count(*)=1
on conflict(retailer,label_key) do nothing;
commit;
select (select count(*) from public.rewe_catalog_products) as rewe_quellprodukte,
 count(*) filter(where not approved) as entwuerfe,
 count(*) filter(where approved) as freigegeben
from public.retail_products where retailer='REWE';

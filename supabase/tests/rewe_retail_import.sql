begin;
insert into public.ingredients(id,name) values('import-a','Import A'),('import-b','Import B');
insert into public.rewe_catalog_products(id,data) values
 ('998877661','{"name":"Import-A","fingerprint":"f","gtin":"4006381333931","pack_quantity":250,"pack_unit":"g"}'),
 ('998877662','{"name":"Import-B","fingerprint":"f"}'),
 ('998877663','{"name":"Import-C","fingerprint":"new"}'),
 ('998877664','{"name":"Import-D","fingerprint":"f"}'),
 ('998877665','{"name":"Import-E","fingerprint":"f","gtin":"4006381333932","pack_quantity":1.5,"pack_unit":"Stück"}');
insert into public.rewe_ingredient_products(ingredient_id,product_id,fingerprint,status) values
 ('import-a','998877661','f','pending'),
 ('import-b','998877662','f','pending'),('import-a','998877662','f','pending'),
 ('import-a','998877663','old','approved'),('import-a','998877664','f','rejected'),
 ('import-b','998877665','f','approved');
insert into public.rewe_catalog_snapshots(market_id,service,payload)
 values('998877661','pickup','{"products":[{"name":"Import-A"}]}');
do $$
begin
 if not exists(select from public.retail_products where label='Import-A' and not approved
   and ean='4006381333931' and pack_quantity=250 and pack_unit='g') then raise exception 'trigger failed'; end if;
 if exists(select from public.retail_products where label='Import-E') then raise exception 'scope failed'; end if;
 update public.retail_products set approved=true,pack_quantity=500 where label='Import-A';
 perform public.import_rewe_retail();
 if not exists(select from public.retail_products where label='Import-E' and not approved
   and ean is null and pack_quantity is null and pack_unit is null) then raise exception 'invalid metadata'; end if;
 if exists(select from public.retail_products where label in ('Import-B','Import-C','Import-D')) then raise exception 'ambiguous, stale or rejected'; end if;
 if not exists(select from public.retail_products where label='Import-A' and approved and pack_quantity=500)
   or public.import_rewe_retail()<>0 then raise exception 'repeat import'; end if;
 if has_function_privilege('authenticated','public.import_rewe_retail(text[])','execute')
   or has_function_privilege('anon','public.import_rewe_retail(text[])','execute') then raise exception 'unsafe access'; end if;
end $$;
rollback;

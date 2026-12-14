begin;
insert into public.ingredients(id,name) values('retail-contract-test','Prüfzutat');
insert into public.retail_products(retailer,label,ingredient_id,ean,pack_quantity,pack_unit)
values('ALDI','PRÜF-ARTIKEL','retail-contract-test','4006381333931',250,'g');
do $$
begin
  begin
    insert into public.retail_products(retailer,label,ingredient_id,ean)
    values('ALDI','Bad EAN','retail-contract-test','4006381333932');
    raise exception 'invalid barcode accepted';
  exception when check_violation then null; end;
  begin
    insert into public.retail_products(retailer,label,ingredient_id)
    values('ALDI','pruef artikel','retail-contract-test');
    raise exception 'duplicate accepted';
  exception when unique_violation then null; end;
end $$;
set local role anon;
do $$
begin
  if exists(select from public.retail_products where ingredient_id='retail-contract-test') then raise exception 'draft visible'; end if;
  begin
    update public.retail_products set approved=true where ingredient_id='retail-contract-test';
    raise exception 'anonymous update allowed';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role authenticated;
do $$
begin
  update public.retail_products set approved=true where ingredient_id='retail-contract-test';
  if found then raise exception 'non-admin updated product'; end if;
  begin
    insert into public.retail_products(retailer,label,ingredient_id,approved)
    values('LIDL','Test','retail-contract-test',true);
    raise exception 'non-admin insert allowed';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
update public.retail_products set approved=true where ingredient_id='retail-contract-test';
set local role anon;
do $$
begin
  if not exists(select from public.retail_products where ingredient_id='retail-contract-test') then raise exception 'approved product invisible'; end if;
end $$;
rollback;

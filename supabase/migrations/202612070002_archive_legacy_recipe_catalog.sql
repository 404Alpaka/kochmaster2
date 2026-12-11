-- Keep public.recipes authoritative; retain the complete old import privately.
-- No recipe IDs, ingredients, cooking steps, plans, photos or RPCs are replaced.
begin;
set local lock_timeout = '10s';
set local timezone = 'UTC';
select pg_advisory_xact_lock(hashtext('archive_legacy_recipe_catalog_20261207'));

alter table public.recipes
  add column if not exists description text,
  add column if not exists source_metadata jsonb;

create schema if not exists recipe_archive;
revoke all on schema recipe_archive from public,anon,authenticated;
create table if not exists recipe_archive.catalog_archive_batches (
  batch text primary key,
  archived_at timestamptz not null default now(),
  recipe_count integer not null,
  ingredient_count integer not null,
  step_count integer not null,
  recipe_id_mapping jsonb not null,
  source_hashes jsonb not null
);
alter table recipe_archive.catalog_archive_batches enable row level security;
revoke all on recipe_archive.catalog_archive_batches from public,anon,authenticated;

do $archive$
declare
  batch_key constant text := 'legacy_recipe_catalog_20261207';
  table_name text;
  public_count integer := 0;
  archived_count integer := 0;
  recipe_count integer;
  ingredient_count integer;
  step_count integer;
  id_mapping jsonb;
  source_hashes jsonb;
  preserved_catalog jsonb;
  preserved_ingredients jsonb;
begin
  foreach table_name in array array['km_recipes','km_recipe_ingredients','km_recipe_steps'] loop
    if to_regclass('public.'||table_name) is not null then public_count:=public_count+1; end if;
    if to_regclass('recipe_archive.'||table_name) is not null then archived_count:=archived_count+1; end if;
  end loop;
  if public_count=0 and archived_count=0 then
    -- Fresh installations never had these manually imported km_* tables.
    raise notice 'No legacy import exists; the current catalog is already authoritative.';
    return;
  end if;
  if public_count=0 and archived_count=3 and exists(
    select 1 from recipe_archive.catalog_archive_batches where batch=batch_key
  ) then
    raise notice 'Legacy import already archived; later recipe edits are preserved.';
    return;
  end if;
  if public_count<>3 or archived_count<>0 then
    raise exception 'Unexpected or partially archived legacy catalog; no tables were moved';
  end if;

  lock table public.recipes,public.recipe_ingredients,public.ingredients in share row exclusive mode;
  lock table public.km_recipes,public.km_recipe_ingredients,public.km_recipe_steps in access exclusive mode;

  -- Abort rather than break another database consumer of the old names.
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname not in ('pg_catalog','information_schema')
      and p.prosrc ~* '\m(km_recipes|km_recipe_ingredients|km_recipe_steps)\M')
    or exists(select 1 from pg_views where definition ~* '\m(km_recipes|km_recipe_ingredients|km_recipe_steps)\M')
    or exists(select 1 from pg_matviews where definition ~* '\m(km_recipes|km_recipe_ingredients|km_recipe_steps)\M') then
    raise exception 'A database function or view still uses the legacy catalog';
  end if;
  if exists(select 1 from pg_constraint where contype='f'
    and confrelid in ('public.km_recipes'::regclass,'public.km_recipe_ingredients'::regclass,'public.km_recipe_steps'::regclass)
    and conrelid not in ('public.km_recipes'::regclass,'public.km_recipe_ingredients'::regclass,'public.km_recipe_steps'::regclass)) then
    raise exception 'An external table still references the legacy catalog';
  end if;

  select count(*) into recipe_count from public.km_recipes;
  select count(*) into ingredient_count from public.km_recipe_ingredients;
  select count(*) into step_count from public.km_recipe_steps;
  if recipe_count<>50 or ingredient_count<>309 or step_count<>150 then
    raise exception 'Legacy catalog differs from the reviewed 50/309/150 records';
  end if;
  if exists(select 1 from public.km_recipes k where
    (select count(*) from public.recipes r where lower(btrim(r.name))=lower(btrim(k.title))
      and r.image_url=k.image_url and r.is_published and r.deleted_at is null)<>1) then
    raise exception 'Every legacy recipe must match exactly one current published recipe by name and image';
  end if;
  select jsonb_object_agg(k.id::text,r.id) into id_mapping
    from public.km_recipes k join public.recipes r on lower(btrim(r.name))=lower(btrim(k.title))
      and r.image_url=k.image_url and r.is_published and r.deleted_at is null;
  if (select count(distinct value) from jsonb_each_text(id_mapping))<>recipe_count then
    raise exception 'Legacy recipes do not map to distinct current IDs';
  end if;
  if exists(select 1 from public.recipes r join jsonb_each_text(id_mapping) m on r.id=m.value
    where r.source_metadata is not null and (jsonb_typeof(r.source_metadata)<>'object'
      or r.source_metadata ? 'legacy_km_20261119')) then
    raise exception 'Existing import metadata requires review before merging';
  end if;

  select jsonb_agg(to_jsonb(r)-'description'-'source_metadata' order by r.id)
    into preserved_catalog from public.recipes r;
  select jsonb_agg(to_jsonb(ri) order by ri.recipe_id,ri.ingredient_id,ri.unit)
    into preserved_ingredients from public.recipe_ingredients ri;
  select jsonb_build_object(
    'km_recipes',md5((select jsonb_agg(to_jsonb(k) order by k.id)::text from public.km_recipes k)),
    'km_recipe_ingredients',md5((select jsonb_agg(to_jsonb(i) order by i.recipe_id,i.position)::text from public.km_recipe_ingredients i)),
    'km_recipe_steps',md5((select jsonb_agg(to_jsonb(s) order by s.recipe_id,s.step_number)::text from public.km_recipe_steps s))
  ) into source_hashes;

  update public.recipes r set
    description=case when nullif(btrim(r.description),'') is null
      then nullif(btrim(k.description),'') else r.description end,
    source_metadata=coalesce(r.source_metadata,'{}'::jsonb)||jsonb_build_object(
      'legacy_km_20261119',jsonb_build_object(
        'review_status','historical_unverified',
        'original_id',k.id,'slug',k.slug,'category',k.category,'tags',k.tags,
        'prep_time_minutes',k.prep_time_minutes,'cook_time_minutes',k.cook_time_minutes,
        'total_time_minutes',k.total_time_minutes,'original_servings',k.servings,
        'image_path',k.image_path,'created_at',k.created_at))
    from public.km_recipes k where r.id=id_mapping->>k.id::text;

  -- SET SCHEMA retains rows, indexes, constraints and FK identities.
  alter table public.km_recipes set schema recipe_archive;
  alter table public.km_recipe_ingredients set schema recipe_archive;
  alter table public.km_recipe_steps set schema recipe_archive;
  alter table recipe_archive.km_recipes enable row level security;
  alter table recipe_archive.km_recipe_ingredients enable row level security;
  alter table recipe_archive.km_recipe_steps enable row level security;
  revoke all on recipe_archive.km_recipes,recipe_archive.km_recipe_ingredients,
    recipe_archive.km_recipe_steps from public,anon,authenticated;

  if source_hashes<>jsonb_build_object(
    'km_recipes',md5((select jsonb_agg(to_jsonb(k) order by k.id)::text from recipe_archive.km_recipes k)),
    'km_recipe_ingredients',md5((select jsonb_agg(to_jsonb(i) order by i.recipe_id,i.position)::text from recipe_archive.km_recipe_ingredients i)),
    'km_recipe_steps',md5((select jsonb_agg(to_jsonb(s) order by s.recipe_id,s.step_number)::text from recipe_archive.km_recipe_steps s))
  ) then raise exception 'Archive content differs from original import'; end if;
  if preserved_catalog is distinct from (select jsonb_agg(to_jsonb(r)-'description'-'source_metadata' order by r.id) from public.recipes r)
    or preserved_ingredients is distinct from (select jsonb_agg(to_jsonb(ri) order by ri.recipe_id,ri.ingredient_id,ri.unit) from public.recipe_ingredients ri) then
    raise exception 'Current recipe or ingredient data changed unexpectedly';
  end if;
  insert into recipe_archive.catalog_archive_batches(batch,recipe_count,ingredient_count,step_count,
    recipe_id_mapping,source_hashes) values(batch_key,recipe_count,ingredient_count,step_count,id_mapping,source_hashes);
end $archive$;

comment on schema recipe_archive is 'Historical recipe imports; not used by the app or exposed through the public Data API.';
comment on column public.recipes.description is 'Optional recipe description. Existing descriptions are preserved during legacy import consolidation.';
comment on column public.recipes.source_metadata is 'Historical import provenance only. Unreviewed legacy times and tags must not drive planning or dietary filters.';
notify pgrst,'reload schema';
commit;

select (select count(*) from public.recipes where is_published and deleted_at is null) as published_recipes,
  (select count(*) from public.recipes where source_metadata ? 'legacy_km_20261119') as merged_imports,
  (select count(*) from information_schema.tables where table_schema='public'
    and table_name in ('km_recipes','km_recipe_ingredients','km_recipe_steps')) as legacy_tables_in_public,
  (select count(*) from information_schema.tables where table_schema='recipe_archive'
    and table_name in ('km_recipes','km_recipe_ingredients','km_recipe_steps')) as archived_tables;

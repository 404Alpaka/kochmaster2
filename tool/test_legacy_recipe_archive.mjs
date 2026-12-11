import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const readJson=async path=>JSON.parse((await readFile(path,'utf8')).replace(/^\uFEFF/,''));
const legacy=await readJson('supabase/data/legacy_recipe_catalog_20261207.json');
const source=await readJson('supabase/data/recipe_enrichment_source_20261207.json');
const sql=await readFile('supabase/migrations/202612070002_archive_legacy_recipe_catalog.sql','utf8');
const db=new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema public,auth to anon,authenticated;
    grant execute on function auth.uid() to anon,authenticated;`);
  for(const name of ['202611160001_recipe_catalog.sql','202611160002_user_week_plans.sql',
    '202611160003_recipe_admin.sql','202611170001_recipe_planning_metadata.sql',
    '202611170002_recipe_images_and_step_links.sql','202611170003_account_data_and_households.sql',
    '202611180003_recipe_categories.sql','202611190004_more_recipe_categories.sql','202611190005_weekly_planner.sql']) {
    await db.exec(await readFile('supabase/migrations/'+name,'utf8'));
  }
  await db.exec(`alter table public.recipes add column calories_kcal_per_serving numeric,
    add column protein_g_per_serving numeric,add column carbs_g_per_serving numeric,
    add column fat_g_per_serving numeric,add column nutrition_is_estimated boolean default true;`);
  for(const row of source) {
    const {recipe_ingredients:items,...recipe}=row;
    const keys=Object.keys(recipe);
    await db.query(`insert into public.recipes(${keys.join(',')}) values(${keys.map((_,n)=>'$'+(n+1)).join(',')})`,Object.values(recipe));
    for(const i of items) {
      await db.query('insert into public.ingredients(id,name) values($1,$2) on conflict do nothing',[i.ingredient_id,i.ingredients.name]);
      await db.query('insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit,step_key) values($1,$2,$3,$4,$5)',
        [recipe.id,i.ingredient_id,i.quantity,i.unit,i.step_key??null]);
    }
  }
  await db.exec(await readFile('supabase/migrations/202612070001_complete_recipe_information.sql','utf8'));

  // Fresh databases without manually imported km_* tables also migrate cleanly.
  await db.exec(sql);
  assert.equal((await db.query('select count(*)::int as n from recipe_archive.catalog_archive_batches')).rows[0].n,0);
  await db.exec(`create table public.km_recipes (
    id uuid primary key,slug text,title text,category text,description text,servings integer,
    prep_time_minutes integer,cook_time_minutes integer,total_time_minutes integer,
    calories_kcal_per_serving numeric,protein_g_per_serving numeric,carbs_g_per_serving numeric,
    fat_g_per_serving numeric,nutrition_is_estimated boolean,allergens text[],tags text[],
    image_path text,image_url text,created_at timestamptz);
    create table public.km_recipe_ingredients (recipe_id uuid references public.km_recipes(id),
      position integer,name text,quantity numeric,unit text,primary key(recipe_id,position));
    create table public.km_recipe_steps (recipe_id uuid references public.km_recipes(id),
      step_number integer,instruction text,primary key(recipe_id,step_number));
    grant select on public.km_recipes,public.km_recipe_ingredients,public.km_recipe_steps to anon,authenticated;`);
  for(const [table,rows] of Object.entries(legacy)) {
    await db.query(`insert into public.${table} select * from jsonb_populate_recordset(null::public.${table},$1::jsonb)`,[JSON.stringify(rows)]);
  }
  const first=(await db.query('select id,name from public.recipes where name=$1',[legacy.km_recipes[0].title])).rows[0];
  const planOwner='22222222-2222-4222-8222-222222222222';
  await db.query('insert into auth.users(id) values($1)',[planOwner]);
  await db.query('insert into public.user_week_plans(user_id,week_start,meals,checked) values($1,$2,$3,$4)',
    [planOwner,'2026-12-07',JSON.stringify([{day:0,recipe_id:first.id,recipe:{id:first.id,name:first.name,notes:'Gespeicherte Rezeptkopie'}}]),JSON.stringify(['rice|g'])]);
  const plansBefore=(await db.query('select * from public.user_week_plans')).rows;
  await db.query('update public.recipes set description=$1,source_metadata=$2 where id=$3',
    ['Eigene Beschreibung',JSON.stringify({other_source:{keep:true}}),first.id]);
  const catalogBefore=(await db.query('select * from public.recipes order by id')).rows;
  const ingredientsBefore=(await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows;
  const legacyBefore={};
  for(const table of Object.keys(legacy)) legacyBefore[table]=(await db.query(`select * from public.${table} order by 1,2`)).rows;

  const expectRollback=async (setup,pattern,cleanup)=>{
    await db.exec(setup);
    await assert.rejects(db.exec(sql),pattern);
    await db.exec('rollback');
    assert.ok((await db.query("select to_regclass('public.km_recipes') as t")).rows[0].t);
    assert.equal((await db.query('select count(*)::int as n from recipe_archive.catalog_archive_batches')).rows[0].n,0);
    await db.exec(cleanup);
  };
  await expectRollback("update public.km_recipes set title=title||' changed' where slug='pesto-tagliatelle'",/exactly one/,
    "update public.km_recipes set title='Pesto-Tagliatelle' where slug='pesto-tagliatelle'");
  await expectRollback('create table public.external_legacy_reference(recipe_id uuid references public.km_recipes(id))',/external table/,
    'drop table public.external_legacy_reference');
  await expectRollback('create view public.legacy_consumer as select id from public.km_recipes',/function or view/,
    'drop view public.legacy_consumer');
  await expectRollback("create function public.legacy_consumer() returns bigint language plpgsql as $$ begin return (select count(*) from public.km_recipes); end $$",/function or view/,
    'drop function public.legacy_consumer()');

  await db.exec(sql);
  const catalogAfter=(await db.query('select * from public.recipes order by id')).rows;
  const omitExtras=r=>{const {description,source_metadata,...rest}=r;return rest;};
  assert.deepEqual(catalogAfter.map(omitExtras),catalogBefore.map(omitExtras));
  assert.deepEqual((await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows,ingredientsBefore);
  assert.deepEqual((await db.query('select * from public.user_week_plans')).rows,plansBefore);
  assert.equal(catalogAfter.filter(r=>r.source_metadata?.legacy_km_20261119).length,50);
  for(const row of catalogAfter.filter(r=>r.source_metadata?.legacy_km_20261119)) {
    assert.ok(row.description);
    const k=legacy.km_recipes.find(k=>k.id===row.source_metadata.legacy_km_20261119.original_id);
    assert.equal(row.source_metadata.legacy_km_20261119.prep_time_minutes,k.prep_time_minutes);
    assert.equal(row.source_metadata.legacy_km_20261119.cook_time_minutes,k.cook_time_minutes);
    assert.equal(row.source_metadata.legacy_km_20261119.review_status,'historical_unverified');
  }
  const preserved=catalogAfter.find(r=>r.id===first.id);
  assert.equal(preserved.description,'Eigene Beschreibung');
  assert.deepEqual(preserved.source_metadata.other_source,{keep:true});
  for(const table of Object.keys(legacy)) {
    assert.deepEqual((await db.query(`select * from recipe_archive.${table} order by 1,2`)).rows,legacyBefore[table]);
    assert.equal((await db.query('select to_regclass($1) as t',['public.'+table])).rows[0].t,null);
  }
  assert.equal((await db.query("select count(*)::int as n from pg_constraint where contype='f' and confrelid='recipe_archive.km_recipes'::regclass")).rows[0].n,2);
  assert.equal((await db.query('select count(*)::int as n from recipe_archive.catalog_archive_batches')).rows[0].n,1);
  // Reapplying never rewrites descriptions or other later catalogue edits.
  await db.query('update public.recipes set description=$1 where id=$2',['Spätere Bearbeitung',first.id]);
  await db.exec(sql);
  assert.equal((await db.query('select description from public.recipes where id=$1',[first.id])).rows[0].description,'Spätere Bearbeitung');
  for(const role of ['anon','authenticated']) {
    await db.exec('set role '+role);
    assert.equal((await db.query('select count(*)::int as n from public.recipes')).rows[0].n,88);
    for(const table of [...Object.keys(legacy),'catalog_archive_batches']) {
      await assert.rejects(db.query(`select * from recipe_archive.${table}`),/permission denied/);
    }
    await db.exec('reset role');
  }
  console.log('PASS: 50 recipes matched, 50 descriptions/import histories merged, 50/309/150 original records preserved in private archive, 88 public recipes unchanged, FK identities preserved, fresh setup, dependency rollback and idempotency verified.');
} catch(error) {console.error(error);process.exitCode=1;}
finally {await db.close();}

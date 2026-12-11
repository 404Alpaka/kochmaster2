import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const pack=JSON.parse(await readFile('supabase/data/zutio_recipes_20261207.json','utf8'));
const sql=await readFile('supabase/migrations/202612070006_zutio_recipe_expansion.sql','utf8');
const db=new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema public,auth to anon,authenticated;
    grant execute on function auth.uid() to anon,authenticated;`);
  for(const name of [
    '202611160001_recipe_catalog.sql','202611160002_user_week_plans.sql','202611160003_recipe_admin.sql',
    '202611170001_recipe_planning_metadata.sql','202611170002_recipe_images_and_step_links.sql',
    '202611170003_account_data_and_households.sql','202611180003_recipe_categories.sql',
    '202611190004_more_recipe_categories.sql','202611190005_weekly_planner.sql',
  ]) await db.exec(await readFile('supabase/migrations/'+name,'utf8'));
  let nutrition=await readFile('supabase/migrations/202612070001_complete_recipe_information.sql','utf8');
  const start=nutrition.indexOf('do $editorial$');
  const end=nutrition.indexOf('$editorial$;',start);
  assert(start>=0 && end>start);
  nutrition=nutrition.slice(0,start)+nutrition.slice(end+'$editorial$;'.length);
  await db.exec(nutrition);
  await db.exec(`alter table public.recipes add column description text, add column source_metadata jsonb,
    add column meal_types text[], add column adaptation_rules jsonb not null default '[]'::jsonb;
    alter table public.recipes add constraint recipe_meals_check check(meal_types <@ array['breakfast','lunch','dinner','snack','dessert']::text[]);`);
  for(const r of pack.expected_existing_recipes) await db.query(`insert into public.recipes(id,name,prep_minutes,servings,steps,is_published)
    values($1,$2,30,2,array['Bestehende Anleitung unverändert.'],true)`,[r.id,r.name]);
  const known=new Map(Object.values(pack.ingredient_identity).filter(i=>i.existing).map(i=>[i.id,i]));
  for(const i of known.values()) await db.query('insert into public.ingredients(id,name) values($1,$2)',[i.id,i.name]);
  const before=await db.query('select * from public.recipes order by id');
  const protectedSchema=async()=>await db.query(`select p.proname,pg_get_functiondef(p.oid) as body from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' order by p.proname,p.oid`);
  const schema=await protectedSchema();
  await db.exec(sql);
  const count=async()=> (await db.query("select count(*)::int as n from public.recipes where id like 'zutio-20261207-%'")).rows[0].n;
  assert.equal(await count(),120);
  assert.deepEqual((await db.query("select * from public.recipes where id not like 'zutio-20261207-%' order by id")).rows,before.rows);
  assert.deepEqual((await protectedSchema()).rows,schema.rows,'Import must not replace any functions');
  assert.equal((await db.query("select count(*)::int as n from public.recipes where id like 'zutio-%' and meal_types @> array['dinner']")).rows[0].n,100);
  const after=(await db.query('select * from public.recipes order by id')).rows;
  const quantities=(await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows;
  await db.exec(sql);
  assert.deepEqual((await db.query('select * from public.recipes order by id')).rows,after);
  assert.deepEqual((await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows,quantities);
  await db.query("update public.recipes set name='Eigene Bearbeitung',is_published=false,deleted_at=now() where id=$1",[pack.recipes[0].id]);
  await db.query('delete from public.recipe_ingredients where recipe_id=$1',[pack.recipes[0].id]);
  await db.exec(sql);
  assert.equal((await db.query('select name from public.recipes where id=$1',[pack.recipes[0].id])).rows[0].name,'Eigene Bearbeitung');
  assert.equal((await db.query('select count(*)::int as n from public.recipe_ingredients where recipe_id=$1',[pack.recipes[0].id])).rows[0].n,0);
  await db.exec("delete from public.recipes where id like 'zutio-20261207-%'");
  await db.query("insert into public.recipes(id,name,prep_minutes,servings,steps) values('duplicate-name',$1,10,2,array['Existing.'])",[pack.recipes[0].name]);
  await assert.rejects(db.exec(sql),/Recipe already exists under another ID/);
  await db.exec('rollback');
  assert.equal(await count(),0);
  await db.exec("delete from public.recipes where id='duplicate-name'");
  assert(pack.ingredient_identity.milk.existing);
  await db.query("update public.ingredients set name='Fremde Bearbeitung' where id=$1",[pack.ingredient_identity.milk.id]);
  await assert.rejects(db.exec(sql),/Ingredient changed since review/);
  await db.exec('rollback');
  assert.equal(await count(),0,'A conflict after earlier inserts must roll back the entire import');
  console.log('PASS: 120 inserts; exact dinner split; 88 existing rows and all RPCs unchanged; repeatable; editorial changes preserved; duplicate and ingredient conflicts fully rolled back.');
} finally { await db.close(); }

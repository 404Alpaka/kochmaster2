import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const db = new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema public,auth to anon,authenticated;
    grant execute on function auth.uid() to anon,authenticated;`);
  for (const name of [
    '202611160001_recipe_catalog.sql','202611160002_user_week_plans.sql',
    '202611160003_recipe_admin.sql','202611170001_recipe_planning_metadata.sql',
    '202611170002_recipe_images_and_step_links.sql','202611170003_account_data_and_households.sql',
    '202611180001_private_week_plan_revisions.sql','202611180002_customer_profiles.sql',
    '202611180003_recipe_categories.sql','202611190004_more_recipe_categories.sql',
    '202611190005_weekly_planner.sql','202611190006_planner_household_resources.sql',
    '202611250001_account_data_management.sql','202612020001_everyday_features.sql',
    '202612060001_receipt_budget.sql','202612070003_household_food_preferences.sql',
  ]) await db.exec(await readFile('supabase/migrations/'+name,'utf8'));
  const user = '11111111-1111-4111-8111-111111111111';
  await db.query('insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values($1,$2,now(),$3)',[user,'repair@example.com',JSON.stringify({first_name:'Repair',last_name:'Test'})]);
  await db.query("select set_config('request.jwt.claim.sub',$1,false)",[user]);
  await db.exec('set role authenticated');
  const household = (await db.query("select public.create_household('Repair test') as id")).rows[0].id;
  const original = {pantry:[{id:'keep',name:'Reis'}]};
  await db.query('select public.save_household_state($1,$2,0)',[household,JSON.stringify(original)]);
  const before = (await db.query('select data,revision from public.household_state where household_id=$1',[household])).rows[0];
  await db.exec('reset role; drop function public.validate_everyday_shopping(jsonb); set role authenticated;');
  const pending = {...before.data,shoppingPackageSizes:{rice:500}};
  await assert.rejects(db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify(pending),before.revision]),e=>e.code==='42883' && e.message.includes('validate_everyday_shopping'));
  assert.deepEqual((await db.query('select data,revision from public.household_state where household_id=$1',[household])).rows[0],before);
  await db.exec('reset role');
  const repair = await readFile('supabase/migrations/202612070005_repair_shopping_validation.sql','utf8');
  await db.exec(repair);
  await db.exec(repair);
  await db.exec('set role authenticated');
  assert.deepEqual((await db.query('select data,revision from public.household_state where household_id=$1',[household])).rows[0],before);
  await db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify(pending),before.revision]);
  const saved = (await db.query('select data,revision from public.household_state where household_id=$1',[household])).rows[0];
  assert.deepEqual(saved.data,pending);
  assert.equal(Number(saved.revision),Number(before.revision)+1);
  await assert.rejects(db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify({...pending,shoppingPackageSizes:{rice:-1}}),saved.revision]),/Invalid package size/);
  await assert.rejects(db.query('select public.validate_everyday_shopping($1)',['{}']),e=>e.code==='42501');
  await db.exec('reset role');
  for (const name of ['account_households.sql','everyday_features.sql','planner_household_resources.sql']) await db.exec(await readFile('supabase/tests/'+name,'utf8'));
  console.log('PASS: reproduced live 42883, repair is repeatable and preserves data/revisions, authenticated retry succeeds, invalid data and private helper calls stay blocked, existing household/shopping checks pass.');
} catch (error) {console.error(error);process.exitCode=1;}
finally {await db.close();}

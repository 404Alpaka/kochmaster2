import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';
const readJson=async p=>JSON.parse((await readFile(p,'utf8')).replace(/^\uFEFF/,''));
const source=await readJson('supabase/data/recipe_enrichment_source_20261207.json');
const pack=await readJson('supabase/data/household_recipe_features_20261207.json');
const schema=await readFile('supabase/migrations/202612070003_household_food_preferences.sql','utf8');
const seed=await readFile('supabase/migrations/202612070004_curated_meal_types_and_adaptations.sql','utf8');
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
    '202611180001_private_week_plan_revisions.sql','202611180002_customer_profiles.sql',
    '202611180003_recipe_categories.sql','202611190004_more_recipe_categories.sql',
    '202611190005_weekly_planner.sql','202611190006_planner_household_resources.sql',
    '202611250001_account_data_management.sql','202612020001_everyday_features.sql','202612060001_receipt_budget.sql']) {
    await db.exec(await readFile('supabase/migrations/'+name,'utf8'));
  }
  await db.exec(`alter table public.recipes add column calories_kcal_per_serving numeric,
    add column protein_g_per_serving numeric,add column carbs_g_per_serving numeric,
    add column fat_g_per_serving numeric,add column nutrition_is_estimated boolean default true;`);
  for(const row of source) {
    const {recipe_ingredients:items,...recipe}=row;const keys=Object.keys(recipe);
    await db.query(`insert into public.recipes(${keys.join(',')}) values(${keys.map((_,n)=>'$'+(n+1)).join(',')})`,Object.values(recipe));
    for(const i of items) {
      await db.query('insert into public.ingredients(id,name) values($1,$2) on conflict do nothing',[i.ingredient_id,i.ingredients.name]);
      await db.query('insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit,step_key) values($1,$2,$3,$4,$5)',
        [recipe.id,i.ingredient_id,i.quantity,i.unit,i.step_key??null]);
    }
  }
  await db.exec(await readFile('supabase/migrations/202612070001_complete_recipe_information.sql','utf8'));
  const before=(await db.query('select * from public.recipes order by id')).rows;
  await db.exec(schema);
  await db.exec("update public.recipes set name='Changed after review' where id='example-01'");
  await assert.rejects(db.exec(seed),/renamed since meal classification/);await db.exec('rollback');
  assert.equal((await db.query('select count(*)::int as n from public.recipes where meal_types is not null')).rows[0].n,0);
  await db.exec("update public.recipes set name='Tomaten-Spinat-Pasta' where id='example-01'");
  await db.exec(seed);
  const after=(await db.query('select * from public.recipes order by id')).rows;
  assert.deepEqual(after.map(({meal_types,adaptation_rules,...rest})=>rest),before);
  const published=after.filter(r=>r.is_published && !r.deleted_at);
  assert.equal(published.length,88);
  assert.equal(published.filter(r=>r.meal_types?.includes('dinner')).length,82);
  assert.equal(published.reduce((n,r)=>n+r.adaptation_rules.length,0),13);
  assert.ok(!published.find(r=>r.name==='Pancakes mit Beeren').meal_types.includes('dinner'));
  assert.ok(published.find(r=>r.name==='Herzhafte Gemüsepfannkuchen').meal_types.includes('dinner'));
  await db.exec(schema);await db.exec(seed);
  assert.deepEqual((await db.query('select * from public.recipes order by id')).rows,after);

  const admin='11111111-1111-4111-8111-111111111111', viewer='22222222-2222-4222-8222-222222222222', outsider='33333333-3333-4333-8333-333333333333';
  for(const [id,email] of [[admin,'a@example.test'],[viewer,'v@example.test'],[outsider,'o@example.test']]) {
    await db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3)',[id,email,JSON.stringify({first_name:'Test',last_name:'Person'})]);
  }
  await db.query("select set_config('request.jwt.claim.sub',$1,false)",[admin]);
  await db.exec('set role authenticated');
  const household=(await db.query("select public.create_household('Food planning test') as id")).rows[0].id;
  await db.exec('reset role');
  await db.query("insert into public.household_members(household_id,user_id,role) values($1,$2,'viewer')",[household,viewer]);
  const profile={name:'Anna',participates:true,confirmed:true,diet:'Ohne Einschränkung',exclusions:[],dislikes:['Tomaten'],likes:['Brokkoli']};
  const other={...profile,name:'Ben',dislikes:[],likes:[]};
  const settings={mode:'adapt',day_diners:{'2026-12-07':[admin],'2026-12-08':[admin,viewer],'2026-12-09':[]}};
  await db.exec('set role authenticated');
  let revision=Number((await db.query('select public.save_household_state($1,$2,$3) as revision',[household,
    JSON.stringify({householdDinerRules:{[admin]:profile,[viewer]:other},householdMealSettings:settings}),0])).rows[0].revision);
  assert.equal(revision,1);
  const {likes,dislikes,...legacyProfile}=profile;
  revision=Number((await db.query('select public.save_household_state($1,$2,$3) as revision',[household,
    JSON.stringify({householdDinerRules:{[admin]:legacyProfile,[viewer]:other}}),revision])).rows[0].revision);
  let stored=(await db.query('select data from public.household_state where household_id=$1',[household])).rows[0].data;
  assert.deepEqual(stored.householdMealSettings,settings);
  assert.deepEqual(stored.householdDinerRules[admin].dislikes,['Tomaten']);
  await assert.rejects(db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify({householdMealSettings:{mode:'unsafe',day_diners:{}}}),revision]),/Invalid household meal settings/);
  await assert.rejects(db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify({householdMealSettings:{mode:'adapt',day_diners:{'2026-12-07':[admin,admin]}}}),revision]),/Invalid daily diners/);
  await assert.rejects(db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify({recipeNotes:{secret:'do not share'}}),revision]),/Private data cannot be shared/);
  await db.exec('reset role');
  await db.query("select set_config('request.jwt.claim.sub',$1,false)",[viewer]);await db.exec('set role authenticated');
  const own={...other,dislikes:['Pilze']};
  revision=Number((await db.query('select public.save_my_household_diner_profile($1,$2,$3) as revision',[household,JSON.stringify(own),revision])).rows[0].revision);
  stored=(await db.query('select data from public.household_state where household_id=$1',[household])).rows[0].data;
  assert.deepEqual(stored.householdDinerRules[viewer],own);
  assert.deepEqual(stored.householdDinerRules[admin].dislikes,['Tomaten']);
  assert.deepEqual(stored.householdMealSettings,settings);
  await assert.rejects(db.query('select public.save_household_state($1,$2,$3)',[household,JSON.stringify({householdMealSettings:settings}),revision]),/Editing role required/);
  await assert.rejects(db.query('select public.save_my_household_diner_profile($1,$2,$3)',[household,JSON.stringify({...own,user_id:admin}),revision]),/Invalid own profile fields/);
  await assert.rejects(db.query('select public.save_my_household_diner_profile($1,$2,$3)',[household,JSON.stringify(own),revision-1]),/changed on another device/);
  await db.exec('reset role');await db.query("select set_config('request.jwt.claim.sub',$1,false)",[outsider]);await db.exec('set role authenticated');
  await assert.rejects(db.query('select public.save_my_household_diner_profile($1,$2,$3)',[household,JSON.stringify(own),revision]),/Membership required/);
  await db.exec('reset role');await db.exec('set role anon');
  await assert.rejects(db.query('select public.save_my_household_diner_profile($1,$2,$3)',[household,JSON.stringify(own),revision]),/permission denied/);
  assert.equal((await db.query('select count(*)::int as n from public.recipes')).rows[0].n,88);
  await db.exec('reset role');
  // Existing plan, shopping and private-account tests still pass through the wrapper.
  for(const name of ['planner_household_resources.sql','account_households.sql','everyday_features.sql']) {
    await db.exec(await readFile('supabase/tests/'+name,'utf8'));
  }
  console.log('PASS: 88 classified recipes (82 dinners), 13 exact-food adaptations, unchanged food, stale review rollback, repeated migrations, shared settings, old clients, viewer own-profile writes, membership/privacy and revision conflicts.');
} catch(error) {console.error(error);process.exitCode=1;}
finally {await db.close();}

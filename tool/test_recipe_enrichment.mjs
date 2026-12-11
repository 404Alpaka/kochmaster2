import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const source=JSON.parse(await readFile('supabase/data/recipe_enrichment_source_20261207.json','utf8'));
const pack=JSON.parse(await readFile('supabase/data/recipe_enrichment_20261207.json','utf8'));
const sql=await readFile('supabase/migrations/202612070001_complete_recipe_information.sql','utf8');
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
    add column fat_g_per_serving numeric,add column nutrition_is_estimated boolean default true;
    create table public.plan_snapshot_sentinel(data jsonb);`);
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
  await db.query('insert into public.plan_snapshot_sentinel values($1)',[JSON.stringify(source)]);
  const protectedSnapshot=(await db.query('select * from public.plan_snapshot_sentinel')).rows;
  // Fail closed after a concurrent edit and roll back all preceding writes.
  await db.query("update public.recipes set name='Changed after editorial review' where id=$1",[source[10].id]);
  await assert.rejects(db.exec(sql),/Recipe changed since review/);
  await db.exec('rollback');
  assert.equal((await db.query("select count(*)::int as n from public.recipes where active_minutes is not null")).rows[0].n,0);
  await db.query('update public.recipes set name=$1 where id=$2',[source[10].name,source[10].id]);
  await db.exec(sql);
  const rows=(await db.query('select * from public.recipes order by id')).rows;
  const published=rows.filter(r=>r.is_published && !r.deleted_at);
  assert.equal(published.length,88);
  for(const r of published) {
    for(const key of ['image_url','primary_side','dish_type','main_ingredient','active_minutes','preparation_method','cost_class',
      'verified_allergens','verified_diets','calories_kcal_per_serving','protein_g_per_serving','carbs_g_per_serving','fat_g_per_serving']) {
      assert.notEqual(r[key],null,`${r.id}: missing ${key}`);
    }
    assert.ok(r.active_minutes<=r.prep_minutes);
    assert.ok(r.flavors.length>0);
    assert.equal(r.nutrition_is_estimated,true);
  }
  const afterIngredients=(await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows;
  const backups=(await db.query('select * from public.recipe_editorial_backups order by recipe_id')).rows;
  assert.equal(backups.length,89);
  assert.ok(rows.find(r=>r.id===pack.remove[0].id).deleted_at,'Test entry uses recoverable deletion');
  assert.deepEqual((await db.query('select * from public.plan_snapshot_sentinel')).rows,protectedSnapshot);
  await db.exec(sql);
  assert.deepEqual((await db.query('select * from public.recipes order by id')).rows,rows,'Repeated execution must not rewrite recipes');
  assert.deepEqual((await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows,afterIngredients);
  assert.deepEqual((await db.query('select * from public.recipe_editorial_backups order by recipe_id')).rows,backups);
  await db.exec('set role anon');
  await assert.rejects(db.query('select * from public.recipe_editorial_backups'),/permission denied/);
  assert.equal((await db.query('select count(*)::int as n from public.recipes')).rows[0].n,88);
  await db.exec('reset role');
  const admin='11111111-1111-4111-8111-111111111111';
  await db.query('insert into auth.users(id) values($1)',[admin]);
  await db.query('insert into public.recipe_admins(user_id) values($1)',[admin]);
  await db.query("select set_config('request.jwt.claim.sub',$1,false)",[admin]);
  await db.exec('set role authenticated');
  const edited=structuredClone(pack.recipes.find(e=>e.recipe.id==='example-02').recipe);
  edited.is_published=true;
  edited.name+=' · neu benannt';
  await db.query('select public.admin_save_recipe($1::jsonb)',[JSON.stringify(edited)]);
  assert.notEqual((await db.query('select calories_kcal_per_serving from public.recipes where id=$1',[edited.id])).rows[0].calories_kcal_per_serving,null,'A title-only edit keeps nutrition');
  edited.ingredients[0].quantity+=10;
  await db.query('select public.admin_save_recipe($1::jsonb)',[JSON.stringify(edited)]);
  assert.equal((await db.query('select calories_kcal_per_serving from public.recipes where id=$1',[edited.id])).rows[0].calories_kcal_per_serving,null,'Changed quantities invalidate stale nutrition');
  await db.exec('reset role');
  console.log('PASS: 88 completed recipes, one recoverable deletion, 89 protected backups, stale-source rollback, idempotency, RLS and unchanged plan snapshots.');
} catch(error) {console.error(error.message);process.exitCode=1;}
finally {await db.close();}

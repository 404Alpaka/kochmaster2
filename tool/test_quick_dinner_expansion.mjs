import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const pack = JSON.parse(await readFile('supabase/data/quick_dinners_20261210.json', 'utf8'));
const sql = await readFile('supabase/migrations/202612100001_quick_dinner_coverage.sql', 'utf8');
const ids = pack.recipes.map(r => r.id);
assert.equal(ids.length, 32);
assert.equal(new Set(pack.recipes.map(r => r.name.toLowerCase())).size, 32);
for (const recipe of pack.recipes) {
  assert(recipe.prep_minutes <= 15 && recipe.active_minutes <= recipe.prep_minutes);
  assert.deepEqual(recipe.verified_allergens, []);
  assert.deepEqual([...recipe.verified_diets].sort(), ['Vegan', 'Vegetarisch']);
  assert(recipe.meal_types.includes('dinner'));
  assert(recipe.ingredients.every(i => i.quantity > 0 && ['g', 'ml', 'Stück'].includes(i.unit)));
  assert(recipe.nutrition_is_estimated);
}
const db = new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema public,auth to anon,authenticated;
    grant execute on function auth.uid() to anon,authenticated;`);
  for (const name of [
    '202611160001_recipe_catalog.sql', '202611160002_user_week_plans.sql', '202611160003_recipe_admin.sql',
    '202611170001_recipe_planning_metadata.sql', '202611170002_recipe_images_and_step_links.sql',
    '202611170003_account_data_and_households.sql', '202611180003_recipe_categories.sql',
    '202611190004_more_recipe_categories.sql', '202611190005_weekly_planner.sql',
  ]) await db.exec(await readFile('supabase/migrations/' + name, 'utf8'));
  let nutrition = await readFile('supabase/migrations/202612070001_complete_recipe_information.sql', 'utf8');
  const start = nutrition.indexOf('do $editorial$');
  const end = nutrition.indexOf('$editorial$;', start);
  assert(start >= 0 && end > start);
  nutrition = nutrition.slice(0, start) + nutrition.slice(end + '$editorial$;'.length);
  await db.exec(nutrition);
  await db.exec(`alter table public.recipes add column description text, add column source_metadata jsonb,
    add column meal_types text[], add column adaptation_rules jsonb not null default '[]'::jsonb;
    alter table public.recipes add constraint recipe_meals_check check(meal_types <@ array['breakfast','lunch','dinner','snack','dessert']::text[]);`);
  for (const r of pack.expected_existing_recipes) {
    await db.query(`insert into public.recipes(id,name,prep_minutes,servings,steps,is_published)
      values($1,$2,30,2,array['Bestehende Anleitung unverändert.'],true)`, [r.id, r.name]);
  }
  const known = new Map(Object.values(pack.ingredient_identity).filter(i => i.existing).map(i => [i.id, i]));
  for (const i of known.values()) await db.query('insert into public.ingredients(id,name) values($1,$2)', [i.id, i.name]);
  const before = (await db.query('select * from public.recipes order by id')).rows;
  const functions = async () => (await db.query(`select p.proname,pg_get_functiondef(p.oid) as body from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' order by p.proname,p.oid`)).rows;
  const protectedFunctions = await functions();
  await db.exec(sql);
  const count = async () => (await db.query('select count(*)::int as n from public.recipes where id=any($1::text[])', [ids])).rows[0].n;
  assert.equal(await count(), 32);
  assert.deepEqual((await db.query('select * from public.recipes where not(id=any($1::text[])) order by id', [ids])).rows, before);
  assert.deepEqual(await functions(), protectedFunctions);
  for (const recipe of pack.recipes) {
    const stored = (await db.query('select * from public.recipes where id=$1', [recipe.id])).rows[0];
    for (const field of ['name', 'prep_minutes', 'active_minutes', 'steps', 'verified_allergens', 'verified_diets', 'categories', 'meal_types', 'description', 'source_metadata']) {
      assert.deepEqual(stored[field], recipe[field], recipe.name + ': ' + field);
    }
    const items = (await db.query('select ingredient_id,quantity,unit,step_key from public.recipe_ingredients where recipe_id=$1 order by ingredient_id', [recipe.id])).rows;
    const expected = recipe.ingredients.map(({ingredient_id, quantity, unit, step_key}) => ({ingredient_id, quantity, unit, step_key})).sort((a,b) => a.ingredient_id.localeCompare(b.ingredient_id));
    assert.deepEqual(items.map(i => ({...i, quantity: Number(i.quantity)})), expected, recipe.name);
  }
  const imported = (await db.query('select * from public.recipes order by id')).rows;
  const amounts = (await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows;
  await db.exec(sql);
  assert.deepEqual((await db.query('select * from public.recipes order by id')).rows, imported);
  assert.deepEqual((await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows, amounts);
  await db.query("update public.recipes set name='Spätere eigene Bearbeitung',is_published=false,deleted_at=now() where id=$1", [ids[0]]);
  await db.exec(sql);
  assert.equal((await db.query('select name from public.recipes where id=$1', [ids[0]])).rows[0].name, 'Spätere eigene Bearbeitung');
  await db.query('delete from public.recipes where id=any($1::text[])', [ids]);
  await db.query("insert into public.recipes(id,name,prep_minutes,servings,steps) values('conflict-fixture',$1,10,2,array['Existing.'])", [pack.recipes.at(-1).name]);
  await assert.rejects(db.exec(sql), /Recipe already exists under another ID/);
  await db.exec('rollback');
  assert.equal(await count(), 0);
  await db.exec("delete from public.recipes where id='conflict-fixture'");
  const ingredient = [...known.values()][0];
  assert(ingredient);
  await db.query("update public.ingredients set name='Fremde Bearbeitung' where id=$1", [ingredient.id]);
  await assert.rejects(db.exec(sql), /Ingredient changed since review/);
  await db.exec('rollback');
  assert.equal(await count(), 0);
  console.log(`PASS: 32 exact quick dinners; ${before.length} existing recipes and all functions unchanged; idempotent; editorial changes preserved; full rollback on name and ingredient conflicts.`);
} finally {
  await db.close();
}

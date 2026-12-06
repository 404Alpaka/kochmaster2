import { readFile } from 'node:fs/promises';
import { strict as assert } from 'node:assert';
import { PGlite } from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const pack = JSON.parse(await readFile('supabase/data/quick_swap_recipes_20261205.json', 'utf8'));
const sql = await readFile('supabase/migrations/202612050001_quick_swap_catalog.sql', 'utf8');
const db = new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema public,auth to anon,authenticated;
    grant execute on function auth.uid() to anon,authenticated;`);
  for (const migration of [
    '202611160001_recipe_catalog.sql', '202611160002_user_week_plans.sql',
    '202611160003_recipe_admin.sql', '202611170001_recipe_planning_metadata.sql',
    '202611170002_recipe_images_and_step_links.sql', '202611170003_account_data_and_households.sql',
    '202611180003_recipe_categories.sql', '202611190004_more_recipe_categories.sql',
    '202611190005_weekly_planner.sql',
  ]) await db.exec(await readFile(`supabase/migrations/${migration}`, 'utf8'));

  for (const recipe of pack.reviewed_existing) {
    await db.query(`insert into public.recipes(id,name,prep_minutes,servings,steps,is_published)
      values($1,$2,$3,$4,$5,true)`, [recipe.id, recipe.name, recipe.minutes, recipe.servings, recipe.steps]);
    for (const i of recipe.ingredients) {
      await db.query('insert into public.ingredients(id,name) values($1,$2) on conflict do nothing', [i.ingredient_id, i.name]);
      await db.query('insert into public.recipe_ingredients(recipe_id,ingredient_id,quantity,unit) values($1,$2,$3,$4)',
        [recipe.id, i.ingredient_id, i.quantity, i.unit]);
    }
  }
  const contents = async () => (await db.query('select id,name,prep_minutes,servings,steps,is_published,image_url from public.recipes where id like \'example-%\' order by id')).rows;
  const originals = await contents();
  // An existing name must be reused even when it has a different ID. Tokens
  // keep their explicit step keys and do not depend on the resolved row ID.
  await db.query("insert into public.ingredients values('existing-durum','Hartweizennudeln ohne Ei')");
  await db.exec(sql);
  assert.equal((await db.query("select count(*)::int as n from public.recipes where id like 'km-quick-%'")).rows[0].n, 16);
  assert.equal((await db.query('select count(*)::int as n from public.recipes where verified_allergens is not null and verified_diets is not null')).rows[0].n, 19);
  assert.deepEqual(await contents(), originals, 'Existing content, photos and publication status must remain unchanged');
  assert.equal((await db.query("select count(*)::int as n from public.ingredients where name='Hartweizennudeln ohne Ei'")).rows[0].n, 1);
  assert.equal((await db.query("select count(*)::int as n from public.recipe_ingredients where ingredient_id='existing-durum' and step_key='durum-pasta-egg-free'")).rows[0].n, 4);
  const saved = (await db.query('select * from public.recipes order by id')).rows;
  const savedIngredients = (await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows;
  await db.exec(sql);
  assert.deepEqual((await db.query('select * from public.recipes order by id')).rows, saved, 'Repeated execution must not rewrite recipes');
  assert.deepEqual((await db.query('select * from public.recipe_ingredients order by recipe_id,ingredient_id,unit')).rows, savedIngredients);

  // A published seed moved to drafts must not be re-published or re-created.
  await db.query("update public.recipes set name='Eigener Entwurf',is_published=false where id=$1", [pack.recipes[0].id]);
  await db.query('delete from public.recipe_ingredients where recipe_id=$1', [pack.recipes[0].id]);
  await db.exec(sql);
  assert.deepEqual((await db.query('select name,is_published from public.recipes where id=$1', [pack.recipes[0].id])).rows[0],
    { name: 'Eigener Entwurf', is_published: false });
  assert.equal((await db.query('select count(*)::int as n from public.recipe_ingredients where recipe_id=$1', [pack.recipes[0].id])).rows[0].n, 0);

  // Any changed recipe contents invalidate the review; existing declarations
  // are preserved even when the other declaration is still unknown.
  await db.query("update public.recipes set verified_allergens=null,verified_diets=null,steps=array['Eigene Anleitung'] where id='example-02'");
  await db.query("update public.recipes set verified_allergens=null,verified_diets=null where id='example-04'");
  await db.query("update public.recipe_ingredients set quantity=999 where recipe_id='example-04' and ingredient_id='egg'");
  await db.query("update public.recipes set verified_allergens=array['Soja'],verified_diets=null where id='example-18'");
  await db.exec(sql);
  assert.deepEqual((await db.query("select verified_allergens,verified_diets from public.recipes where id in ('example-02','example-04') order by id")).rows,
    [{ verified_allergens: null, verified_diets: null }, { verified_allergens: null, verified_diets: null }]);
  assert.deepEqual((await db.query("select verified_allergens,verified_diets from public.recipes where id='example-18'")).rows[0],
    { verified_allergens: ['Soja'], verified_diets: ['Vegetarisch'] });

  await db.exec('set role anon');
  assert.equal((await db.query("select count(*)::int as n from public.recipes where id like 'km-quick-%'")).rows[0].n, 15);
  await assert.rejects(db.query("insert into public.recipes(id,name,prep_minutes,servings,steps) values('unauthorized','No',1,1,array['No'])"), /permission denied/);
  await db.exec('reset role');

  // A concurrent/previous ingredient edit must roll the entire import back.
  const candidate = pack.recipes[1].id;
  await db.query('delete from public.recipes where id=$1', [candidate]);
  await db.query("update public.ingredients set name='Andere Zutat' where id='broccoli'");
  await assert.rejects(db.exec(sql), /Reviewed ingredient name changed/);
  await db.exec('rollback');
  assert.equal((await db.query('select count(*)::int as n from public.recipes where id=$1', [candidate])).rows[0].n, 0);
  console.log('PASS: 16 quick recipes, 3 guarded reviews, idempotency, ingredient reuse, draft preservation, atomic rollback and anonymous permissions.');
} finally {
  await db.close();
}

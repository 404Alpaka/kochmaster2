import {readFile} from 'node:fs/promises';
import {strict as assert} from 'node:assert';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

const pack = JSON.parse(await readFile('supabase/data/quick_restriction_review_20261211.json','utf8'));
const original = JSON.parse((await readFile('build/quick-restriction-review-before.json','utf8')).replace(/^\uFEFF/,''));
const sql = await readFile('supabase/migrations/202612110001_review_quick_recipe_restrictions.sql','utf8');
assert.equal(pack.reviews.length,20);
assert.equal(pack.reviews.filter(r=>r.verified_allergens!==null).length,2);
assert.equal(pack.reviews.filter(r=>r.verified_diets!==null).length,16);
async function fixture() {
  const db = new PGlite();
  await db.exec(`create table recipes(id text primary key,name text,prep_minutes int,servings int,steps text[],is_published boolean,deleted_at timestamptz,
    verified_allergens text[],verified_diets text[],source_metadata jsonb,image_url text);
    create table ingredients(id text primary key,name text);
    create table recipe_ingredients(recipe_id text references recipes,ingredient_id text references ingredients,quantity numeric,unit text,step_key text,
      primary key(recipe_id,ingredient_id,unit));`);
  for(const row of original) {
    await db.query(`insert into recipes values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)`,[
      row.id,row.name,row.prep_minutes,row.servings,row.steps,row.is_published,row.deleted_at,
      row.verified_allergens,row.verified_diets,row.source_metadata,row.image_url]);
    for(const i of row.recipe_ingredients) {
      await db.query('insert into ingredients values($1,$2) on conflict do nothing',[i.ingredient_id,i.ingredients.name]);
      await db.query('insert into recipe_ingredients values($1,$2,$3,$4,$5)',[row.id,i.ingredient_id,i.quantity,i.unit,i.step_key]);
    }
  }
  return db;
}
const rows = async db=>(await db.query('select * from recipes order by id')).rows;
const db=await fixture();
try {
  const before=await rows(db);
  const quantities=(await db.query('select * from recipe_ingredients order by recipe_id,ingredient_id,unit')).rows;
  await db.exec(sql);
  const after=await rows(db);
  const decisions=new Map(pack.reviews.map(r=>[r.expected.id,r]));
  for(let n=0;n<before.length;n++) {
    const decision=decisions.get(before[n].id);
    const expected=decision?{...before[n],verified_allergens:decision.verified_allergens,verified_diets:decision.verified_diets,
      source_metadata:{...before[n].source_metadata,restriction_review_20261211:decision.assessment}}:before[n];
    assert.deepEqual(after[n],expected,before[n].name);
  }
  assert.deepEqual((await db.query('select * from recipe_ingredients order by recipe_id,ingredient_id,unit')).rows,quantities);
  await db.exec(sql);
  assert.deepEqual(await rows(db),after,'Repeat must be a no-op');
} finally { await db.close(); }
const conflict=await fixture();
try {
  const before=await rows(conflict);
  const last=pack.reviews.at(-1);
  const item=last.expected.ingredients[0];
  await conflict.query('update recipe_ingredients set quantity=quantity+1 where recipe_id=$1 and ingredient_id=$2 and unit=$3',[last.expected.id,item.ingredient_id,item.unit]);
  await assert.rejects(conflict.exec(sql),/Reviewed recipe changed/);
  await conflict.exec('rollback');
  assert.deepEqual(await rows(conflict),before,'A late basis conflict must roll back earlier decisions');
  await conflict.query('update recipe_ingredients set quantity=$1 where recipe_id=$2 and ingredient_id=$3 and unit=$4',[item.quantity,last.expected.id,item.ingredient_id,item.unit]);
  await conflict.query('update recipes set verified_diets=$1 where id=$2',[['Vegetarisch'],last.expected.id]);
  const external=await rows(conflict);
  await assert.rejects(conflict.exec(sql),/Restriction flags changed since review/);
  await conflict.exec('rollback');
  assert.deepEqual(await rows(conflict),external,'A newer review must not be overwritten');
} finally { await conflict.close(); }
console.log(`PASS: 20 individual reviews; 2 allergen and 16 diet profiles; all unknowns preserved; ${original.length-20} other recipes and all quantities unchanged; repeatable; full rollback on changed ingredients or newer reviews.`);

import {readFile, writeFile} from 'node:fs/promises';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';

// Build the expected schema in an isolated database, then generate a read-only
// catalogue query for the live database. No user data or credentials are used.
const db = new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create role service_role;
    create schema auth; create schema storage;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    create function storage.foldername(text) returns text[] language sql immutable as $$select string_to_array($1,'/')$$;
    create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
    create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text,name text,owner uuid,owner_id text);
    alter table storage.objects enable row level security;
    grant usage on schema public,auth,storage to anon,authenticated,service_role;
    grant execute on function auth.uid() to anon,authenticated,service_role;`);
  const migrations = [
    '202611160001_recipe_catalog.sql','202611160002_user_week_plans.sql',
    '202611160003_recipe_admin.sql','202611170001_recipe_planning_metadata.sql',
    '202611170002_recipe_images_and_step_links.sql','202611170003_account_data_and_households.sql',
    '202611180001_private_week_plan_revisions.sql','202611180002_customer_profiles.sql',
    '202611180003_recipe_categories.sql','202611190001_repair_recipe_images.sql',
    '202611190003_recipe_photo_uploads.sql','202611190004_more_recipe_categories.sql',
    '202611190005_weekly_planner.sql','202611190006_planner_household_resources.sql',
    '202611250001_account_data_management.sql','202612020001_everyday_features.sql',
    '202612040001_household_menu_events.sql','202612050002_household_live_notifications.sql',
    '202612060001_receipt_budget.sql','202612060002_household_push.sql',
    '202612070001_complete_recipe_information.sql','202612070003_household_food_preferences.sql',
    '202612070005_repair_shopping_validation.sql',
  ];
  for (const name of migrations) {
    let sql = await readFile('supabase/migrations/'+name,'utf8');
    if (name==='202612070001_complete_recipe_information.sql') {
      const start = sql.indexOf('do $editorial$');
      const end = sql.indexOf('$editorial$;',start);
      if (start<0 || end<0) throw new Error('Editorial data block not found');
      sql = sql.slice(0,start)+sql.slice(end+'$editorial$;'.length);
    }
    await db.exec(sql);
  }
  const functions = (await db.query(`select p.proname as name,
    p.oid::regprocedure::text as signature,
    md5(regexp_replace(p.prosrc,'\\s+','','g')) as body_hash,
    p.prosrc as source,p.prosecdef as security_definer,
    has_function_privilege('anon',p.oid,'execute') as anon_execute,
    has_function_privilege('authenticated',p.oid,'execute') as authenticated_execute,
    has_function_privilege('service_role',p.oid,'execute') as service_execute
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' order by p.proname`)).rows;
  const tables = (await db.query(`select c.relname as name,c.relrowsecurity as rls,
    (select jsonb_agg(a.attname order by a.attnum) from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped) as columns
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind='r' order by c.relname`)).rows;
  const triggers = (await db.query(`select n.nspname as schema,c.relname as table_name,t.tgname as name,p.proname as function_name
    from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace
    join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal and n.nspname in ('public','auth') order by t.tgname`)).rows;
  const manifest = {migrations,functions,tables,triggers};
  await writeFile('build/database-audit-expected.json',JSON.stringify(manifest,null,2));
  const literal = JSON.stringify({functions:functions.map(({source,...rest})=>rest),tables,triggers}).replaceAll("'","''");
  const query = `-- Read-only database catalogue audit. No application data is selected or changed.
with expected as (select '${literal}'::jsonb as manifest),
function_checks as (
 select e->>'name' as name,e->>'signature' as signature,
 case when p.oid is null then 'MISSING'
 when md5(regexp_replace(p.prosrc,'\\s+','','g'))<>e->>'body_hash' then 'DIFFERENT_BODY'
 when p.prosecdef<>(e->>'security_definer')::boolean then 'DIFFERENT_SECURITY'
 when has_function_privilege('anon',p.oid,'execute')<>(e->>'anon_execute')::boolean
 or has_function_privilege('authenticated',p.oid,'execute')<>(e->>'authenticated_execute')::boolean
 or ((e->>'service_execute')::boolean and not has_function_privilege('service_role',p.oid,'execute'))
 then 'DIFFERENT_GRANTS' else 'MATCH' end as status
 from expected cross join lateral jsonb_array_elements(manifest->'functions') e
 left join pg_proc p on p.oid=to_regprocedure('public.'||(e->>'signature'))
), table_checks as (
 select e->>'name' as name,
 case when c.oid is null then 'MISSING' when c.relrowsecurity<>(e->>'rls')::boolean then 'DIFFERENT_RLS'
 when exists(select 1 from jsonb_array_elements_text(e->'columns') col where not exists(
 select 1 from pg_attribute a where a.attrelid=c.oid and a.attname=col and a.attnum>0 and not a.attisdropped)) then 'MISSING_COLUMNS' else 'MATCH' end as status
 from expected cross join lateral jsonb_array_elements(manifest->'tables') e
 left join pg_class c on c.oid=to_regclass('public.'||(e->>'name'))
), trigger_checks as (
 select e->>'name' as name,
 case when t.oid is null then 'MISSING' when t.tgenabled='D' then 'DISABLED'
 when p.proname<>e->>'function_name' then 'DIFFERENT_FUNCTION' else 'MATCH' end as status
 from expected cross join lateral jsonb_array_elements(manifest->'triggers') e
 left join pg_trigger t on t.tgrelid=to_regclass((e->>'schema')||'.'||(e->>'table_name')) and t.tgname=e->>'name' and not t.tgisinternal
 left join pg_proc p on p.oid=t.tgfoid
)
select jsonb_build_object('functions_checked',(select count(*) from function_checks),
 'functions_matching',(select count(*) from function_checks where status='MATCH'),
 'function_issues',coalesce((select jsonb_agg(to_jsonb(f) order by name) from function_checks f where status<>'MATCH'),'[]'::jsonb),
 'tables_checked',(select count(*) from table_checks),'table_issues',coalesce((select jsonb_agg(to_jsonb(t) order by name) from table_checks t where status<>'MATCH'),'[]'::jsonb),
 'triggers_checked',(select count(*) from trigger_checks),'trigger_issues',coalesce((select jsonb_agg(to_jsonb(t) order by name) from trigger_checks t where status<>'MATCH'),'[]'::jsonb)) as audit;
`;
  const result = (await db.query(query)).rows[0].audit;
  if(result.function_issues.length || result.table_issues.length || result.trigger_issues.length) throw new Error(JSON.stringify(result));
  await writeFile('build/database-function-audit.sql',query);
  console.log(JSON.stringify(result));
  console.log('Read-only live query: build/database-function-audit.sql');
  const tests = [];
  for (const name of ['recipe_admin.sql','recipe_categories.sql','private_week_plan_revisions.sql',
    'customer_profiles.sql','account_households.sql','planner_household_resources.sql',
    'everyday_features.sql','household_menus.sql','household_live.sql','household_push.sql',
    'account_data_management.sql']) {
    try {
      await db.exec(await readFile('supabase/tests/'+name,'utf8'));
      tests.push({name,status:'PASS'});
    } catch (error) {
      await db.exec('rollback; reset role;');
      tests.push({name,status:'FAIL',code:error.code,message:error.message});
    }
  }
  await writeFile('build/database-audit-local-tests.json',JSON.stringify(tests,null,2));
  console.log(JSON.stringify(tests));
  // The live save function matches the original household migration. Confirm
  // its behavioral limitations separately from the current expected schema.
  const old = await readFile('supabase/migrations/202611170003_account_data_and_households.sql','utf8');
  const oldSaver = old.slice(old.indexOf('create function public.save_user_preferences'),old.indexOf('create function public.create_household')).replace('create function','create or replace function');
  await db.exec(oldSaver);
  const user = '99999999-1111-4111-8111-999999999999';
  await db.query('insert into auth.users(id,email,raw_user_meta_data) values($1,$2,$3)',[user,'audit@example.com',JSON.stringify({first_name:'Audit',last_name:'Test'})]);
  await db.query("select set_config('request.jwt.claim.sub',$1,false)",[user]);
  await db.exec('set role authenticated');
  await db.query('select public.save_user_preferences($1,0,$2)',[JSON.stringify({recurringShoppingItems:[{id:'keep'}],shoppingPurchaseLedger:{rice:200}}),user]);
  await db.query('select public.save_user_preferences($1,1,$2)',[JSON.stringify({favoriteRecipes:['rice']}),user]);
  const stored = (await db.query('select data from public.user_preferences where user_id=$1',[user])).rows[0].data;
  const preservationMissing = !('recurringShoppingItems' in stored) && !('shoppingPurchaseLedger' in stored);
  await db.query('select public.save_user_preferences($1,2,$2)',[JSON.stringify({shoppingPackageSizes:{rice:-1}}),user]);
  const invalidAccepted = (await db.query('select data from public.user_preferences where user_id=$1',[user])).rows[0].data.shoppingPackageSizes.rice===-1;
  if (!preservationMissing || !invalidAccepted) throw new Error('Legacy saver regression did not reproduce');
  console.log('CONFIRMED in isolation: the live legacy private saver loses omitted recurring shopping fields and accepts invalid package sizes. No live user data changed.');
  if (tests.some(test=>test.status==='FAIL')) process.exitCode=1;
} catch (error) {console.error(error);process.exitCode=1;}
finally {await db.close();}

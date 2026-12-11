import {readFile} from 'node:fs/promises';
import {PGlite} from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';
const db = new PGlite();
try {
  await db.exec(`create role anon; create role authenticated; create role service_role; create schema auth;
   create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
   create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
   grant usage on schema public,auth to anon,authenticated,service_role;
   grant execute on function auth.uid() to anon,authenticated;`);
  for (const file of ['202611160001_recipe_catalog.sql','202611160002_user_week_plans.sql','202611160003_recipe_admin.sql',
    '202611170001_recipe_planning_metadata.sql','202611170002_recipe_images_and_step_links.sql','202611170003_account_data_and_households.sql',
    '202611180001_private_week_plan_revisions.sql','202611180002_customer_profiles.sql','202611180003_recipe_categories.sql',
    '202611190004_more_recipe_categories.sql','202611190005_weekly_planner.sql','202611190006_planner_household_resources.sql',
    '202611250001_account_data_management.sql','202612020001_everyday_features.sql','202612040001_household_menu_events.sql',
    '202612050002_household_live_notifications.sql','202612060001_receipt_budget.sql','202612060002_household_push.sql']) {
    try { await db.exec(await readFile(`supabase/migrations/${file}`,'utf8')); }
    catch(error) { throw new Error(`${file}: ${error.message}`); }
  }
  await db.exec(await readFile('supabase/tests/household_push.sql','utf8'));
  console.log('PASS: receipt budget schema, push registration, RLS, queue, claims, leases, quiet times, retries and membership revocation.');
} catch (error) { console.error(error.message, error.where ?? ''); process.exitCode = 1; }
finally { await db.close(); }

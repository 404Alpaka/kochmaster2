import { readFile } from 'node:fs/promises';
import { PGlite } from '../build/sql-validation/node_modules/@electric-sql/pglite/dist/index.js';
for (const scenario of ['existing-export', 'missing-export', 'older-households']) {
  const db = new PGlite();
  try {
  await db.exec(`create role anon; create role authenticated; create schema auth;
    create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    grant usage on schema public,auth to anon,authenticated;
    grant execute on function auth.uid() to anon,authenticated;`);
  for (const file of ['202611160001_recipe_catalog.sql','202611160002_user_week_plans.sql','202611160003_recipe_admin.sql',
    '202611170001_recipe_planning_metadata.sql','202611170002_recipe_images_and_step_links.sql','202611170003_account_data_and_households.sql',
    '202611180001_private_week_plan_revisions.sql','202611180002_customer_profiles.sql','202611180003_recipe_categories.sql',
    '202611190004_more_recipe_categories.sql','202611190005_weekly_planner.sql','202611190006_planner_household_resources.sql',
    '202611250001_account_data_management.sql','202612020001_everyday_features.sql','202612040001_household_menu_events.sql']) {
    if (scenario === 'older-households' && ['202611180002_customer_profiles.sql',
      '202611250001_account_data_management.sql', '202612020001_everyday_features.sql'].includes(file)) continue;
    await db.exec(await readFile(`supabase/migrations/${file}`, 'utf8'));
  }
  if (scenario === 'missing-export') await db.exec('drop function public.export_my_account_data()');
  const before = (await db.query("select to_regprocedure('public.export_my_account_data()')::oid as id, to_regprocedure('public.export_my_account_data()') is not null as present")).rows[0];
  if (before.present !== (scenario === 'existing-export')) throw new Error('Invalid export regression fixture');
  await db.exec(await readFile('supabase/migrations/202612050002_household_live_notifications.sql', 'utf8'));
  if (before.present) {
    const helper = (await db.query("select to_regprocedure('public.export_my_account_data_without_household_notices()')::oid as id")).rows[0];
    if (helper.id !== before.id) throw new Error('Existing exporter was replaced instead of preserved');
  }
  await db.exec(await readFile('supabase/tests/household_live.sql', 'utf8'));
  console.log(`PASS (${scenario}): migration, durable notices, both recipe changes, private export, rollback suppression and recipient isolation.`);
  } catch (error) { console.error(scenario, error.message, error.where ?? ''); process.exitCode = 1; }
  finally { await db.close(); }
}

-- Run once after deploying both catalog functions and creating these two Vault
-- secrets in Supabase: rewe_catalog_project_url, rewe_catalog_worker_secret.
-- Their values are never stored in repository files or cron command text.
create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;
select cron.schedule('zutio-rewe-catalog-worker','* * * * *', $job$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name='rewe_catalog_project_url') || '/functions/v1/rewe-catalog-worker',
    headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer ' ||
      (select decrypted_secret from vault.decrypted_secrets where name='rewe_catalog_worker_secret')),
    body := '{}'::jsonb, timeout_milliseconds := 120000
  );
$job$);
select cron.schedule('zutio-rewe-catalog-refresh','20 2 * * *', $job$
  select public.refresh_rewe_catalog_jobs();
$job$);

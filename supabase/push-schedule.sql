-- Apply after storing mise_push_worker_url and mise_push_worker_token in Supabase Vault.
create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;
create or replace function public.dispatch_scheduled_household_push() returns void
language plpgsql security definer set search_path='' as $$
declare worker_url text; worker_token text;
begin
 select decrypted_secret into worker_url from vault.decrypted_secrets where name='mise_push_worker_url';
 select decrypted_secret into worker_token from vault.decrypted_secrets where name='mise_push_worker_token';
 if worker_url is null or worker_token is null then raise exception 'Push worker Vault configuration missing'; end if;
 perform net.http_post(url=>worker_url,headers=>jsonb_build_object('Content-Type','application/json','x-push-worker-secret',worker_token),body=>'{}'::jsonb);
end $$;
revoke all on function public.dispatch_scheduled_household_push() from public,anon,authenticated;
do $$ begin
 if exists(select 1 from cron.job where jobname='mise-household-push') then perform cron.unschedule('mise-household-push'); end if;
end $$;
select cron.schedule('mise-household-push','* * * * *','select public.dispatch_scheduled_household_push()');

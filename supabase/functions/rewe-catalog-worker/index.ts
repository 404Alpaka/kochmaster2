import {processCatalogJob} from './worker.mjs';
import {createCatalogStore} from '../rewe-catalog/store.mjs';
const env = Object.fromEntries(['APISH_KEY','REEF_KEY'].map(k => [k,Deno.env.get(k) ?? '']));
const secret = Deno.env.get('REWE_CATALOG_WORKER_SECRET');
const store = createCatalogStore({url:Deno.env.get('SUPABASE_URL'),key:Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')});
Deno.serve(async (request: Request) => {
  if (!secret || request.headers.get('authorization') !== `Bearer ${secret}`) return new Response('Unauthorized',{status:401});
  if (request.method !== 'POST') return new Response('Method not allowed',{status:405});
  if (Deno.env.get('REWE_CATALOG_IMPORT_ENABLED') !== 'true') return Response.json({status:'disabled'});
  return Response.json(await processCatalogJob({store,env}));
});

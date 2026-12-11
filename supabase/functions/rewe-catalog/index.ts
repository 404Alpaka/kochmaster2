import {createCatalogHandler} from './handler.mjs';
import {createCatalogStore} from './store.mjs';
const url = Deno.env.get('SUPABASE_URL')!;
const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const store = createCatalogStore({url,key});
Deno.serve(createCatalogHandler({store,
  importsEnabled: Deno.env.get('REWE_CATALOG_IMPORT_ENABLED') === 'true',
  authenticate: async (request: Request) => {
    const authorization = request.headers.get('authorization');
    if (!authorization) return null;
    const r = await fetch(`${url}/auth/v1/user`, {headers: {apikey: key, authorization}, signal: AbortSignal.timeout(10000)});
    return r.ok ? (await r.json()).id : null;
  },
}));

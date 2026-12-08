import {createMarketOffersHandler} from './handler.mjs';
import {createProviderCache,createProviderCacheStorage} from '../_shared/provider_cache.mjs';

const env = Object.fromEntries(['APISH_KEY', 'APIFY_TOKEN', 'EDEKA_DATASET_ID', 'EDEKA_TASK_ID'].map(key => [key, Deno.env.get(key) ?? '']));
const project = Deno.env.get('SUPABASE_URL');
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const cacheHeaders = {apikey: serviceKey ?? '', Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json'};
const cache = project && serviceKey ? {
  async get(key: string) {
    const query = new URLSearchParams({request_key: `eq.${key}`, select: 'payload,cached_at', limit: '1'});
    const response = await fetch(`${project}/rest/v1/market_offer_cache?${query}`, {headers: cacheHeaders});
    return response.ok ? (await response.json())[0] ?? null : null;
  },
  async set(key: string, value: object) {
    await fetch(`${project}/rest/v1/market_offer_cache`, {method: 'POST', headers: {...cacheHeaders, Prefer: 'resolution=merge-duplicates'},
      body: JSON.stringify({request_key: key, ...value})});
  },
} : null;
const requestCache=project && serviceKey?createProviderCache({storage:createProviderCacheStorage({url:project,key:serviceKey})}):null;
Deno.serve(createMarketOffersHandler({env, cache,requestCache}));

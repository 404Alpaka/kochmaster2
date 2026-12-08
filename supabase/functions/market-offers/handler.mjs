import {createProviders, OfferError, officialUrl} from './providers.mjs';
import {CACHE_TTL,offersExpiry,ProviderCacheBusy,providerCacheKey} from '../_shared/provider_cache.mjs';
const headers = {'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Content-Type': 'application/json; charset=utf-8'};
export function validateMarket(row) {
  if (!row || !['rewe', 'edeka'].includes(row.retailer) ||
      !(row.retailer === 'edeka' ? /^\d{6}$/ : /^\d{3,12}$/).test(row.id) ||
      typeof row.name !== 'string' || row.name.length > 200 || typeof row.address !== 'string' || row.address.length > 300) {
    throw new OfferError('Bitte einen gültigen Markt auswählen.', 'invalid_request', 400);
  }
  const base = row.retailer === 'edeka' ? `https://www.edeka.de/maerkte/${row.id}` : `https://www.rewe.de/angebote/${row.id}`;
  const selectedUrl = value => {
    const url = officialUrl(value, row.retailer);
    return url && new URL(url).pathname.split('/').includes(row.id) ? url : null;
  };
  return {...row, offers_url: selectedUrl(row.offers_url) || `${base}/${row.retailer === 'edeka' ? 'angebote/' : ''}`,
    flyer_url: selectedUrl(row.flyer_url) || `${base}/${row.retailer === 'edeka' ? 'prospekte/' : ''}`};
}
export function createMarketOffersHandler({env = {}, fetcher = fetch, now = () => new Date(), cache = null, requestCache = null} = {}) {
  const providers = createProviders({env, fetcher, now}); const memory = new Map(); const pending = new Map(); const rates = new Map();
  async function cached(key, action) {
    const ttlMs=key.startsWith('search:')?CACHE_TTL.search:CACHE_TTL.offers;
    const hit = memory.get(key) ?? await cache?.get(key).catch(() => null);
    const captured=new Date(hit?.cached_at);
    const expires=key.startsWith('offers:') && hit ? offersExpiry(hit.payload,captured).getTime() : captured.getTime()+ttlMs;
    if (hit && captured<=now() && now().getTime()<expires) return hit.payload;
    if (pending.has(key)) return pending.get(key);
    const load = async () => {
      const payload = await action(); const entry = {payload, cached_at: now().toISOString()};
      if (memory.size >= 300) memory.delete(memory.keys().next().value);
      memory.set(key, entry); await cache?.set(key, entry).catch(() => {}); return payload;
    };
    const work=requestCache?requestCache.load(providerCacheKey('market-offers','result',{key}),
      {ttlMs,load,expiresAt:key.startsWith('offers:')?offersExpiry:undefined}):load();
    pending.set(key, work);
    try { return await work; } finally { pending.delete(key); }
  }
  return async request => {
    const reply = (value, status = 200) => new Response(JSON.stringify(value), {status, headers});
    if (request.method === 'OPTIONS') return reply({});
    if (request.method !== 'POST') return reply({error: 'Nur POST ist erlaubt.'}, 405);
    try {
      const reader = request.body?.getReader(); let input = ''; let size = 0;
      const decoder = new TextDecoder();
      if (reader) {
        try {
          while (true) {
            const {done, value} = await reader.read(); if (done) break;
            size += value.byteLength;
            if (size > 4096) throw new OfferError('Die Anfrage ist zu groß.', 'invalid_request', 400);
            input += decoder.decode(value, {stream: true});
          }
          input += decoder.decode();
        } finally { await reader.cancel(); }
      }
      const body = JSON.parse(input);
      if (!body || typeof body !== 'object' || Array.isArray(body)) throw new OfferError('Ungültige Anfrage.', 'invalid_request', 400);
      if (body.action === 'status') return reply({configured: providers.configured});
      const ip = request.headers.get('x-forwarded-for')?.split(',')[0] ?? 'unknown';
      const hour = Math.floor(now().getTime() / 3600000); const rate = rates.get(ip);
      if (rate?.hour === hour && rate.count >= 40) return reply({error: 'Bitte später erneut versuchen.', code: 'rate_limit'}, 429);
      if (rates.size > 10000) rates.clear();
      rates.set(ip, {hour, count: rate?.hour === hour ? rate.count + 1 : 1});
      if (body.action === 'search') {
        if (!['rewe', 'edeka'].includes(body.retailer) || typeof body.query !== 'string' || body.query.trim().length < 2 || body.query.length > 100 ||
            body.page != null && (!Number.isInteger(body.page) || body.page < 1 || body.page > 100)) throw new OfferError('Bitte PLZ, Ort oder Marktname eingeben.', 'invalid_request', 400);
        const query = body.query.trim(); const page = body.page ?? 1;
        return reply(await cached(`search:${body.retailer}:${query.toLowerCase()}:${page}`, () => providers.search(body.retailer, query, page)));
      }
      if (body.action === 'offers') {
        const market = validateMarket(body.market);
        const result = await cached(`offers:${market.retailer}:${market.id}`, () => providers.offers(market));
        // Names and addresses always describe this caller's selected market.
        return reply({...result, market});
      }
      throw new OfferError('Unbekannte Anfrage.', 'invalid_request', 400);
    } catch (error) {
      if(error instanceof ProviderCacheBusy) return reply({error:error.message,code:'refresh_pending'},503);
      if (error instanceof OfferError) return reply({error: error.message, code: error.code}, error.status);
      return reply({error: 'Die Angebote konnten nicht geladen werden. Bitte später erneut versuchen.', code: 'unavailable'}, error instanceof SyntaxError ? 400 : 502);
    }
  };
}

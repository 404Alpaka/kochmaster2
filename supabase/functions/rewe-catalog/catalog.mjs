// Shared by the bounded worker and the operator CLI. Never called by the app
// with provider credentials. Unscoped prices are retained as reference only.
import {createHash} from 'node:crypto';
import {CACHE_TTL,ProviderCacheBusy,providerCacheKey} from '../_shared/provider_cache.mjs';

export const MAX_AGE_HOURS = 48;
const str = v => typeof v === 'string' ? v.trim() : '';
const money = v => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= 10000 ? Math.round(v * 100) : null;
export const date = v => {
  if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return null;
  const d = new Date(`${v}T12:00Z`);
  return Number.isFinite(d.getTime()) && d.toISOString().slice(0,10) === v ? v : null;
};
const words = v => str(v).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/ß/g, 'ss').replace(/[^a-z0-9]+/g, ' ').trim();
export function packSize(value) {
  // Variable weights, drained weights and mixtures need reviewed conversions.
  // REWE appends a unit price to the net content. Only strip a complete
  // price expression so a second weight can never become the pack size.
  const s = str(value).replace(/\s*\(\s*(?:1|100)\s*(?:kg|g|l|ml|Stück)\s*=\s*\d+[.,]\d{2}\s*(?:€|EUR)\s*\)$/i, '');
  if (/ca\.?|circa|abtropf|[-–/]\s*\d|\b(?:ab|bis)\b/i.test(s)) return {};
  const m = s.match(/^(?:(\d+)\s*[x×]\s*)?(\d+(?:[.,]\d+)?)\s*(kg|g|ml|l|Stück)\s*$/i);
  if (!m) return {};
  let quantity = Number(m[2].replace(',', '.')) * Number(m[1] ?? 1);
  let unit = m[3].toLowerCase();
  if (unit === 'kg') { quantity *= 1000; unit = 'g'; }
  if (unit === 'l') { quantity *= 1000; unit = 'ml'; }
  if (unit === 'stück') unit = 'Stück';
  return quantity > 0 && quantity < 100000 ? {pack_quantity: quantity, pack_unit: unit} : {};
}
function official(value, id) {
  try {
    const u = new URL(value);
    if (u.protocol === 'https:' && !u.username && !u.password && !u.port &&
        ['www.rewe.de', 'rewe.de'].includes(u.hostname) && u.pathname.startsWith('/shop/p/') && u.pathname.split('/').includes(id)) return u.href;
  } catch { /* Invalid source remains unusable. */ }
  return null;
}
const list = value => Array.isArray(value) && value.every(v => typeof v === 'string') ? value.map(str) : null;
const allergenNames = {'milch':'Milch','milk':'Milch','eier':'Eier','eggs':'Eier','egg':'Eier',
  'erdnusse':'Erdnüsse','peanuts':'Erdnüsse','schalenfruchte':'Schalenfrüchte','nuts':'Schalenfrüchte',
  'gluten':'Gluten','wheat':'Gluten','weizen':'Gluten','soja':'Soja','soy':'Soja','soybeans':'Soja'};
export function normalizeProduct(row, {provider, marketId, service, observedAt, market = {}}) {
  const sourceTime = new Date(typeof row.fetched_at==='string'?row.fetched_at:NaN);
  if(Number.isFinite(sourceTime.getTime()) && sourceTime <= new Date(observedAt)) observedAt=sourceTime.toISOString();
  const id = String(row.product_id ?? row.id ?? '');
  const url = official(row.url ?? row.link, id);
  if (!/^\d{3,14}$/.test(id) || !str(row.name) || !url) throw new Error('Unlesbare REWE-Produktidentität.');
  const sourceMarket = String(row.price_market ?? row.market?.market_id ?? row.market?.id ?? market.market_id ?? market.id ?? '');
  const sourceService = str(row.price_service ?? row.market?.service ?? market.service).toLowerCase();
  const scopeMatches = sourceMarket === marketId && sourceService === service && row.served_market_matches_request !== false;
  const size = [row.grammage, row.pack_size, row.package_size]
    .find(v => v != null && (typeof v !== 'string' || v.trim() !== ''));
  const pack = packSize(size);
  const current = money(row.price), regular = money(row.regular_price);
  const tags = list(row.tags) ?? list(row.attributes) ?? [];
  const diets = tags.some(v => words(v) === 'vegan') ? ['Vegan', 'Vegetarisch'] : tags.some(v => words(v) === 'vegetarisch' || words(v) === 'vegetarian') ? ['Vegetarisch'] : null;
  const rawAllergens = list(row.allergens);
  const allergens = rawAllergens?.every(v => allergenNames[words(v)]) ? [...new Set(rawAllergens.map(v => allergenNames[words(v)]))] : null;
  const product = {id, name: str(row.name), brand: str(row.brand), gtin: str(row.gtin), source_url: url,
    ...pack, ingredients_text: typeof row.ingredients === 'string' ? row.ingredients : null,
    allergens, diets, nutrition: row.nutrition ?? null, categories: row.categories ?? [], tags,
    updated_at: observedAt};
  product.fingerprint = createHash('sha256').update(JSON.stringify([id, product.name, product.pack_quantity ?? null,
    product.pack_unit ?? null, product.ingredients_text, allergens, diets])).digest('hex');
  // Promotion dates are source facts; never invent next week's price.
  const until = date(row.offer_valid_to);
  const from = date(row.offer_valid_from) ?? (until ? observedAt.slice(0, 10) : null);
  const observation = {product_id: id, market_id: marketId, service, source_market_id: sourceMarket,
    source_service: sourceService, scope_matches: scopeMatches, provider, observed_at: observedAt,
    regular_cents: regular != null && current != null && regular < current ? null : regular ?? (row.on_offer === false || regular === current ? current : null),
    current_cents: current, offer_from: from, offer_to: until,
    deposit_cents: money(row.deposit), available: row.available_in_market !== false && row.available !== false,
    app_only: row.app_only === true || row.is_app_offer === true, currency: row.currency ?? 'EUR'};
  if (observation.currency !== 'EUR') observation.scope_matches = false;
  return {product, observation};
}

export class ImportBudget extends Error {}
export function createCatalogProvider({provider = 'apish', env = {}, fetcher = fetch, maxRequests = 40, maxDurationMs = 60000, cache = {}, requestCache = null, now = () => new Date()}) {
  let requests = 0;
  const started = Date.now();
  const request = async (endpoint, params) => {
    const cacheKey = providerCacheKey(provider,endpoint,params);
    const ttl = endpoint==='product'?CACHE_TTL.product:CACHE_TTL.search;
    const hit = cache[cacheKey];
    if (!requestCache && hit && now().getTime()>=Date.parse(hit.at) && now().getTime()<Date.parse(hit.expires_at)) return structuredClone(hit.value);
    const load=async()=>{
    const key = provider === 'reef' ? env.REEF_KEY : env.APISH_KEY;
    if (!key) throw new Error(`${provider === 'reef' ? 'REEF_KEY' : 'APISH_KEY'} fehlt auf dem Server.`);
    if (requests >= maxRequests || Date.now()-started>=maxDurationMs) throw new ImportBudget('Abrufgrenze dieses Durchlaufs erreicht.');
    requests++;
    const url = new URL(`https://${provider === 'reef' ? 'api.reefapi.com' : 'api.api.sh'}/rewe/v1/${endpoint}`);
    const headers = {'x-api-key': key, 'content-type': 'application/json'};
    const init = {headers, redirect: 'error', signal: AbortSignal.timeout(25000)};
    if (provider === 'reef') { init.method = 'POST'; init.body = JSON.stringify(params); }
    else for (const [k, v] of Object.entries(params)) url.searchParams.set(k, String(v));
    const response = await fetcher(url, init);
    if (response.status === 404 && endpoint === 'product') {
      cache[cacheKey] = {at:now().toISOString(),expires_at:new Date(now().getTime()+CACHE_TTL.missingProduct).toISOString(),value:null,size:4};return null;
    }
    if (!response.ok) throw new Error(`REWE-Quelle derzeit nicht verfügbar (HTTP ${response.status}).`);
    const raw = await response.text();
    if (raw.length > (endpoint === 'product' ? 256000 : 2000000)) throw new Error('Produktantwort zu groß.');
    let data;
    try { data = JSON.parse(raw); } catch { throw new Error('Unlesbare Produktantwort.'); }
    if (data.success === false || data.ok === false) throw new Error('Die Produktquelle hat den Abruf abgelehnt.');
    const value = provider === 'reef' ? data.data : data;
    if (!value || typeof value !== 'object') throw new Error('Produktdaten fehlen.');
    // Keep the original observation time across cache hits and publications.
    const sourceTime=new Date(typeof value.fetched_at==='string'?value.fetched_at:NaN);
    value.fetched_at=Number.isFinite(sourceTime.getTime()) && sourceTime<=now()?sourceTime.toISOString():now().toISOString();
    cache[cacheKey] = {at: now().toISOString(),expires_at:new Date(now().getTime()+ttl).toISOString(),value,size:raw.length};
    return value;
    };
    if(!requestCache) return load();
    try {return await requestCache.load(cacheKey,{ttlMs:value=>value===null?CACHE_TTL.missingProduct:ttl,load});}
    catch(error) {if(error instanceof ProviderCacheBusy) throw new ImportBudget(error.message);throw error;}
  };
  return {get requests() { return requests; },
    async search(query, page, marketId, service, category) {
      const data = await request(provider === 'reef' && category ? 'category' : 'search', provider === 'reef'
        ? {...(category ? {category} : {query}), market_id: marketId, service, page, per_page: 100}
        : {q: query, page, ...(category ? {category} : {})});
      const rows = provider === 'reef' ? data.results : data.items;
      if (!Array.isArray(rows)) throw new Error('Produktliste fehlt.');
      return {rows, next: provider === 'reef' ? (data.has_more === true ? page + 1 : null) : data.next_page,
        capped: data.source_total_capped === true || data.total_exact === false};
    },
    async product(id, marketId, service) {
      return request('product', provider === 'reef' ? {product_id: id, market_id: marketId, service} : {id});
    },
    async categories(marketId,service) {
      if(provider!=='reef') throw new Error('Kategoriebaum benötigt reef.');
      const data = await request('categories',{market_id:marketId,service});
      if(!Array.isArray(data.categories)) throw new Error('Kategoriebaum nicht lesbar.');
      return data.categories;
    },
  };
}

export function seedImport({ingredients, categories = [], allCategories = false, provider = 'apish', marketId, service = 'pickup', maxProducts = 2000, maxPages = 100, maxTotalRequests = 6000, maxCandidatesPerIngredient = 0}) {
  if (!/^\d{3,12}$/.test(marketId) || !['pickup', 'delivery'].includes(service) || !['reef', 'apish'].includes(provider)) throw new Error('Ungültiger Importbereich.');
  if ((categories.length || allCategories) && provider !== 'reef') throw new Error('Vollständige Kategorien benötigen eine Quelle mit Kategorie-Endpunkt (reef).');
  const tasks = allCategories ? [{categoryTree:true}] : categories.length ? categories.map(category => ({category, query: '', ingredientId: null, page: 1}))
    : ingredients.map(i => ({query: i.name, ingredientId: i.id, page: 1}));
  return {version: 1, provider, market_id: marketId, service, ingredients, tasks, details: [], products: {}, observations: {},
    candidates: {}, cache: {}, requests: 0, errors: [], capped: false, max_products: maxProducts, max_pages: maxPages,
    max_total_requests: maxTotalRequests, candidate_limit:maxCandidatesPerIngredient, scope: allCategories ? 'market_categories' : categories.length ? 'categories' : 'recipe_ingredients', finished: false};
}
export async function advanceImport(state, {env = {}, fetcher = fetch, maxRequests = 40, requestCache = null, maxOperations = 80, now = () => new Date()} = {}) {
  state.cache ??= {};
  const api = createCatalogProvider({provider: state.provider, env, fetcher, maxRequests: Math.min(maxRequests, Math.max(0, state.max_total_requests - state.requests)), cache: state.cache, requestCache, now});
  let operations=0;
  try {
    while (state.details.length || state.tasks.length) {
      if(++operations>maxOperations) throw new ImportBudget('Fortsetzung im nächsten Durchlauf.');
      if (state.requests + api.requests >= state.max_total_requests || Object.keys(state.products).length >= state.max_products) { state.capped = true; break; }
      // Fetch details before moving to the next page. Checkpoint each result.
      if (state.details.length) {
        const id = state.details[0];
        const raw = await api.product(id, state.market_id, state.service);
        if(raw === null) {state.errors.push({product_id:id,reason:'not_found'});state.capped=true;state.details.shift();continue;}
        try {
          const row = normalizeProduct(raw, {provider: state.provider, marketId: state.market_id, service: state.service,
            observedAt: now().toISOString(), market: raw.market});
          state.products[id] = row.product; state.observations[id] = row.observation;
        } catch { state.errors.push({product_id:id,reason:'invalid_product'});state.capped=true; }
        state.details.shift();
        continue;
      }
      const task = state.tasks[0];
      if(task.categoryTree) {
        const categories = await api.categories(state.market_id,state.service);
        const slugs = categories.map(c => c.slug ?? c.category).filter(v => typeof v==='string' && /^[a-z0-9-]+$/.test(v));
        if(!slugs.length) throw new Error('Keine importierbaren REWE-Kategorien gefunden.');
        state.tasks.splice(0,1,...[...new Set(slugs)].map(category => ({category,query:'',ingredientId:null,page:1})));
        continue;
      }
      const page = await api.search(task.query, task.page, state.market_id, state.service, task.category);
      state.capped ||= page.capped;
      const selectedRows = task.ingredientId && state.candidate_limit > 0 ? page.rows.slice(0,state.candidate_limit) : page.rows;
      if(selectedRows.length<page.rows.length) state.capped=true;
      for (const row of selectedRows) {
        const id = String(row.product_id ?? row.id ?? '');
        if (!/^\d{3,14}$/.test(id)) { state.capped = true; continue; }
        // Search relevance is a proposal only. No automatic food substitution.
        const ingredientIds = task.ingredientId ? [task.ingredientId] : state.ingredients.filter(i => words(row.name).includes(words(i.name))).map(i => i.id);
        for (const ingredientId of ingredientIds) state.candidates[`${ingredientId}:${id}`] = {ingredient_id: ingredientId, product_id: id, status: 'pending'};
        if (!state.products[id] && !state.details.includes(id)) state.details.push(id);
      }
      if (Number.isInteger(page.next) && page.next > task.page && page.next <= state.max_pages && page.next * (state.provider === 'reef' ? 100 : 40) <= 10000) task.page = page.next;
      else { if (page.next != null) state.capped = true; state.tasks.shift(); }
    }
    state.finished = (!state.tasks.length && !state.details.length) || state.capped && (Object.keys(state.products).length >= state.max_products || state.requests + api.requests >= state.max_total_requests);
  } catch (error) {
    if (!(error instanceof ImportBudget)) throw error;
  } finally {
    state.requests += api.requests;
    if(requestCache) state.cache={};
    else {
      let size=Object.values(state.cache).reduce((n,e)=>n+(e.size??JSON.stringify(e).length),0);
      for(const key of Object.keys(state.cache)) {
        const entry=state.cache[key];
        if(Date.parse(entry.expires_at)<=now().getTime() || !entry.expires_at || size>8000000) {
          size-=entry.size??JSON.stringify(entry).length;delete state.cache[key];
        }
      }
    }
  }
  return state;
}
export function importPayload(state, {market, reviews = [], now = new Date()} = {}) {
  const reviewed = new Map(reviews.filter(r => ['approved','rejected'].includes(r.status)).map(r => [`${r.ingredient_id}:${r.product_id}:${r.fingerprint}`,r.status]));
  return {version: 1, market, service: state.service, fetched_at: now.toISOString(), scope: state.scope,
    complete: state.finished && !state.capped, requests: state.requests, products: Object.values(state.products).map(product => ({...product, ...state.observations[product.id]})),
    mappings: Object.values(state.candidates).filter(m => state.products[m.product_id]).map(m => {
      const fingerprint = state.products[m.product_id].fingerprint;
      return {...m, fingerprint, status: reviewed.get(`${m.ingredient_id}:${m.product_id}:${fingerprint}`) ?? 'pending'};
    })};
}

import {createProviderCacheStorage} from '../_shared/provider_cache.mjs';
export function createCatalogStore({url, key, fetcher = fetch}) {
  if (!url || !key) throw new Error('Server-Datenbankzugang fehlt.');
  const headers = {apikey: key, Authorization: `Bearer ${key}`, 'content-type': 'application/json'};
  async function rest(path, init = {}) {
    const r = await fetcher(`${url}/rest/v1/${path}`, {...init, headers: {...headers, ...init.headers}, signal: AbortSignal.timeout(30000)});
    if (!r.ok) throw new Error(`Katalogspeicherung fehlgeschlagen (HTTP ${r.status}).`);
    const body = await r.text();
    return body ? JSON.parse(body) : null;
  }
  return {
    providerCache:createProviderCacheStorage({url,key,fetcher}),
    async read(marketId, service) {
      const q = new URLSearchParams({market_id: `eq.${marketId}`, service: `eq.${service}`});
      const [snapshots, jobs] = await Promise.all([
        rest(`rewe_catalog_snapshots?${q}&select=payload&limit=1`),
        rest(`rewe_catalog_jobs?${q}&select=status,requests,error,updated_at&order=created_at.desc&limit=1`),
      ]);
      return {payload: snapshots[0]?.payload ?? null, job: jobs[0] ?? null};
    },
    enqueue: (market, service, user) => rest('rpc/request_rewe_catalog', {method: 'POST', body: JSON.stringify({p_market: market, p_service: service, p_user: user})}),
    async claim() { return (await rest('rpc/claim_rewe_catalog_job', {method: 'POST', body: '{}'}))[0] ?? null; },
    async ingredients() { return rest('ingredients?select=id,name&order=id&limit=2000'); },
    publish: payload => rest('rpc/publish_rewe_catalog', {method: 'POST', body: JSON.stringify({p_payload: payload})}),
    update: (id, patch) => rest(`rewe_catalog_jobs?id=eq.${encodeURIComponent(id)}`, {method: 'PATCH', body: JSON.stringify({...patch, updated_at: new Date().toISOString(), lease_until: null}), headers: {Prefer: 'return=minimal'}}),
  };
}

import {advanceImport, importPayload, seedImport} from '../rewe-catalog/catalog.mjs';
import {createProviderCache} from '../_shared/provider_cache.mjs';
export async function processCatalogJob({store, env = {}, fetcher = fetch, now = () => new Date()}) {
  const job = await store.claim();
  if (!job) return {status: 'idle'};
  let state = job.progress;
  try {
    state ??= seedImport({ingredients: await store.ingredients(), marketId: job.market_id,
      service: job.service, provider: env.REEF_KEY ? 'reef' : 'apish', maxProducts: 2000, maxTotalRequests: 1000,
      maxCandidatesPerIngredient:4,maxPages:1});
    const requestCache=store.providerCache?createProviderCache({storage:store.providerCache,now}):null;
    await advanceImport(state, {env, fetcher, now, maxRequests: 8, requestCache});
    const previous = await store.read(job.market_id,job.service);
    if (Object.keys(state.products).length && (state.finished || !previous?.payload || previous.payload.import_id===job.id)) {
      await store.publish({...importPayload(state, {market: job.market, now: now()}),import_id:job.id});
    }
    await store.update(job.id, {progress: state, requests: state.requests, attempts: 0, error: null,
      status: state.finished ? (state.capped ? 'partial' : 'ready') : 'queued'});
    return {status: state.finished ? 'published' : 'continued', products: Object.keys(state.products).length, requests: state.requests};
  } catch {
    const attempts = job.attempts + 1;
    await store.update(job.id, {progress: state, requests: state?.requests ?? job.requests, attempts,
      status: attempts >= 3 ? 'failed' : 'queued', error: 'Import unterbrochen. Der vorherige Katalogstand bleibt erhalten.'});
    return {status: 'interrupted'};
  }
}

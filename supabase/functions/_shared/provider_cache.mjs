import {createHash, randomUUID} from 'node:crypto';

export const CACHE_TTL = {search:7*86400000, product:86400000, offers:86400000, missingProduct:3600000};
export class ProviderCacheBusy extends Error {}
export function providerCacheKey(provider, endpoint, parameters) {
  const canonical = Object.entries(parameters).sort(([a],[b])=>a.localeCompare(b)).map(([key,value])=>
    [key, ['q','query'].includes(key) ? String(value).trim().toLocaleLowerCase('de') : String(value)]);
  return `v1:${provider}:${endpoint}:${createHash('sha256').update(JSON.stringify(canonical)).digest('hex')}`;
}
const fresh = (entry, now) => entry?.cached_at && Date.parse(entry.cached_at)<=now.getTime() &&
  Number.isFinite(Date.parse(entry.expires_at)) && Date.parse(entry.expires_at)>now.getTime();
const clone = value => structuredClone(value);
export function createProviderCache({storage, now=()=>new Date(), sleep=ms=>new Promise(r=>setTimeout(r,ms)), maxWaitMs=30000}={}) {
  const pending=new Map();
  return {async load(key,{ttlMs,load,expiresAt}) {
    if(pending.has(key)) return clone(await pending.get(key));
    const work=(async()=>{
      if(!storage) return load();
      const owner=randomUUID(), started=Date.now();
      while(true) {
        const hit=await storage.get(key);
        if(fresh(hit,now())) return hit.payload;
        if(await storage.claim(key,owner)) {
          try {
            const value=await load();
            const at=now();
            const expiry=expiresAt?.(value,at) ?? new Date(at.getTime()+(typeof ttlMs==='function'?ttlMs(value):ttlMs));
            const saved=await storage.put(key,owner,{payload:value,cached_at:at.toISOString(),expires_at:expiry.toISOString()});
            if(saved===false) throw new ProviderCacheBusy('Ein neuerer Datenabruf wird gerade gespeichert.');
            return value;
          } finally { await storage.release(key,owner).catch(()=>{}); }
        }
        if(Date.now()-started>=maxWaitMs) throw new ProviderCacheBusy('Diese Daten werden bereits geladen. Bitte kurz erneut versuchen.');
        await sleep(200);
      }
    })();
    pending.set(key,work);
    try {return clone(await work);} finally {pending.delete(key);}
  }};
}

export function createProviderCacheStorage({url,key,fetcher=fetch}) {
  const headers={apikey:key,Authorization:`Bearer ${key}`,'content-type':'application/json'};
  async function rest(path,init={}) {
    const r=await fetcher(`${url}/rest/v1/${path}`,{...init,headers,signal:AbortSignal.timeout(15000)});
    if(!r.ok) throw new Error('Der gemeinsame Produktcache ist vorübergehend nicht verfügbar.');
    const body=await r.text();return body?JSON.parse(body):null;
  }
  const rpc=(name,body)=>rest(`rpc/${name}`,{method:'POST',body:JSON.stringify(body)});
  return {
    async get(requestKey) {
      const q=new URLSearchParams({request_key:`eq.${requestKey}`,select:'payload,cached_at,expires_at',limit:'1'});
      return (await rest(`market_provider_cache?${q}`))[0]??null;
    },
    claim:(requestKey,owner)=>rpc('claim_market_provider_cache',{p_key:requestKey,p_owner:owner}),
    put:(requestKey,owner,entry)=>rpc('save_market_provider_cache',{p_key:requestKey,p_owner:owner,p_payload:entry.payload,
      p_cached_at:entry.cached_at,p_expires_at:entry.expires_at}),
    release:(requestKey,owner)=>rpc('release_market_provider_cache',{p_key:requestKey,p_owner:owner}),
  };
}

export function offersExpiry(payload,at) {
  const ends=(payload.offers??[]).map(o=>o.valid_to).filter(v=>/^\d{4}-\d{2}-\d{2}$/.test(v??'')).sort();
  if(!ends.length) return new Date(at.getTime()+3600000);
  const nextUtc=Date.parse(`${ends.at(-1)}T00:00Z`)+86400000;
  const zone=new Intl.DateTimeFormat('en',{timeZone:'Europe/Berlin',timeZoneName:'shortOffset'}).formatToParts(new Date(nextUtc)).find(p=>p.type==='timeZoneName').value;
  const offset=Number(zone.match(/GMT\+(\d+)/)?.[1]??1)*3600000;
  const end=nextUtc-offset;
  return new Date(end<=at.getTime()?at.getTime()+3600000:Math.min(at.getTime()+CACHE_TTL.offers,end));
}

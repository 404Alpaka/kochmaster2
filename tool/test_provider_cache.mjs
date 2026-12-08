import test from 'node:test';
import assert from 'node:assert/strict';
import {CACHE_TTL,createProviderCache,providerCacheKey,offersExpiry,ProviderCacheBusy} from '../supabase/functions/_shared/provider_cache.mjs';
import {createCatalogProvider,normalizeProduct,advanceImport,seedImport} from '../supabase/functions/rewe-catalog/catalog.mjs';
import {createMarketOffersHandler} from '../supabase/functions/market-offers/handler.mjs';
import {processCatalogJob} from '../supabase/functions/rewe-catalog-worker/worker.mjs';
const start=Date.parse('2026-12-08T12:00Z');
const market={retailer:'rewe',id:'3200008',name:'Testmarkt',address:'',offers_url:'https://www.rewe.de/angebote/3200008/',flyer_url:'https://www.rewe.de/angebote/3200008/'};
const product=id=>({id,name:'Milch 1l',url:`https://www.rewe.de/shop/p/milch/${id}`,price:1.49,regular_price:1.49,
  grammage:'1l',price_market:market.id,price_service:'PICKUP',currency:'EUR'});
function memoryStorage(now) {
  const rows=new Map();
  return {rows,async get(k){return structuredClone(rows.get(k)??null);},async claim(k,owner){
    const row=rows.get(k);
    if(row && (Date.parse(row.expires_at)>now().getTime()||Date.parse(row.lease_until)>now().getTime()))return false;
    rows.set(k,{...row,lease_owner:owner,lease_until:new Date(now().getTime()+90000).toISOString()});return true;
  },async put(k,owner,entry){if(rows.get(k)?.lease_owner!==owner)return false;rows.set(k,structuredClone(entry));return true;},
  async release(k,owner){if(rows.get(k)?.lease_owner===owner){rows.get(k).lease_owner=null;rows.get(k).lease_until=null;}}};
}
test('keys share equivalent queries while separating providers, pages, stores and services',()=>{
  assert.equal(providerCacheKey('apish','search',{q:' Milch ',page:1}),providerCacheKey('apish','search',{page:'1',q:'milch'}));
  const keys=['apish','reef'].flatMap(p=>['100','200'].flatMap(m=>['pickup','delivery'].map(s=>providerCacheKey(p,'product',{id:'100',market_id:m,service:s}))));
  assert.equal(new Set(keys).size,8);
});
test('new process reads saved response; observation date does not become fresh again',async()=>{
  let time=start,calls=0;const now=()=>new Date(time),storage=memoryStorage(now);
  const fetcher=async()=>{calls++;return Response.json(product('1042422'));};
  const api=()=>createCatalogProvider({env:{APISH_KEY:'private-test'},fetcher,now,requestCache:createProviderCache({storage,now})});
  const first=await api().product('1042422',market.id,'pickup');
  time+=23*3600000;
  const secondApi=api(),second=await secondApi.product('1042422','999999','pickup');
  assert.equal(calls,1);assert.equal(secondApi.requests,0);assert.equal(second.fetched_at,first.fetched_at);
  assert.equal(normalizeProduct(second,{provider:'apish',marketId:'999999',service:'pickup',observedAt:now().toISOString()}).observation.scope_matches,false);
  assert.equal(normalizeProduct(second,{provider:'apish',marketId:market.id,service:'pickup',observedAt:now().toISOString()}).observation.observed_at,first.fetched_at);
  time+=2*3600000;await api().product('1042422',market.id,'pickup');assert.equal(calls,2);
  assert(!JSON.stringify([...storage.rows]).includes('private-test'));
});
test('simultaneous cold instances perform a single provider call, with independent returned objects',async()=>{
  const now=()=>new Date(start),storage=memoryStorage(now);let calls=0;
  const cache=()=>createProviderCache({storage,now,sleep:()=>new Promise(r=>setTimeout(r,1))});
  const load=async()=>{calls++;await new Promise(r=>setTimeout(r,8));return {name:'original'};};
  const key=providerCacheKey('apish','product',{id:1});
  const [a,b]=await Promise.all([cache().load(key,{ttlMs:CACHE_TTL.product,load}),cache().load(key,{ttlMs:CACHE_TTL.product,load})]);
  assert.equal(calls,1);a.name='changed';assert.equal(b.name,'original');assert.equal(storage.rows.get(key).payload.name,'original');
});
test('search metadata is reused for seven days and missing products only for one hour',async()=>{
  let time=start,calls=0;const now=()=>new Date(time),storage=memoryStorage(now);
  const fetcher=async url=>{calls++;return new URL(url).pathname.endsWith('/product')?new Response('',{status:404}):Response.json({items:[],next_page:null});};
  const api=()=>createCatalogProvider({env:{APISH_KEY:'x'},fetcher,now,requestCache:createProviderCache({storage,now})});
  await api().search('Milch',1,market.id,'pickup');await api().product('999999',market.id,'pickup');
  await api().product('999999',market.id,'pickup');assert.equal(calls,2);
  time+=2*3600000;await api().product('999999',market.id,'pickup');assert.equal(calls,3);
  time=start+6*86400000;await api().search('milch',1,'999999','delivery');assert.equal(calls,3);
  time=start+8*86400000;await api().search('Milch',1,market.id,'pickup');assert.equal(calls,4);
});
test('errors release the lock; unavailable storage never silently creates billable calls',async()=>{
  const now=()=>new Date(start),storage=memoryStorage(now),key=providerCacheKey('apish','product',{id:1});let calls=0;
  const cache=createProviderCache({storage,now});
  await assert.rejects(cache.load(key,{ttlMs:1000,load:async()=>{calls++;throw Error('offline');}}));
  await cache.load(key,{ttlMs:1000,load:async()=>{calls++;return 'recovered';}});assert.equal(calls,2);
  const failed=createProviderCache({storage:{get:async()=>{throw Error('DB offline');}},now});
  await assert.rejects(failed.load(key,{ttlMs:1000,load:async()=>{calls++;}}));assert.equal(calls,2);
  const blocked=createProviderCache({storage:{get:async()=>null,claim:async()=>false},now,maxWaitMs:0});
  await assert.rejects(blocked.load(key,{ttlMs:1000,load:async()=>{calls++;}}),ProviderCacheBusy);assert.equal(calls,2);
});
test('a later import job uses saved ingredient discovery and products without new credits',async()=>{
  const now=()=>new Date(start),storage=memoryStorage(now);let calls=0,job=0,requests;
  const store={providerCache:storage,claim:async()=>({id:`job${job++}`,market_id:market.id,service:'pickup',market,attempts:0,requests:0}),
    ingredients:async()=>[{id:'milk',name:'Milch'}],read:async()=>({payload:null}),publish:async()=>{},update:async(id,p)=>{requests=p.requests;}};
  const fetcher=async url=>{calls++;return Response.json(new URL(url).pathname.endsWith('/search')?{items:[{id:'1042422'}],next_page:null}:product('1042422'));};
  await processCatalogJob({store,env:{APISH_KEY:'x'},now,fetcher});assert.equal(calls,2);assert.equal(requests,2);
  await processCatalogJob({store,env:{APISH_KEY:'x'},now,fetcher});assert.equal(calls,2);assert.equal(requests,0);
});
test('large cached imports yield checkpoints even when no requests consume the provider budget',async()=>{
  const now=()=>new Date(start),storage=memoryStorage(now),state=seedImport({ingredients:[],marketId:market.id});
  state.details=Array.from({length:15},(_,i)=>String(1000+i));
  for(const id of state.details)storage.rows.set(providerCacheKey('apish','product',{id}),{payload:{...product(id),fetched_at:now().toISOString()},cached_at:now().toISOString(),expires_at:new Date(start+CACHE_TTL.product).toISOString()});
  await advanceImport(state,{now,requestCache:createProviderCache({storage,now}),maxRequests:1,maxOperations:10,fetcher:async()=>{throw Error('No paid calls expected');}});
  assert.equal(state.requests,0);assert.equal(Object.keys(state.products).length,10);assert.equal(state.finished,false);
});
test('offer responses survive cold starts for 24 hours and refresh at week boundaries in Berlin',async()=>{
  let time=start,calls=0;const now=()=>new Date(time),storage=memoryStorage(now);
  const fetcher=async url=>{calls++;return Response.json({market:new URL(url).searchParams.get('market'),valid:'7.12. bis 13.12.',offers:[
    {id:'12345',title:'Tomaten',price:1.49,details:['je 500-g-Schale'],week:'2026/50'}],next_page:null});};
  const handler=()=>createMarketOffersHandler({env:{APISH_KEY:'x'},now,fetcher,requestCache:createProviderCache({storage,now})});
  const request=()=>new Request('https://local',{method:'POST',body:JSON.stringify({action:'offers',market})});
  assert.equal((await handler()(request())).status,200);time+=12*3600000;
  assert.equal((await handler()(request())).status,200);assert.equal(calls,1);
  time+=13*3600000;assert.equal((await handler()(request())).status,200);assert.equal(calls,2);
  const payload={offers:[{valid_to:'2026-12-13'}]};
  assert.equal(offersExpiry(payload,new Date('2026-12-13T21:00Z')).toISOString(),'2026-12-13T23:00:00.000Z');
  assert.equal(offersExpiry({offers:[{valid_to:'2026-03-29'}]},new Date('2026-03-29T20:00Z')).toISOString(),'2026-03-29T22:00:00.000Z');
});

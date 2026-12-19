import test from 'node:test';
import assert from 'node:assert/strict';
import {packSize,date,normalizeProduct,seedImport,advanceImport,importPayload} from '../supabase/functions/rewe-catalog/catalog.mjs';
import {createCatalogHandler} from '../supabase/functions/rewe-catalog/handler.mjs';
import {processCatalogJob} from '../supabase/functions/rewe-catalog-worker/worker.mjs';
const now=()=>new Date('2026-12-08T12:00:00Z');
const market={retailer:'rewe',id:'3200008',name:'Testmarkt',address:'',offers_url:'https://www.rewe.de/angebote/3200008/',flyer_url:'https://www.rewe.de/angebote/3200008/'};
const product=(id='1042422')=>({id,name:'Milch 1l',brand:'Test',url:`https://www.rewe.de/shop/p/milch/${id}`,grammage:'1l',price:1.49,regular_price:1.99,deposit:0,
  price_market:market.id,price_service:'PICKUP',currency:'EUR',allergens:['MILK'],tags:['Vegetarisch'],offer_valid_to:'2026-12-13'});
const context={provider:'apish',marketId:market.id,service:'pickup',observedAt:now().toISOString()};
test('packs and dates remain conservative for ambiguous / variable quantities',()=>{
  assert.deepEqual(packSize('6 x 0,5l'),{pack_quantity:3000,pack_unit:'ml'});
  for(const s of ['ca. 120g','400g, Abtropfgewicht 240g','200-300g','je kg','500g/300g']) assert.deepEqual(packSize(s),{});
  assert.equal(date('2026-02-31'),null);assert.equal(date('2026-13-01'),null);
});
test('scope, source timestamps, zero deposit and allergens are preserved',()=>{
  const result=normalizeProduct({...product(),fetched_at:'2026-12-01T10:00:00Z'},context);
  assert.equal(result.observation.scope_matches,true);assert.equal(result.observation.deposit_cents,0);
  assert.equal(result.observation.observed_at,'2026-12-01T10:00:00.000Z');assert.deepEqual(result.product.allergens,['Milch']);
  assert.equal(normalizeProduct({...product(),price_market:'9999999'},context).observation.scope_matches,false);
  assert.equal(normalizeProduct({...product(),price_service:'DELIVERY'},context).observation.scope_matches,false);
  assert.equal(normalizeProduct({...product(),allergens:['unbekannt']},context).product.allergens,null);
  assert.equal(normalizeProduct({...product(),served_market_matches_request:false},context).observation.scope_matches,false);
  assert.throws(()=>normalizeProduct({...product(),url:'https://evil.invalid/1042422'},context));
});
test('bounded imports resume all pages, deduplicate products and never auto-approve relevance',async()=>{
  let calls=0;
  const state=seedImport({ingredients:[{id:'milk',name:'Milch'}],marketId:market.id});
  const fetcher=async url=>{
    calls++;const u=new URL(url);assert.equal(u.hostname,'api.api.sh');
    if(u.pathname.endsWith('/product'))return Response.json(product(u.searchParams.get('id')));
    const page=Number(u.searchParams.get('page'));
    return Response.json({items:[{id:'1042422'},{id:page===1?'2235048':'1042422'}],next_page:page===1?2:null});
  };
  for(let n=0;n<6 && !state.finished;n++) await advanceImport(state,{env:{APISH_KEY:'test-secret'},fetcher,maxRequests:1,now});
  assert.equal(calls,4);assert.equal(state.finished,true);assert.equal(Object.keys(state.products).length,2);
  const payload=importPayload(state,{market,now:now()});assert(payload.mappings.every(m=>m.status==='pending'));
  const reviews=[{...payload.mappings[0],status:'approved'}];
  assert.equal(importPayload(state,{market,reviews,now:now()}).mappings.filter(m=>m.status==='approved').length,1);
  reviews[0].fingerprint='changed';assert(importPayload(state,{market,reviews,now:now()}).mappings.every(m=>m.status==='pending'));
  assert(!JSON.stringify(state).includes('test-secret'));
});
test('request budgets stop jobs as partial',async()=>{
  const state=seedImport({ingredients:[{id:'milk',name:'Milch'}],marketId:market.id,maxTotalRequests:2});
  await advanceImport(state,{env:{APISH_KEY:'x'},now,fetcher:async url=>Response.json(new URL(url).pathname.endsWith('/search')?{items:[{id:'1042422'},{id:'2235048'}],next_page:2}:product()),maxRequests:5});
  assert.equal(state.requests,2);assert.equal(state.finished,true);assert.equal(state.capped,true);
  assert.equal(importPayload(state,{market,now:now()}).complete,false);
});
test('Reef transport sends the customer market and service, category pagination and envelope',async()=>{
  const state=seedImport({ingredients:[],marketId:market.id,provider:'reef',categories:['milch']});
  const fetcher=async(url,init)=>{
    assert.equal(new URL(url).hostname,'api.reefapi.com');const body=JSON.parse(init.body);
    assert.equal(body.market_id,market.id);assert.equal(body.service,'pickup');
    return Response.json({ok:true,data:new URL(url).pathname.endsWith('/category')?
      {results:[{product_id:'1042422'}],has_more:false}:product()});
  };
  await advanceImport(state,{env:{REEF_KEY:'x'},fetcher,maxRequests:3,now});assert.equal(state.finished,true);
});
test('anonymous reads cannot enqueue billable imports; authenticated requests are shared',async()=>{
  let enqueues=0;
  const store={read:async()=>({payload:null,job:{status:'queued'}}),enqueue:async()=>enqueues++};
  const handler=createCatalogHandler({store,importsEnabled:true,authenticate:async req=>req.headers.get('authorization')==='Bearer valid'?'user':null});
  const request=(action,auth)=>new Request('https://local/catalog',{method:'POST',headers:auth?{authorization:auth}:{},body:JSON.stringify({action,market,service:'pickup'})});
  assert.equal((await handler(request('catalog'))).status,200);
  assert.equal((await handler(request('request'))).status,401);assert.equal(enqueues,0);
  assert.equal((await handler(request('request','Bearer valid'))).status,200);assert.equal(enqueues,1);
});
test('worker checkpoints interrupted imports and leaves existing snapshots untouched',async()=>{
  let patch,published=0;
  const store={claim:async()=>({id:'job',market_id:market.id,market,service:'pickup',attempts:2,requests:0}),
    ingredients:async()=>[{id:'milk',name:'Milch'}],read:async()=>({payload:{import_id:'previous'}}),
    publish:async()=>published++,update:async(id,p)=>{patch=p;}};
  await processCatalogJob({store,env:{APISH_KEY:'x'},now,fetcher:async()=>{throw new Error('test failure');}});
  assert.equal(published,0);assert.equal(patch.status,'failed');assert.equal(patch.requests,1);
});

test('REWE unit prices do not change pack sizes or review fingerprints',()=>{
  const normalize = fields => normalizeProduct({...product(), ...fields}, context).product;
  const tomatoes = normalize({grammage:'250g (1 kg = 4,36 €)'});
  assert.equal(tomatoes.pack_quantity,250);
  assert.equal(tomatoes.pack_unit,'g');
  assert.equal(tomatoes.fingerprint,normalize({grammage:'250g'}).fingerprint);
  assert.deepEqual(packSize('6 × 0,5l (1 l = 1.20 EUR)'),{pack_quantity:3000,pack_unit:'ml'});
  assert.equal(normalize({grammage:' ',pack_size:'125 g (100 g = 1,20 €)'}).pack_quantity,125);
  for(const grammage of ['1 Stück ca. 140 g (1 kg = 2,89 €)','1 Stück ca. 100 g (1 kg = 13,30 €)',
    '400g (240g)','400g (Abtropfgewicht 240g) (1 kg = 3,50 €)','(1 kg = 4,36 €)','200–300 g (1 kg = 5,00 €)']){
    assert.equal(normalize({grammage,pack_size:'100g'}).pack_quantity,undefined);
  }
});

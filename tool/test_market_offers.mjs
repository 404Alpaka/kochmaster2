import {strict as assert} from 'node:assert';
import {createProviders, packageSize, rewePeriod, cents} from '../supabase/functions/market-offers/providers.mjs';
import {createMarketOffersHandler} from '../supabase/functions/market-offers/handler.mjs';

const now = () => new Date('2026-12-08T12:00:00Z');
const market = {retailer:'rewe', id:'3200008', name:'REWE Test', address:'Teststraße 1, 10115 Berlin',
  offers_url:'https://www.rewe.de/angebote/3200008/', flyer_url:'https://www.rewe.de/angebote/3200008/'};
const product = {id:'tomato',title:'Rispentomaten',details:['je 500-g-Schale'],price:1.49,unit_price:'1 kg = 2,98 €',category:'obst-und-gemuese',week:'2026/50',bonus_credit:.1};
const json = value => new Response(JSON.stringify(value), {headers:{'content-type':'application/json'}});
assert.equal(cents(1.49),149); assert.equal(cents('1,49'),null); assert.equal(cents(-1),null);
assert.deepEqual(packageSize('je 500-g-Schale, (1 kg = 2,98 €)'),{pack_quantity:500,pack_unit:'g'});
assert.deepEqual(packageSize('1,5 l Flasche'),{pack_quantity:1500,pack_unit:'ml'});
for (const value of ['2 x 500 g','300 g - 500 g','300–500 g','ab 500 g','500 g oder 1 kg','Preis pro kg']) assert.deepEqual(packageSize(value),{},value);
for (const value of ['je 1 kg','100 g','je 500 g']) assert.deepEqual(packageSize(value),{},'loose goods are not packages');
assert.deepEqual(rewePeriod('7.12. bis 13.12.','2026/50',now()),{valid_from:'2026-12-07',valid_to:'2026-12-13'});
assert.deepEqual(rewePeriod('28.12. bis 3.1.','2026/53',now()),{valid_from:'2026-12-28',valid_to:'2027-01-03'});
assert.deepEqual(rewePeriod('29.12. bis 4.1.','2026/01',new Date('2026-01-01')),{valid_from:'2025-12-29',valid_to:'2026-01-04'});
assert.deepEqual(rewePeriod('31.2. bis 3.3.','2026/09',now()),{});

let calls = 0;
const fetcher = async (input, options) => {
  const url = new URL(input); calls++;
  assert.equal(url.host,'api.api.sh'); assert.equal(options.headers['x-api-key'],'server-test-key');
  if (url.pathname.endsWith('/markets')) return json({markets:[{id:'3200008',name:'REWE',street:'Straße 1',postcode:'10115',city:'Berlin',offers_url:market.offers_url}],next_page:null});
  assert.equal(url.searchParams.get('market'),'3200008');
  return json({market:'3200008',valid:'7.12. bis 13.12.',total:3,
    offers:url.searchParams.get('page') === '1' ? [product,{...product,category:'top-angebote'}] : [{...product,id:'milk',title:'Milch',details:['1 l']}],
    next_page:url.searchParams.get('page') === '1' ? 2 : null});
};
const providers = createProviders({env:{APISH_KEY:'server-test-key'},fetcher,now});
assert.equal((await providers.search('rewe','10115')).markets[0].address,'Straße 1, 10115 Berlin');
const batch = await providers.offers(market);
assert.equal(batch.offers.length,2); assert.equal(batch.complete,true); assert.equal(batch.offers[0].bonus_cents,10); assert.equal(batch.offers[0].price_cents,149);
assert.equal(batch.offers[0].pack_quantity,500);
const mismatch = createProviders({env:{APISH_KEY:'test'},now,fetcher:async () => json({market:'999',offers:[]})});
await assert.rejects(() => mismatch.offers(market),/anderen Markt/);
const partial = createProviders({env:{APISH_KEY:'test'},now,fetcher:async () => json({market:'3200008',valid:'unbekannt',offers:[product],next_page:null})});
assert.equal((await partial.offers(market)).complete,false);
const repeatedPage = createProviders({env:{APISH_KEY:'test'},now,fetcher:async () => json({market:'3200008',valid:'7.12. bis 13.12.',offers:[product],next_page:1})});
assert.equal((await repeatedPage.offers(market)).complete,false);

const edekaMarket = {retailer:'edeka',id:'071600',name:'EDEKA Test',address:'Teststraße 2',offers_url:'https://www.edeka.de/maerkte/071600/angebote/',flyer_url:'https://www.edeka.de/maerkte/071600/prospekte/'};
const edeka = createProviders({env:{APIFY_TOKEN:'private-test',EDEKA_DATASET_ID:'dataset-test'},now,fetcher:async (input,options) => {
  assert.equal(options.headers.Authorization,'Bearer private-test'); assert.equal(new URL(input).hostname,'api.apify.com');
  assert.match(new URL(input).pathname,/datasets\/dataset-test\/items/);
  const row = {marketShortId:'071600',marketName:'EDEKA Test',marketZip:'10115',marketStreet:'Straße 2',marketCity:'Berlin',offerId:'one',title:'Tomaten',description:'500g',price:1.11,isAppOffer:true,
    validFrom:'2026-12-07',validTo:'2026-12-12',scrapedAt:'2026-12-07T08:00:00Z'};
  return json([row,{...row,offerId:'expired',changeType:'EXPIRED'},{...row,marketShortId:'402321',offerId:'another'}]);
}});
assert.equal((await edeka.search('edeka','10115')).markets.length,2);
const edekaBatch = await edeka.offers(edekaMarket);
assert.equal(edekaBatch.offers.length,1); assert.equal(edekaBatch.offers[0].app_only,true); assert.equal(edekaBatch.complete,false);
assert.equal(edekaBatch.fetched_at,'2026-12-07T08:00:00.000Z');

const request = body => new Request('https://app.example/functions/v1/market-offers',{method:'POST',body:JSON.stringify(body)});
calls = 0;
const handler = createMarketOffersHandler({env:{APISH_KEY:'server-test-key'},fetcher,now});
assert.equal((await handler(request({action:'status'}))).status,200); assert.equal(calls,0);
assert.equal((await handler(request({action:'offers',market}))).status,200); assert.equal(calls,2);
await handler(request({action:'offers',market})); assert.equal(calls,2,'shared cache must avoid duplicate provider calls');
const absent = createMarketOffersHandler({now,fetcher:async () => { throw Error('Must not fetch'); }});
const unavailable = await absent(request({action:'offers',market}));
assert.equal(unavailable.status,503); assert.equal((await unavailable.json()).code,'not_configured');
assert.equal((await handler(request({action:'offers',market:{...market,id:'../secret'}}))).status,400);
assert.equal((await handler(request({action:'search',retailer:'rewe',query:'a'}))).status,400);
assert.equal((await handler(request({action:'search',retailer:'rewe',query:'Berlin',page:-1}))).status,400);
assert.equal((await handler(new Request('https://app.example',{method:'OPTIONS'}))).status,200);
assert.equal((await handler(new Request('https://app.example'))).status,405);
const noSecrets = JSON.stringify(await (await handler(request({action:'offers',market}))).json());
assert.ok(!noSecrets.includes('server-test-key'));
assert.equal((await handler(request({action:'search',retailer:'rewe',query:'x'.repeat(5000)}))).status,400);
assert.equal((await handler(request(null))).status,400);
const taskProvider = createProviders({env:{APIFY_TOKEN:'test',EDEKA_TASK_ID:'task-id'},now,fetcher:async input => {
  const url = new URL(input);
  if (url.pathname.includes('/actor-tasks/')) {
    assert.equal(url.searchParams.get('status'),'SUCCEEDED');
    return json({data:{defaultDatasetId:'dataset-last'}});
  }
  assert.match(url.pathname,/datasets\/dataset-last\/items/); return json([]);
}});
assert.deepEqual((await taskProvider.search('edeka','Berlin')).markets,[]);
console.log('PASS: REWE pagination, date boundaries, pack sizes, provider isolation, EDEKA dataset, server cache, validation and setup state.');

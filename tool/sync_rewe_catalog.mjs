// Operator import / resume / reviewed mappings. Dry-run is the default.
import {readFile,mkdir,writeFile,rename} from 'node:fs/promises';
import {resolve,dirname} from 'node:path';
import {seedImport,advanceImport,importPayload} from '../supabase/functions/rewe-catalog/catalog.mjs';
import {createCatalogStore} from '../supabase/functions/rewe-catalog/store.mjs';
import {createProviderCache} from '../supabase/functions/_shared/provider_cache.mjs';
const args = process.argv.slice(2);
const value = (name,fallback) => {const i=args.indexOf(name);return i<0?fallback:args[i+1];};
const flag = name => args.includes(name);
const number = (name,fallback,max) => {const n=Number(value(name,fallback));if(!Number.isInteger(n)||n<1||n>max)throw new Error(`Ungültig: ${name}`);return n;};
const marketId = value('--market');
if(!/^\d{3,12}$/.test(marketId??'')) throw new Error('Bitte --market mit einer konkreten REWE-Markt-ID angeben. Kunden wählen ihre Filiale in der App.');
const provider=value('--provider','apish'),service=value('--service','pickup');
const source=JSON.parse(await readFile(value('--recipes','supabase/data/zutio_recipes_20261207.json'),'utf8'));
const ingredients=[...new Map(source.recipes.flatMap(r=>r.ingredients).map(i=>[i.ingredient_id,{id:i.ingredient_id,name:i.name}])).values()];
const market={retailer:'rewe',id:marketId,name:value('--name',`REWE ${marketId}`),address:'',
  offers_url:`https://www.rewe.de/angebote/${marketId}/`,flyer_url:`https://www.rewe.de/angebote/${marketId}/`};
const checkpoint=resolve(value('--checkpoint',`build/rewe-catalog/${marketId}-${service}-${provider}.json`));
const env={...process.env};
try {for(const match of (await readFile('.env.market-offers','utf8')).matchAll(/^([A-Z_]+)\s*=\s*["']?([^\r\n"']+)/gm)) env[match[1]]??=match[2].trim();} catch { /* Environment variables also work on the server. */ }
const initial=()=>seedImport({ingredients,marketId,service,provider,
  categories:(value('--categories','')).split(',').filter(Boolean),allCategories:flag('--all-categories'),
  maxProducts:number('--max-products',2000,10000),maxTotalRequests:number('--max-total-requests',6000,30000)});
let state;
try {state=flag('--fresh')?initial():JSON.parse(await readFile(checkpoint,'utf8'));} catch {state=initial();}
if(state.market_id!==marketId||state.service!==service||state.provider!==provider) throw new Error('Fortsetzung gehört zu einem anderen Importbereich. Andere Checkpoint-Datei verwenden.');
if(flag('--refresh-prices')) {
  state.details=Object.keys(state.products);state.tasks=[];state.products={};state.observations={};state.cache={};
  state.requests=0;state.finished=false;state.capped=false;
}
const maxRequests=number('--max-requests',40,1000);
if(!flag('--run')) {
  console.log(JSON.stringify({mode:'dry-run',market:marketId,service,provider,ingredients:ingredients.length,
    tasks:state.tasks.length,products:Object.keys(state.products).length,maxRequests,
    maxCreditsThisRun:maxRequests*(provider==='reef'?3:1),maxTotalRequests:state.max_total_requests,
    note:'Keine Netzwerkaufrufe. --run startet den begrenzten Import; --publish veröffentlicht atomar in Supabase.'},null,2));
} else {
  await mkdir(dirname(checkpoint),{recursive:true});
  const save=async()=>{await writeFile(`${checkpoint}.tmp`,JSON.stringify(state));await rename(`${checkpoint}.tmp`,checkpoint);};
  const catalogStore=env.SUPABASE_URL && env.SUPABASE_SERVICE_ROLE_KEY?
    createCatalogStore({url:env.SUPABASE_URL,key:env.SUPABASE_SERVICE_ROLE_KEY}):null;
  const requestCache=catalogStore?createProviderCache({storage:catalogStore.providerCache}):null;
  try {await advanceImport(state,{env,maxRequests,requestCache});} finally {await save();}
  const reviews=flag('--reviews')?JSON.parse(await readFile(value('--reviews'),'utf8')):[];
  const payload=importPayload(state,{market,reviews});
  await writeFile(checkpoint.replace(/\.json$/,'.snapshot.json'),JSON.stringify(payload,null,2));
  await writeFile(checkpoint.replace(/\.json$/,'.review.json'),JSON.stringify(payload.mappings,null,2));
  if(flag('--publish')) {
    const url=env.SUPABASE_URL;
    if(!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url??'')) throw new Error('SUPABASE_URL fehlt oder ist ungültig.');
    await createCatalogStore({url,key:env.SUPABASE_SERVICE_ROLE_KEY}).publish(payload);
  }
  console.log(JSON.stringify({finished:state.finished,complete:payload.complete,scope:payload.scope,
    products:payload.products.length,mappings:payload.mappings.length,requests:state.requests,
    published:flag('--publish'),checkpoint},null,2));
}

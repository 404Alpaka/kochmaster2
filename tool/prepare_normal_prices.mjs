// Import a supplied price list. No retailer calls. Publishing is explicit.
import {readFile, writeFile, mkdir} from 'node:fs/promises';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {normalizeProduct} from '../supabase/functions/rewe-catalog/catalog.mjs';
import {createCatalogStore} from '../supabase/functions/rewe-catalog/store.mjs';

const [path,option] = process.argv.slice(2);
if (!path || (option && option !== '--publish')) throw Error('node tool/prepare_normal_prices.mjs <Datei.json> [--publish]');
const input=JSON.parse(await readFile(path,'utf8'));
const marketId=String(input.market_id), service=input.service;
if(!/^\d{3,12}$/.test(marketId)||!['pickup','delivery'].includes(service)||!Array.isArray(input.products)) throw Error('Markt, Service oder Produktliste fehlt.');
const stamp=new Date();
let store;
let base;
if(option==='--publish'){
  const url=process.env.SUPABASE_URL;
  if(!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url??'')) throw Error('Supabase-Projekt fehlt.');
  store=createCatalogStore({url,key:process.env.SUPABASE_SERVICE_ROLE_KEY});
  const current=await store.read(marketId,service);
  if(['queued','running'].includes(current.job?.status)) throw Error('Katalogimport läuft.');
  base=current.payload;
}
const products=new Map((base?.products??[]).map(p=>[p.id,p]));
// Existing reviews are authoritative in Supabase; never resubmit a cached approval.
const mappings=new Map((base?.mappings??[]).map(m=>[[m.ingredient_id,m.product_id].join(':'),{...m,status:'pending'}]));
let imported=0;
for(const row of input.products){
  const at=new Date(row.fetched_at);
  if(typeof row.fetched_at!=='string'||!Number.isFinite(+at)||at>stamp||row.currency!=='EUR'||row.available!==true||
      typeof row.regular_price!=='number'||row.regular_price<=0||row.on_offer!==false||row.app_only||row.is_app_offer||
      (row.price!=null&&row.price!==row.regular_price))throw Error('Kein eindeutiger Normalpreis: '+row.id);
  const {product,observation}=normalizeProduct({...row,price:row.regular_price},{provider:'file',marketId,service,observedAt:at.toISOString()});
  if(!observation.scope_matches||!observation.available||!observation.regular_cents||!product.pack_quantity)throw Error('Filialbezug oder Packung fehlt: '+product.id);
  const old=products.get(product.id);
  if(old&&Date.parse(old.observed_at)>=+at)continue;
  if(old&&old.fingerprint!==product.fingerprint)throw Error('Geänderte Produktidentität bitte vorab prüfen: '+product.id);
  products.set(product.id,{...product,...observation});
  imported++;
  if(row.ingredient_ids!=null&&!Array.isArray(row.ingredient_ids))throw Error('Zutatenliste erwartet');
  for(const id of row.ingredient_ids??[]){
    if(typeof id!=='string'||!id.trim())throw Error('Ungültige Zutat');
    const key=[id,product.id].join(':');
    if(!mappings.has(key))mappings.set(key,{ingredient_id:id,product_id:product.id,fingerprint:product.fingerprint,status:'pending'});
  }
}
const link='https://www.rewe.de/angebote/'+marketId+'/';
const payload={version:1,market:base?.market??{retailer:'rewe',id:marketId,name:input.name||'REWE '+marketId,address:input.address||'',offers_url:link,flyer_url:link},
  service,fetched_at:stamp.toISOString(),scope:'recipe_ingredients',complete:false,requests:0,products:[...products.values()],mappings:[...mappings.values()]};
const raw=JSON.stringify(payload);
if(products.size>10000||Buffer.byteLength(raw)>15000000)throw Error('Katalog überschreitet das Importlimit.');
const audit=spawnSync('dart',[fileURLToPath(new URL('./price_review.dart',import.meta.url))],{input:raw,encoding:'utf8',maxBuffer:16000000});
if(audit.status!==0)throw Error(audit.stderr||'Dart nicht verfügbar');
const queue=JSON.parse(audit.stdout);
const dir='build/normal-prices/'+marketId+'-'+service;
await mkdir(dir,{recursive:true});
await writeFile(dir+'/snapshot.json',raw);
await writeFile(dir+'/review.json',JSON.stringify(queue,null,2));
if(store&&imported)await store.publish(payload);
console.log({products:products.size,imported,due:queue.due.length,published:Boolean(store&&imported),dir});

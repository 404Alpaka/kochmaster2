import {validateMarket} from '../market-offers/handler.mjs';
const headers = {'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Content-Type': 'application/json; charset=utf-8'};
export function createCatalogHandler({store, authenticate = async () => null, importsEnabled = false} = {}) {
  return async request => {
    const reply = (data, status = 200) => new Response(JSON.stringify(data), {status, headers});
    if (request.method === 'OPTIONS') return reply({});
    if (request.method !== 'POST') return reply({error: 'Nur POST ist erlaubt.'}, 405);
    try {
      const reader=request.body?.getReader();let size=0,body='';const decoder=new TextDecoder();
      if(reader) {try {while(true) {const {done,value}=await reader.read();if(done)break;
        size+=value.byteLength;if(size>4096) {await reader.cancel();return reply({error:'Anfrage zu groß.'},400);}
        body+=decoder.decode(value,{stream:true});} body+=decoder.decode();} finally {reader.releaseLock();}}
      const input = JSON.parse(body), market = validateMarket(input.market);
      if (market.retailer !== 'rewe' || !['pickup','delivery'].includes(input.service)) return reply({error: 'REWE-Filiale und Einkaufsart wählen.'}, 400);
      if (input.action === 'request') {
        if (!importsEnabled) return reply({error: 'Katalogimporte sind auf dem Server noch nicht freigeschaltet.'}, 503);
        const user = await authenticate(request);
        if (!user) return reply({error: 'Bitte anmelden, um den Katalog einer neuen Filiale anzufordern.'}, 401);
        try { await store.enqueue(market, input.service, user); }
        catch { return reply({error: 'Das Importlimit ist erreicht. Bitte den vorhandenen Stand nutzen oder später erneut versuchen.'}, 429); }
      } else if (input.action !== 'catalog') return reply({error: 'Unbekannte Katalogaktion.'}, 400);
      const result = await store.read(market.id, input.service);
      return reply({market, service: input.service, imports_enabled: importsEnabled,
        catalog: result?.payload ?? null, job: result?.job ?? null});
    } catch { return reply({error: 'Der Produktkatalog konnte nicht geladen werden. Bitte erneut versuchen.'}, 503); }
  };
}

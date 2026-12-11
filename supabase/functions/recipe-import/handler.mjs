import {extractRecipeDocument,validateRecipeUrl,defaultRecipeHosts} from './recipe_document.mjs';
const headers = {'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods':'POST, OPTIONS','Content-Type':'application/json; charset=utf-8'};
async function boundedText(stream,limit) {
  const reader = stream?.getReader();
  if (!reader) throw new Error('Die Seite ist leer.');
  const decoder = new TextDecoder(); let text = ''; let size = 0;
  try {
    while (true) { const {done,value} = await reader.read(); if (done) break;
      size += value.byteLength; if (size > limit) throw new Error('Die Daten sind zu groß. Bitte Rezepttext einfügen.');
      text += decoder.decode(value,{stream:true}); }
    return text + decoder.decode();
  } finally { await reader.cancel(); }
}
export function createRecipeImportHandler({hosts = defaultRecipeHosts,fetchPage = fetch} = {}) {
  const requests = new Map();
  return async request => {
    if (request.method === 'OPTIONS') return new Response('ok',{headers});
    const reply = (value,status = 200) => new Response(JSON.stringify(value),{status,headers});
    if (request.method !== 'POST') return reply({error:'Nur POST ist erlaubt.'},405);
    const ip = request.headers.get('x-forwarded-for')?.split(',')[0] ?? 'unknown';
    const minute = Math.floor(Date.now()/60000); const rate = requests.get(ip);
    if (rate?.minute === minute && rate.count >= 10) return reply({error:'Bitte eine Minute warten und erneut versuchen.'},429);
    if (requests.size > 10000) requests.clear();
    requests.set(ip,{minute,count:rate?.minute === minute ? rate.count + 1 : 1});
    try {
      const body = await boundedText(request.body,4096);
      let url = validateRecipeUrl(JSON.parse(body).url,hosts);
      const signal = AbortSignal.timeout(12000);
      for (let redirect = 0; redirect <= 3; redirect++) {
        const response = await fetchPage(url,{redirect:'manual',signal,headers:{'Accept':'text/html','User-Agent':'KochmasterRecipeImport/1.0'}});
        if (response.status >= 300 && response.status < 400) {
          const location = response.headers.get('location'); await response.body?.cancel();
          if (!location) throw new Error('Die Rezeptseite hat ungültig weitergeleitet.');
          url = validateRecipeUrl(new URL(location,url).href,hosts); continue;
        }
        if (!response.ok || !response.headers.get('content-type')?.toLowerCase().includes('text/html')) throw new Error('Die Rezeptseite konnte nicht geladen werden. Bitte Rezepttext einfügen.');
        return reply({text:extractRecipeDocument(await boundedText(response.body,2_000_000)),source:url.href});
      }
      throw new Error('Die Rezeptseite leitet zu oft weiter.');
    } catch (error) {
      return reply({error:error instanceof SyntaxError ? 'Ungültige Anfrage.' : error instanceof Error && !['AbortError','TimeoutError','TypeError'].includes(error.name) ? error.message : 'Die Rezeptseite antwortet nicht. Bitte Rezepttext einfügen.'},422);
    }
  };
}

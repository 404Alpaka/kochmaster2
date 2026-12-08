// Bounded smoke test: one market-search request, optionally the selected market's
// weekly offers. Credentials are read from the ignored local environment file.
import {readFile, mkdir, writeFile} from 'node:fs/promises';
import {createProviders} from '../supabase/functions/market-offers/providers.mjs';

const local = await readFile(new URL('../.env.market-offers', import.meta.url), 'utf8');
const key = local.match(/^APISH_KEY\s*=\s*["']?([^\r\n"']+)/m)?.[1]?.trim();
if (!key) throw new Error('APISH_KEY ist lokal noch nicht hinterlegt.');
const query = process.argv[2] ?? '50667';
if (!/^[\p{L}\p{N}\s.,-]{2,100}$/u.test(query)) throw new Error('Bitte eine PLZ oder einen Ort als Suchwert angeben.');
const redact = value => String(value).split(key).join('[redacted]').slice(0, 400);
let requests = 0;
let denied = false;
const fetcher = async (input, options) => {
  const url = new URL(input);
  if (url.protocol !== 'https:' || url.hostname !== 'api.api.sh' || !url.pathname.startsWith('/rewe/v1/')) {
    throw new Error('Unerwartetes Ziel für den REWE-Verbindungstest.');
  }
  if (++requests > 8) throw new Error('Abrufgrenze des Verbindungstests erreicht.');
  const response = await fetch(url, options);
  const body = await response.text();
  let data; try { data = JSON.parse(body); } catch { data = null; }
  console.log(JSON.stringify({endpoint: url.pathname, status: response.status,
    credits: data?.credits_used ?? null,
    error: response.ok ? null : redact(data?.error ?? data?.message ?? 'Anbieter antwortet nicht mit einem erfolgreichen Ergebnis.')}));
  if (!response.ok) denied = true;
  return new Response(body, {status: response.status, headers: response.headers});
};
try {
  const providers = createProviders({env: {APISH_KEY: key}, fetcher});
  const search = await providers.search('rewe', query);
  console.log(JSON.stringify({query, markets: search.markets.slice(0, 3).map(m => ({id: m.id, name: m.name, address: m.address}))}));
  if (search.markets.length && process.argv.includes('--offers')) {
    const batch = await providers.offers(search.markets[0]);
    await mkdir(new URL('../build/market-research/', import.meta.url), {recursive: true});
    await writeFile(new URL('../build/market-research/rewe-live.json', import.meta.url), JSON.stringify(batch, null, 2));
    console.log(JSON.stringify({market: batch.market.id, offers: batch.offers.length, complete: batch.complete,
      fetched_at: batch.fetched_at, first: batch.offers.slice(0, 3).map(o => ({title: o.title, price_cents: o.price_cents, valid_from: o.valid_from, valid_to: o.valid_to}))}));
  }
} catch (error) {
  console.log(JSON.stringify({success: false, requests, providerRejected: denied, error: redact(error.message)}));
  process.exitCode = 1;
}

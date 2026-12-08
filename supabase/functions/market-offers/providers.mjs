// Provider credentials remain on the server. No app certificates or customer
// logins are used. EDEKA reads an operator-maintained dataset; it starts no runs.
export class OfferError extends Error {
  constructor(message, code = 'provider_error', status = 502) {
    super(message); this.code = code; this.status = status;
  }
}
const text = value => typeof value === 'string' ? value.trim() : '';
export function cents(value) {
  if (typeof value !== 'number' || !Number.isFinite(value) || value <= 0 || value > 10000) return null;
  return Math.round(value * 100);
}
export function officialUrl(value, retailer) {
  try {
    const url = new URL(value);
    if (url.protocol !== 'https:' || url.username || url.password || url.port ||
        ![`${retailer}.de`, `www.${retailer}.de`].includes(url.hostname)) return null;
    return url.href;
  } catch { return null; }
}
function imageUrl(value, retailer) {
  try {
    const url = new URL(value);
    const suffix = retailer === 'rewe' ? 'rewe-static.de' : 'api.edeka';
    return url.protocol === 'https:' && !url.username && !url.password && !url.port &&
      (url.hostname === suffix || url.hostname.endsWith(`.${suffix}`)) ? url.href : null;
  } catch { return null; }
}
export function packageSize(description) {
  // Variant ranges, multipacks and prices per kg are intentionally ambiguous.
  const input = text(description).replace(/\([^)]*\)/g, '');
  if (/\d\s*(?:x|×|[-–/])\s*\d|\b(?:bis|ab)\s*\d/i.test(input)) return {};
  const matches = [...input.matchAll(/\b(\d+(?:[.,]\d+)?)\s*[- ]?\s*(kg|g|ml|l|Stück)\b/gi)];
  if (matches.length !== 1) return {};
  // A weighed price per kg / 100 g is not a purchasable package. Only an
  // explicit container lets us round weight/volume up to whole packages.
  if (!/\b(?:Packung|Pckg|Pck|Btl|Beutel|Schale|Flasche|Fl|Becher|Dose|Glas|Netz|Kasten|Kiste|Karton|Tube|Tafel|Bund)\b/i.test(input) &&
      matches[0][2].toLowerCase() !== 'stück') return {};
  let quantity = Number(matches[0][1].replace(',', '.'));
  let unit = matches[0][2].toLowerCase();
  if (unit === 'kg') { quantity *= 1000; unit = 'g'; }
  if (unit === 'l') { quantity *= 1000; unit = 'ml'; }
  if (unit === 'stück') unit = 'Stück';
  return quantity > 0 && quantity < 100000 ? {pack_quantity: quantity, pack_unit: unit} : {};
}
export function isoDate(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value ?? '')) return null;
  const date = new Date(`${value}T12:00:00Z`);
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value ? value : null;
}
export function rewePeriod(label, week, now) {
  const match = text(label).match(/(\d{1,2})\.(\d{1,2})\.\s*(?:bis|[-–])\s*(\d{1,2})\.(\d{1,2})\./);
  if (!match) return {};
  let year = Number(text(week).match(/^(\d{4})\//)?.[1]) || now.getUTCFullYear();
  const month = Number(match[2]);
  // Missing year: choose the nearest year, including New Year weeks.
  if (!week) {
    const delta = month - (now.getUTCMonth() + 1);
    if (delta > 6) year--; else if (delta < -6) year++;
  } else if (month === 12 && /\/0?1$/.test(week)) year--;
  const day = n => String(n).padStart(2, '0');
  const start = isoDate(`${year}-${day(month)}-${day(match[1])}`);
  const endYear = year + (Number(match[4]) < month ? 1 : 0);
  const end = isoDate(`${endYear}-${day(match[4])}-${day(match[3])}`);
  if (!start || !end || end < start || (Date.parse(end) - Date.parse(start)) / 86400000 > 14) return {};
  return {valid_from: start, valid_to: end};
}
async function json(fetcher, url, options = {}) {
  const response = await fetcher(url, {...options, redirect: 'error', signal: AbortSignal.timeout(25000)});
  if (!response.ok) throw new OfferError('Die Angebotsquelle antwortet gerade nicht. Bitte später erneut versuchen.');
  const content = await response.text();
  if (content.length > 12_000_000) throw new OfferError('Die Angebotsquelle hat zu viele Daten geliefert.');
  try { return JSON.parse(content); } catch { throw new OfferError('Die Angebotsdaten konnten nicht gelesen werden.'); }
}
export function createProviders({env = {}, fetcher = fetch, now = () => new Date()} = {}) {
  const configured = {rewe: Boolean(env.APISH_KEY), edeka: Boolean(env.APIFY_TOKEN && (env.EDEKA_DATASET_ID || env.EDEKA_TASK_ID))};
  let edekaCache = null;
  async function rewe(path, params) {
    const url = new URL(`https://api.api.sh/rewe/v1/${path}`);
    for (const [key, value] of Object.entries(params)) url.searchParams.set(key, String(value));
    const data = await json(fetcher, url, {headers: {'x-api-key': env.APISH_KEY}});
    if (data.success === false) throw new OfferError('Die REWE-Angebote konnten nicht geladen werden.');
    return data;
  }
  async function edekaRows() {
    if (edekaCache && now().getTime() - edekaCache.time < 6 * 3600000) return edekaCache.rows;
    let datasetId = env.EDEKA_DATASET_ID;
    if (env.EDEKA_TASK_ID) {
      const last = await json(fetcher, `https://api.apify.com/v2/actor-tasks/${encodeURIComponent(env.EDEKA_TASK_ID)}/runs/last?status=SUCCEEDED`,
        {headers: {Authorization: `Bearer ${env.APIFY_TOKEN}`}});
      datasetId = last.data?.defaultDatasetId;
    }
    if (typeof datasetId !== 'string' || !/^[a-zA-Z0-9_-]+$/.test(datasetId)) throw new OfferError('Die EDEKA-Quelle hat noch keinen erfolgreichen Datenstand.');
    const rows = [];
    for (let offset = 0; offset < 50000; offset += 1000) {
      const url = new URL(`https://api.apify.com/v2/datasets/${encodeURIComponent(datasetId)}/items`);
      url.search = new URLSearchParams({format: 'json', clean: 'true', offset: String(offset), limit: '1000'}).toString();
      const page = await json(fetcher, url, {headers: {Authorization: `Bearer ${env.APIFY_TOKEN}`}});
      if (!Array.isArray(page)) throw new OfferError('Die EDEKA-Angebote konnten nicht gelesen werden.');
      rows.push(...page);
      if (page.length < 1000) { edekaCache = {rows, time: now().getTime()}; return rows; }
    }
    throw new OfferError('Die EDEKA-Quelle ist zu groß. Bitte den Marktbereich eingrenzen.');
  }
  function requireProvider(retailer) {
    if (!configured[retailer]) throw new OfferError(
      `Für ${retailer.toUpperCase()} stehen hier noch keine Liveangebote bereit. Den offiziellen Prospekt kannst du schon öffnen.`,
      'not_configured', 503);
  }
  function edekaMarket(row) {
    const id = String(row.marketShortId ?? '');
    if (!/^\d{6}$/.test(id)) return null;
    return {retailer: 'edeka', id, name: text(row.marketName) || 'EDEKA',
      address: [text(row.marketStreet), [text(row.marketZip), text(row.marketCity)].filter(Boolean).join(' ')].filter(Boolean).join(', '),
      offers_url: `https://www.edeka.de/maerkte/${id}/angebote/`, flyer_url: `https://www.edeka.de/maerkte/${id}/prospekte/`};
  }
  return {
    configured,
    async search(retailer, query, page = 1) {
      requireProvider(retailer);
      if (retailer === 'rewe') {
        const data = await rewe('markets', {q: query, page, limit: 20});
        if (!Array.isArray(data.markets)) throw new OfferError('Die Marktsuche hat keine lesbaren Daten geliefert.');
        return {markets: data.markets.flatMap(row => {
          const id = String(row.id ?? '');
          if (!/^\d{3,12}$/.test(id)) return [];
          return [{retailer, id, name: text(row.name) || 'REWE',
            address: [text(row.street), [text(row.postcode), text(row.city)].filter(Boolean).join(' ')].filter(Boolean).join(', '),
            offers_url: officialUrl(row.offers_url, retailer) || `https://www.rewe.de/angebote/${id}/`,
            flyer_url: officialUrl(row.offers_url, retailer) || `https://www.rewe.de/angebote/${id}/`}];
        }), next_page: Number.isInteger(data.next_page) && data.next_page > page ? data.next_page : null};
      }
      const markets = new Map();
      for (const row of await edekaRows()) {
        const market = edekaMarket(row);
        if (market && `${market.name} ${market.address}`.toLocaleLowerCase('de').includes(query.toLocaleLowerCase('de'))) markets.set(market.id, market);
      }
      const all = [...markets.values()];
      return {markets: all.slice((page - 1) * 20, page * 20), next_page: all.length > page * 20 ? page + 1 : null,
        notice: 'Die Suche umfasst die bereits angebundenen EDEKA-Märkte.'};
    },
    async offers(market) {
      requireProvider(market.retailer);
      const offers = new Map(); let complete = true; let fetchedAt = now().toISOString();
      if (market.retailer === 'rewe') {
        let page = 1; const visited = new Set(); let expectedTotal = null; let seen = 0;
        while (page != null && visited.size < 30) {
          if (visited.has(page)) { complete = false; break; }
          visited.add(page);
          const data = await rewe('offers', {market: market.id, limit: 60, page});
          if (String(data.market) !== market.id || !Array.isArray(data.offers)) throw new OfferError('Die Angebotsquelle hat einen anderen Markt geliefert.');
          if (Number.isInteger(data.total)) expectedTotal = data.total;
          const stamp = new Date(data.fetched_at);
          if (Number.isFinite(stamp.getTime()) && stamp <= now()) fetchedAt = stamp.toISOString();
          for (const row of data.offers) {
            seen++;
            const period = rewePeriod(data.valid, row.week, now());
            const price = cents(row.price); const id = String(row.id ?? ''); const title = text(row.title);
            if (!id || !title || price == null || !period.valid_to) { complete = false; continue; }
            const description = Array.isArray(row.details) ? row.details.filter(v => typeof v === 'string').join(' · ') : '';
            // A Bonus credit is not an immediate reduction of the shelf price.
            const appOnly = /app[- ]?preis|nur.*app/i.test([row.offer_type, ...(row.badges ?? [])].join(' '));
            offers.set(`${id}:${row.category ?? ''}`, {id, market_id: market.id, retailer: 'rewe', title, description,
              price_cents: price, app_only: appOnly, unit_price: text(row.unit_price), category: text(row.category),
              bonus_cents: cents(row.bonus_credit), image_url: imageUrl(row.image, 'rewe'),
              source_url: market.offers_url, ...period, ...packageSize(description)});
          }
          page = Number.isInteger(data.next_page) && data.next_page > 0 ? data.next_page : null;
        }
        if (page != null || expectedTotal != null && seen < expectedTotal) complete = false;
      } else {
        // Dataset completeness cannot be inferred from its record count.
        complete = false; let oldest = null;
        for (const row of await edekaRows()) {
          if (String(row.marketShortId) !== market.id || row.changeType === 'EXPIRED') continue;
          const stamp = new Date(row.scrapedAt);
          if (!Number.isFinite(stamp.getTime()) || stamp > now()) continue;
          if (Number.isFinite(stamp.getTime()) && stamp <= now() && (!oldest || stamp < oldest)) oldest = stamp;
          const price = cents(row.price); const from = isoDate(row.validFrom); const to = isoDate(row.validTo);
          if (price == null || !from || !to || to < from || !text(row.title)) continue;
          const id = String(row.offerId ?? row.listingId ?? ''); if (!id) continue;
          offers.set(id, {id, market_id: market.id, retailer: 'edeka', title: text(row.title), description: text(row.description),
            price_cents: price, app_only: row.isAppOffer === true, unit_price: text(row.unitPrice), category: text(row.category),
            image_url: imageUrl(row.imageUrl, 'edeka'), source_url: officialUrl(row.offerUrl, 'edeka') || market.offers_url,
            valid_from: from, valid_to: to, ...packageSize(row.description)});
        }
        if (oldest) fetchedAt = oldest.toISOString();
      }
      // Dedupe cross-category REWE listings without merging differing prices.
      const unique = new Map();
      for (const offer of offers.values()) unique.set(`${offer.id}:${offer.price_cents}:${offer.app_only}`, offer);
      return {market, offers: [...unique.values()], fetched_at: fetchedAt, complete,
        notice: complete ? null : 'Die Angebotsübersicht kann unvollständig sein. Prüfe bei Bedarf den Originalprospekt.'};
    },
  };
}

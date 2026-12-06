function plain(value) {
  return String(value ?? '').replace(/<[^>]*>/g, ' ').replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => { const cp = Number(n); return cp > 0 && cp <= 0x10ffff ? String.fromCodePoint(cp) : ''; })
    .replace(/\s+/g, ' ').trim();
}
function recipesIn(value) {
  if (Array.isArray(value)) return value.flatMap(recipesIn);
  if (!value || typeof value !== 'object') return [];
  const types = [value['@type']].flat();
  if (types.some(t => typeof t === 'string' && /(?:^|[/#])Recipe$/i.test(t))) return [value];
  return Object.values(value).flatMap(recipesIn);
}
function instructions(value) {
  if (Array.isArray(value)) return value.flatMap(instructions);
  if (typeof value === 'string') return value.split(/\n+/).map(plain).filter(Boolean);
  if (!value || typeof value !== 'object') return [];
  if (value.itemListElement) return instructions(value.itemListElement);
  return value.text ? [plain(value.text)] : value.name ? [plain(value.name)] : [];
}
function minutes(value) {
  const m = /^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/i.exec(value ?? '');
  return m ? Math.ceil(Number(m[1] ?? 0)*1440 + Number(m[2] ?? 0)*60 + Number(m[3] ?? 0) + Number(m[4] ?? 0)/60) : 0;
}
export function extractRecipeDocument(html) {
  if (typeof html !== 'string' || html.length > 2_000_000) throw new Error('Die Seite ist zu groß. Bitte Rezepttext einfügen.');
  const recipes = [];
  for (const script of html.matchAll(/<script\b[^>]*type\s*=\s*["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script\s*>/gi)) {
    try { recipes.push(...recipesIn(JSON.parse(script[1]))); } catch { /* Other scripts may still contain a valid recipe. */ }
  }
  const recipe = recipes.find(r => r.name && Array.isArray(r.recipeIngredient) && r.recipeIngredient.length && r.recipeInstructions);
  if (!recipe) throw new Error('Auf der Seite wurde kein strukturiertes Rezept gefunden. Bitte Rezepttext einfügen.');
  const ingredients = recipe.recipeIngredient.map(i => typeof i === 'string' ? plain(i) : plain(`${i.value ?? ''} ${i.unitText ?? ''} ${i.name ?? ''}`)).filter(Boolean);
  const steps = instructions(recipe.recipeInstructions);
  if (!steps.length) throw new Error('Die Zubereitung konnte nicht gelesen werden. Bitte Rezepttext einfügen.');
  const yieldText = plain(Array.isArray(recipe.recipeYield) ? recipe.recipeYield[0] : recipe.recipeYield);
  const yieldMatch = /^\s*(\d+)\b/.exec(yieldText);
  const time = minutes(recipe.totalTime) || minutes(recipe.prepTime) + minutes(recipe.cookTime);
  return [plain(recipe.name), ...(yieldMatch ? [`Portionen: ${yieldMatch[1]}`] : []),
    ...(time > 0 ? [`Zeit: ${time}`] : []), 'Zutaten:', ...ingredients, 'Zubereitung:', ...steps].join('\n');
}

export const defaultRecipeHosts = ['chefkoch.de','www.chefkoch.de','lecker.de','www.lecker.de',
  'eat-this.org','www.eat-this.org','zuckerjagdwurst.com','www.zuckerjagdwurst.com',
  'kitchenstories.com','www.kitchenstories.com','bbcgoodfood.com','www.bbcgoodfood.com',
  'allrecipes.com','www.allrecipes.com'];
export function validateRecipeUrl(input, hosts = defaultRecipeHosts) {
  let url; try { url = new URL(input); } catch { throw new Error('Bitte einen gültigen Rezept-Link eingeben.'); }
  if (url.protocol !== 'https:' || url.username || url.password || (url.port && url.port !== '443') || !hosts.includes(url.hostname.toLowerCase())) {
    throw new Error('Diese Rezeptseite wird noch nicht unterstützt. Bitte Rezepttext einfügen.');
  }
  url.hash = '';
  return url;
}

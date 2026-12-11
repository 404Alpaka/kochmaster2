import { readFile, writeFile } from 'node:fs/promises';

// Original recipe texts. Shared ingredient IDs and quantities deliberately make
// each family interchangeable after shopping. This file is the authoring source;
// the generated JSON and SQL are reviewed and tested before applying them.
const vegan = ['Vegetarisch', 'Vegan'];
const ingredients = {
  rice: ['Reis', 150, 'g'], broccoli: ['Brokkoli', 300, 'g'],
  tomato: ['Tomaten', 200, 'g'], onion: ['Zwiebel', 1, 'Stück'],
  oil: ['Olivenöl', 15, 'ml'], garlic: ['Knoblauchzehe', 1, 'Stück'],
  spinach: ['Spinat', 150, 'g'], potato: ['Kartoffeln', 500, 'g'],
  carrot: ['Karotten', 200, 'g'], egg: ['Ei', 4, 'Stück'],
  milk: ['Milch', 60, 'ml'],
  chickpeas: ['Kichererbsen, gekocht und abgetropft', 300, 'g'],
  'durum-pasta-egg-free': ['Hartweizennudeln ohne Ei', 200, 'g'],
};
const token = id => `{{ingredient:${id}}}`;
const recipes = [];
function family(id, amounts, allergens, diets, entries) {
  for (const [slug, name, minutes, dishType, method, categories, steps] of entries) {
    recipes.push({
      id: `km-quick-${slug}`, family: id, name, minutes, servings: 2,
      primary_side: id === 'broccoli-rice' || id === 'chickpea-rice' ? 'rice' :
        id === 'tomato-spinach-pasta' ? 'pasta' : 'potato',
      dish_type: dishType, preparation_method: method,
      main_ingredient: id === 'broccoli-rice' ? 'brokkoli' :
        id === 'chickpea-rice' ? 'kichererbsen, gekocht und abgetropft' :
        id === 'tomato-spinach-pasta' ? 'tomaten' : 'kartoffeln',
      categories: [...new Set(['main', 'vegetarian', ...(diets.includes('Vegan') ? ['vegan'] : []), ...categories])],
      verified_allergens: allergens, verified_diets: diets,
      ingredients: amounts.map(([ingredientId, quantity]) => ({
        ingredient_id: ingredientId, name: ingredients[ingredientId][0],
        quantity: quantity ?? ingredients[ingredientId][1],
        unit: ingredients[ingredientId][2], step_key: ingredientId,
      })),
      steps,
    });
  }
}

family('broccoli-rice', [['rice'], ['broccoli'], ['tomato'], ['onion'], ['oil']], [], vegan, [
  ['broccoli-rice-one-pot', 'Brokkoli-Tomaten-Reis aus einem Topf', 30, 'reistopf', 'köcheln', ['rice'], [
    `${token('onion')} schälen und würfeln. ${token('broccoli')} waschen, den Strunk schälen und klein schneiden, die Röschen teilen. ${token('tomato')} waschen und würfeln.`,
    `${token('oil')} in einem Topf erwärmen. Die Zwiebel darin 3 Minuten glasig dünsten. ${token('rice')} zugeben und kurz mitdünsten.`,
    'Wasser entsprechend der Packungsangabe des Reises angießen. Zugedeckt köcheln lassen; Brokkoli und Tomaten für die letzten 8 bis 10 Minuten der Reisgarzeit zugeben.',
    'Gelegentlich umrühren und bei Bedarf etwas Wasser nachgießen. Servieren, wenn Reis und Brokkoli gar sind.',
  ]],
  ['broccoli-rice-soup', 'Brokkoli-Reissuppe mit Tomaten', 30, 'suppe', 'köcheln', ['rice', 'soup'], [
    `${token('onion')} schälen und würfeln. ${token('tomato')} waschen und würfeln. ${token('broccoli')} waschen und samt geschältem Strunk klein schneiden.`,
    `${token('oil')} in einem Topf erhitzen und die Zwiebel 3 Minuten darin dünsten. Tomaten und ${token('rice')} zugeben.`,
    'Mit Wasser großzügig bedecken und den Reis nach Packungsangabe köcheln lassen. Den Brokkoli in den letzten 8 bis 10 Minuten mitgaren.',
    'Wasser nachgießen, bis die gewünschte Suppenkonsistenz erreicht ist. Prüfen, ob Reis und Brokkoli weich sind, und heiß servieren.',
  ]],
  ['tomato-rice-broccoli', 'Tomatenreis mit gedünstetem Brokkoli', 25, 'reisgericht', 'kochen und dünsten', ['rice'], [
    `${token('rice')} nach Packungsangabe in Wasser garen. Währenddessen ${token('broccoli')} waschen und in kleine Röschen teilen; den Strunk schälen und fein würfeln.`,
    'Brokkoli in einem zweiten Topf mit wenig Wasser zugedeckt 8 bis 10 Minuten bissfest dünsten.',
    `${token('onion')} schälen und würfeln. ${token('oil')} in einer Pfanne erhitzen und die Zwiebel 3 Minuten darin dünsten. ${token('tomato')} waschen, würfeln und 5 Minuten mitdünsten.`,
    'Den gegarten Reis unter die Tomaten mischen und mit dem abgetropften Brokkoli anrichten.',
  ]],
]);

family('tomato-spinach-pasta', [['durum-pasta-egg-free'], ['tomato', 300], ['spinach'], ['garlic'], ['oil']], ['Gluten'], vegan, [
  ['spinach-pasta-one-pot', 'Tomaten-Spinat-Pasta aus einem Topf', 25, 'pasta', 'köcheln', ['pasta'], [
    `${token('tomato')} waschen und würfeln. ${token('garlic')} schälen und fein hacken. ${token('spinach')} gründlich waschen und abtropfen lassen.`,
    `${token('oil')} in einem breiten Topf erwärmen und den Knoblauch kurz darin dünsten. Tomaten und ${token('durum-pasta-egg-free')} zugeben.`,
    'So viel heißes Wasser zugießen, dass die Nudeln knapp bedeckt sind. Nach Packungsangabe offen köcheln lassen, häufig umrühren und nur bei Bedarf Wasser ergänzen.',
    'Den Spinat in den letzten 2 bis 3 Minuten unterheben. Servieren, sobald die Nudeln gar sind und eine sämige Sauce entstanden ist.',
  ]],
  ['roasted-tomato-spinach-pasta', 'Pasta mit Ofentomaten und Spinat', 30, 'pasta', 'backen und kochen', ['pasta'], [
    `Backofen auf 220 °C Ober-/Unterhitze vorheizen. ${token('tomato')} waschen und klein schneiden. ${token('garlic')} schälen und hacken.`,
    `Tomaten und Knoblauch mit ${token('oil')} in einer ofenfesten Form mischen. Im heißen Ofen etwa 15 bis 20 Minuten garen, bis die Tomaten weich sind.`,
    `Währenddessen ${token('durum-pasta-egg-free')} nach Packungsangabe kochen. ${token('spinach')} gründlich waschen und in der letzten Minute zu den Nudeln ins Kochwasser geben.`,
    'Etwas Nudelwasser auffangen, Nudeln und Spinat abgießen. Mit den Ofentomaten mischen und bei Bedarf mit Nudelwasser lockern.',
  ]],
  ['tomato-spinach-noodle-soup', 'Tomaten-Spinat-Nudelsuppe', 25, 'suppe', 'köcheln', ['pasta', 'soup'], [
    `${token('garlic')} schälen und hacken. ${token('tomato')} waschen und würfeln. ${token('spinach')} gründlich waschen.`,
    `${token('oil')} in einem Topf erwärmen. Knoblauch kurz darin dünsten, die Tomaten zugeben und 5 Minuten köcheln lassen.`,
    `${token('durum-pasta-egg-free')} zugeben und mit Wasser großzügig bedecken. Nach Packungsangabe garen und gelegentlich umrühren.`,
    'Den Spinat die letzten 2 bis 3 Minuten mitgaren. Mit weiterem Wasser auf die gewünschte Suppenkonsistenz verdünnen und heiß servieren.',
  ]],
  ['fried-tomato-spinach-pasta', 'Gebratene Nudeln mit Tomaten und Spinat', 25, 'pfannengericht', 'kochen und braten', ['pasta'], [
    `${token('durum-pasta-egg-free')} nach Packungsangabe bissfest kochen und gut abtropfen lassen. ${token('tomato')} waschen und würfeln, ${token('spinach')} gründlich waschen.`,
    `${token('garlic')} schälen und hacken. ${token('oil')} in einer großen Pfanne erhitzen. Die frischen, abgetropften Nudeln darin etwa 3 Minuten unter Wenden anbraten.`,
    'Knoblauch und Tomaten zugeben und 4 bis 5 Minuten mitbraten. Den Spinat unterheben und weitere 2 bis 3 Minuten zusammenfallen lassen.',
    'Alles gut mischen und direkt heiß servieren. Dieses Rezept verwendet frisch gegarte Nudeln.',
  ]],
]);

family('potato-carrot', [['potato'], ['carrot'], ['onion'], ['oil']], [], vegan, [
  ['potato-carrot-stew', 'Schneller Kartoffel-Karotten-Eintopf', 30, 'eintopf', 'köcheln', ['potato', 'stew'], [
    `${token('potato')} und ${token('carrot')} waschen, schälen und in etwa 1 cm große Würfel schneiden. ${token('onion')} schälen und fein würfeln.`,
    `${token('oil')} in einem Topf erwärmen und die Zwiebel 3 Minuten dünsten. Kartoffeln und Karotten zugeben und kurz mitdünsten.`,
    'Wasser zugießen, bis das Gemüse knapp bedeckt ist. Zugedeckt 15 bis 18 Minuten köcheln lassen, bis die Kartoffeln weich sind.',
    'Einen Teil der Kartoffeln im Topf zerdrücken, damit der Eintopf sämig wird. Bei Bedarf etwas Wasser ergänzen und heiß servieren.',
  ]],
  ['potato-carrot-mash', 'Kartoffel-Karotten-Stampf mit Röstzwiebeln', 30, 'stampf', 'kochen und braten', ['potato'], [
    `${token('potato')} und ${token('carrot')} waschen, schälen und klein würfeln. In einem Topf knapp mit Wasser bedecken und etwa 15 bis 18 Minuten weich kochen.`,
    `Währenddessen ${token('onion')} schälen und in dünne Streifen schneiden. ${token('oil')} in einer Pfanne erhitzen und die Zwiebel bei mittlerer Hitze etwa 8 bis 10 Minuten goldbraun braten.`,
    'Etwas Gemüsekochwasser auffangen, das Gemüse abgießen und grob stampfen. Mit wenig Kochwasser cremig rühren.',
    'Den Stampf auf Teller geben und die Röstzwiebeln samt Öl darauf verteilen.',
  ]],
  ['potato-carrot-pan', 'Kartoffel-Karotten-Pfanne mit Zwiebeln', 30, 'pfannengericht', 'kochen und braten', ['potato'], [
    `${token('potato')} und ${token('carrot')} waschen, schälen und in etwa 1 cm große Würfel schneiden. In Wasser 10 bis 12 Minuten vorgaren, abgießen und gut ausdampfen lassen.`,
    `${token('onion')} schälen und würfeln. ${token('oil')} in einer großen beschichteten Pfanne erhitzen. Die Gemüsewürfel darin bei mittlerer bis hoher Hitze etwa 8 Minuten braten und zwischendurch wenden.`,
    'Die Zwiebelwürfel zugeben und weitere 4 Minuten mitbraten. Bei Bedarf die Hitze reduzieren, damit die Zwiebeln nicht verbrennen.',
    'Mit einer Gabel prüfen, ob die Kartoffeln weich sind. Das Gemüse direkt aus der Pfanne servieren.',
  ]],
]);

family('potato-spinach-egg', [['potato', 350], ['spinach'], ['egg'], ['milk'], ['oil']], ['Milch', 'Eier'], ['Vegetarisch'], [
  ['spinach-potato-scramble', 'Kartoffel-Spinat-Pfanne mit Rührei', 30, 'pfannengericht', 'kochen und braten', ['potato'], [
    `${token('potato')} waschen, schälen und in kleine Würfel schneiden. In Wasser etwa 10 Minuten vorgaren, abgießen und ausdampfen lassen. ${token('spinach')} gründlich waschen.`,
    `${token('oil')} in einer großen beschichteten Pfanne erhitzen. Die Kartoffeln darin etwa 5 Minuten braten, dann den Spinat zugeben und zusammenfallen lassen.`,
    `${token('egg')} in einer Schüssel aufschlagen und mit ${token('milk')} verquirlen. Über das Gemüse geben und bei mittlerer Hitze langsam unter Rühren stocken lassen.`,
    'Weitergaren, bis das Ei vollständig gestockt ist und keine flüssigen Stellen mehr sichtbar sind. Direkt servieren.',
  ]],
  ['spinach-potato-egg-mash', 'Kartoffel-Spinat-Stampf mit gekochtem Ei', 30, 'stampf', 'kochen und dünsten', ['potato'], [
    `${token('potato')} waschen, schälen und klein würfeln. Knapp mit Wasser bedeckt etwa 12 bis 15 Minuten weich kochen.`,
    `${token('egg')} parallel in einem zweiten Topf etwa 10 Minuten kochen, bis Eiweiß und Eigelb fest sind. Abschrecken, pellen und halbieren.`,
    `${token('spinach')} gründlich waschen. ${token('oil')} in einer Pfanne erwärmen und den Spinat darin 3 Minuten zusammenfallen lassen.`,
    `Kartoffeln abgießen und mit ${token('milk')} stampfen. Den Spinat samt Öl unterheben, kurz gemeinsam erhitzen und mit den Eiern anrichten.`,
  ]],
  ['spinach-potato-egg-soup', 'Kartoffel-Spinat-Suppe mit Ei', 30, 'suppe', 'köcheln', ['potato', 'soup'], [
    `${token('potato')} waschen, schälen und klein würfeln. Mit ${token('oil')} in einem Topf kurz andünsten. Knapp mit Wasser bedecken und etwa 12 bis 15 Minuten weich köcheln.`,
    `${token('egg')} parallel etwa 10 Minuten kochen, bis Eiweiß und Eigelb fest sind. Abschrecken, pellen und klein schneiden.`,
    `${token('spinach')} gründlich waschen und 3 Minuten mit den Kartoffeln garen. Den Topf kurz vom Herd nehmen, ${token('milk')} angießen und die Suppe nach Wunsch grob stampfen oder pürieren.`,
    'Mit Wasser auf die gewünschte Konsistenz bringen und nochmals gut erhitzen. Die gehackten Eier erst zum Servieren auf der Suppe verteilen.',
  ]],
]);

family('chickpea-rice', [['chickpeas'], ['rice'], ['tomato'], ['oil', 10]], [], vegan, [
  ['chickpea-tomato-rice-pot', 'Kichererbsen-Tomaten-Reistopf', 25, 'reistopf', 'köcheln', ['rice'], [
    `${token('tomato')} waschen und würfeln. Für ${token('chickpeas')} ausschließlich bereits gekochte Kichererbsen verwenden, abspülen und gut abtropfen lassen.`,
    `${token('oil')} in einem Topf erwärmen und die Tomaten darin 3 Minuten dünsten. ${token('rice')} zugeben und kurz mitdünsten.`,
    'Wasser entsprechend der Packungsangabe des Reises angießen. Zugedeckt köcheln lassen und gelegentlich umrühren.',
    'Die gekochten Kichererbsen für die letzten 5 Minuten der Reisgarzeit unterheben. Bei Bedarf etwas Wasser ergänzen und servieren, sobald der Reis gar und alles heiß ist.',
  ]],
  ['warm-chickpea-rice-salad', 'Warmer Reis-Kichererbsen-Salat mit Tomaten', 25, 'salat', 'kochen und mischen', ['rice', 'salad'], [
    `${token('rice')} nach Packungsangabe in Wasser garen. ${token('tomato')} waschen und klein würfeln.`,
    `Für ${token('chickpeas')} bereits gekochte Kichererbsen verwenden, abspülen und abtropfen lassen. Mit einem kleinen Schluck Wasser in einem zweiten Topf zugedeckt etwa 5 Minuten erhitzen, dann abgießen.`,
    `Die Tomaten in einer großen Schüssel mit ${token('oil')} mischen. Frisch gegarten Reis und heiße Kichererbsen unterheben.`,
    'Den Salat direkt lauwarm servieren. Das Rezept benötigt keine Reisreste vom Vortag.',
  ]],
  ['chickpea-rice-tomato-soup', 'Kichererbsen-Reissuppe mit Tomaten', 25, 'suppe', 'köcheln', ['rice', 'soup'], [
    `${token('tomato')} waschen und klein würfeln. ${token('chickpeas')} müssen bereits gekocht sein; abspülen und abtropfen lassen.`,
    `${token('oil')} in einem Topf erwärmen, die Tomaten darin 3 Minuten dünsten und ${token('rice')} zugeben.`,
    'Mit Wasser großzügig bedecken. Nach Packungsangabe des Reises köcheln lassen und gelegentlich umrühren. Die gekochten Kichererbsen für die letzten 5 Minuten zugeben.',
    'Nach Bedarf Wasser ergänzen, bis eine Suppe entsteht. Servieren, sobald der Reis gar und die Kichererbsen vollständig heiß sind.',
  ]],
]);

const existing = JSON.parse(await readFile('supabase/data/quick_swap_review_20261205.json', 'utf8'));
const pack = { reviewed_on: '2026-12-05', recipes, reviewed_existing: existing };
const sqlTemplate = await readFile('tool/quick_swap_catalog.sql', 'utf8');
const output = JSON.stringify(pack, null, 2) + '\n';
const sql = sqlTemplate.replace('/* CATALOG_DATA */', JSON.stringify(pack));
const jsonPath = 'supabase/data/quick_swap_recipes_20261205.json';
const sqlPath = 'supabase/migrations/202612050001_quick_swap_catalog.sql';
if (process.argv.includes('--check')) {
  if ((await readFile(jsonPath, 'utf8')) !== output || (await readFile(sqlPath, 'utf8')) !== sql) {
    throw new Error('Generated catalogue differs. Run node tool/prepare_quick_swap_catalog.mjs.');
  }
  console.log(`PASS: ${recipes.length} recipes and ${existing.length} guarded reviews match their authoring source.`);
} else {
  await writeFile(jsonPath, output);
  await writeFile(sqlPath, sql);
  console.log(`Prepared ${recipes.length} original quick recipes and ${existing.length} guarded reviews.`);
}

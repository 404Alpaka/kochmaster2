"""Curated meal slots and explicit culinary adaptations for the reviewed catalogue."""
import copy
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RECIPES = [e['recipe'] for e in json.loads((ROOT / 'supabase/data/recipe_enrichment_20261207.json').read_text(encoding='utf-8-sig'))['recipes']]
BY_NAME = {r['name']: r for r in RECIPES}


def basis(r):
    value = [r['servings'], r['minutes'], r['active_minutes'], r['steps']]
    value += [[i['step_key'], i['ingredient_id'], i['name'], f"{i['quantity']:.6f}", i['unit']]
              for i in sorted(r['ingredients'], key=lambda i: i['step_key'])]
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, separators=(',', ':')).encode()).hexdigest()


def token(n):
    return '{{ingredient:editorial-' + str(n) + '}}'


def rule(name, identifier, kind, removed, steps, note, replacement=None):
    r = BY_NAME[name]
    items = [copy.deepcopy(i) for i in r['ingredients'] if i['step_key'] not in {f'editorial-{n}' for n in removed}]
    if replacement:
        n, ingredient, amount = replacement
        original = next(i for i in r['ingredients'] if i['step_key'] == f'editorial-{n}')
        substitute = next(i for q in RECIPES for i in q['ingredients'] if i['name'] == ingredient)
        items.append({**substitute, 'quantity': amount, 'unit': original['unit'], 'step_key': original['step_key']})
    return {'id': identifier, 'basis': basis(r), 'kind': kind,
            'ingredient_roles': {f'editorial-{n}': kind for n in removed},
            'ingredients': items, 'steps': steps,
            'note': note, 'extra_minutes': 5,
            'compatible_diets': ['Vegetarisch', 'Vegan'], 'added_allergens': []}


rules = {}
name = 'Thunfischsalat'
rules[name] = []
for removed, label in [([2], 'Tomaten'), ([3], 'Zwiebel'), ([2, 3], 'Tomaten und Zwiebel')]:
    veg = [token(n) for n in (1, 2, 3) if n not in removed]
    rules[name].append(rule(name, 'ohne-' + '-'.join(map(str, removed)), 'separate', removed, [
        ' und '.join(veg) + ' vorbereiten und klein schneiden.',
        token(0) + ' und ' + token(4) + ' gut abtropfen lassen. Den Thunfisch mit einer Gabel zerteilen.',
        token(5) + ' mit ' + token(6) + ' verrühren. Mit den vorbereiteten Zutaten mischen und frisch servieren.',
    ], label + ' für diese Portion weglassen; die Zutaten für die übrigen Personen getrennt bereithalten.'))

name = 'Hähnchen-Wrap'
r = BY_NAME[name]
rules[name] = [rule(name, 'tomate-separat', 'separate', [1], [
    token(4) + ' würzen und in der Pfanne vollständig durchgaren.',
    token(5) + ' mit fein gehackter ' + token(0) + ' verrühren.',
    token(3) + ' kurz wärmen. Mit ' + token(2) + ', Hähnchen und Gurkenjoghurt füllen und aufrollen.',
    *r['steps'][3:],
], 'Diese Wrap-Portion ohne Tomate füllen. Tomaten für die anderen Personen erst beim Belegen zugeben.')]

name = 'Rinder-Tacos'
r = BY_NAME[name]
rules[name] = []
for removed, label in [([6], 'Tomaten'), ([1], 'Zwiebel'), ([1, 6], 'Tomaten und Zwiebel')]:
    veg = [token(n) for n in (0, 1, 6) if n not in removed]
    rules[name].append(rule(name, 'ohne-' + '-'.join(map(str, removed)), 'separate', removed, [
        token(4) + ' mit Kreuzkümmel und Paprikagewürz vollständig durchbraten.',
        ' und '.join(veg) + ' waschen beziehungsweise schälen und klein schneiden.',
        token(3) + ' erwärmen. Mit Hackfleisch, dem vorbereiteten Gemüse, ' + token(5) + ' und ' + token(2) + ' füllen.',
        *r['steps'][3:],
    ], label + ' für diese Portion weglassen und die übrigen Tacos getrennt belegen.'))

name = 'Couscous-Feta-Salat'
r = BY_NAME[name]
rules[name] = [rule(name, 'paprika-statt-tomate', 'replace', [5], [
    r['steps'][0], token(1) + ' und ' + token(5) + ' waschen, die Paprika entkernen und beides klein würfeln.',
    token(2) + ' zerbröseln. Mit Couscous, Gemüse und ' + token(3) + ' mischen und lauwarm servieren.',
    *r['steps'][3:],
], 'Tomaten in dieser Salatportion durch die gleiche Menge Paprika ersetzen.', replacement=(5, 'Paprika', 200))]

name = 'Couscous-Gemüse-Salat'
r = BY_NAME[name]
rules[name] = [rule(name, 'paprika-statt-tomate', 'replace', [5], [
    r['steps'][0], token(1) + ' und ' + token(5) + ' waschen, die Paprika entkernen und das Gemüse würfeln. ' + token(2) + ' abspülen.',
    'Couscous, Gemüse und Kichererbsen mit ' + token(3) + ', dem Saft von ' + token(4) + ' und ' + token(6) + ' vermengen.',
    *r['steps'][3:],
], 'Kirschtomaten für diese Portion durch Paprika ersetzen.', replacement=(5, 'Paprika', 180))]

name = 'Griechischer Bauernsalat'
r = BY_NAME[name]
rules[name] = [rule(name, 'paprika-statt-tomate', 'replace', [5], [
    token(5) + ' entkernen und mit ' + token(0) + ' und ' + token(2) + ' grob schneiden.',
    r['steps'][1], r['steps'][2], *r['steps'][3:],
], 'Tomaten für diese Portion durch Paprika ersetzen; die Gemüsemenge bleibt erhalten.', replacement=(5, 'Paprika', 300))]

name = 'Protein-Salat mit Ei und Hähnchen'
r = BY_NAME[name]
rules[name] = [rule(name, 'tomate-separat', 'separate', [5], [
    r['steps'][0], token(4) + ' waschen und ' + token(0) + ' schneiden.',
    'Hähnchen in Streifen, Eier in Stücke schneiden und mit Salat und Avocado anrichten. ' + token(2) + ' separat als Dressing servieren.',
    *r['steps'][3:],
], 'Diese Salatportion ohne Tomaten anrichten. Tomaten für die anderen Personen separat anbieten.')]

name = 'Rote-Bete-Salat mit Feta'
r = BY_NAME[name]
rules[name] = [rule(name, 'nuesse-weglassen', 'omit', [2], [
    token(3) + ' schneiden und ' + token(4) + ' waschen.', token(0) + ' zerbröseln.',
    'Rote Bete, Rucola und Feta mit ' + token(1) + ' und ' + token(5) + ' anrichten.',
    *r['steps'][3:],
], 'Walnüsse in dieser Portion aus Geschmacksgründen weglassen. Dies ist keine Freigabe bei einer Nussallergie.')]

name = 'Saftiger Cheeseburger'
rules[name] = [rule(name, 'ohne-tomate-und-ketchup', 'separate', [0, 4], [
    token(3) + ' in passende Patties aufteilen und vollständig durchbraten.',
    token(2) + ' zum Schluss auflegen und schmelzen lassen.',
    token(6) + ' schälen und in Ringe schneiden. ' + token(1) + ' waschen und trocken tupfen.',
    token(5) + ' toasten und mit Salat, Zwiebel und Patty zusammensetzen. Ohne Tomate und Ketchup servieren.',
    'Für diese Fassung Burgerbrötchen auf Weizenbasis ohne Milch, Eier, Erdnüsse, Schalenfrüchte und Soja sowie Käse mit mikrobiellem Lab verwenden.',
], 'Diese Burgerportion ohne Tomatenscheiben und Ketchup belegen; beides für die anderen Personen separat anbieten.')]

sweet_breakfast = {'Bananen-Porridge', 'Apfel-Joghurt-Müsli'}
desserts = {'Schoko-Brownies', 'Apple Crumble mit Vanilleeis', 'Tiramisu im Glas'}
savory_breakfast = {'Avocado-Ei-Brot', 'Rührei auf Toast', 'Shakshuka', 'Gemüse-Frittata', 'Käse-Omelett mit Gemüse'}
entries = []
for recipe in RECIPES:
    name = recipe['name']
    slots = ['lunch', 'dinner']
    if name in sweet_breakfast:
        slots = ['breakfast', 'snack']
    elif name in desserts:
        slots = ['dessert', 'snack']
    elif name == 'Pancakes mit Beeren':
        slots = ['breakfast', 'dessert']
    elif name in savory_breakfast:
        slots = ['breakfast', 'lunch', 'dinner']
    entries.append({'id': recipe['id'], 'name': name, 'meal_types': slots,
                    'adaptation_rules': rules.get(name, []),
                    'expected_food': {'servings': recipe['servings'], 'steps': recipe['steps'],
                                      'minutes': recipe['minutes'], 'active_minutes': recipe['active_minutes'],
                                      'ingredients': sorted(recipe['ingredients'], key=lambda i: i['step_key'])}})
target = ROOT / 'supabase/data/household_recipe_features_20261207.json'
target.write_text(json.dumps({'reviewed_on': '2026-12-07', 'recipes': entries}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
template = (ROOT / 'tool/household_recipe_features.sql').read_text(encoding='utf-8')
payload = json.dumps({'reviewed_on': '2026-12-07', 'recipes': entries}, ensure_ascii=False, separators=(',', ':'))
(ROOT / 'supabase/migrations/202612070004_curated_meal_types_and_adaptations.sql').write_text(
    template.replace('__RECIPE_FEATURE_DATA__', payload), encoding='utf-8')
print(f"Prepared {len(entries)} meal classifications, {sum('dinner' in e['meal_types'] for e in entries)} dinners and {sum(len(e['adaptation_rules']) for e in entries)} reviewed adaptations.")

"""Compare a fresh public API snapshot with the reviewed import, including all ingredients."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
pack = json.loads((ROOT / 'supabase/data/zutio_recipes_20261207.json').read_text(encoding='utf-8'))
live = json.loads((ROOT / 'build/recipe-audit-source.json').read_text(encoding='utf-8-sig'))
before = json.loads((ROOT / 'build/zutio-existing-before.json').read_text(encoding='utf-8-sig'))
by_id = {r['id']: r for r in live}
fields = ['id', 'name', 'prep_minutes', 'servings', 'steps', 'image_url', 'description', 'source_metadata',
    'primary_side', 'dish_type', 'main_ingredient', 'active_minutes', 'preparation_method', 'flavors',
    'cost_class', 'verified_allergens', 'verified_diets', 'categories', 'meal_types', 'adaptation_rules',
    'calories_kcal_per_serving', 'protein_g_per_serving', 'carbs_g_per_serving', 'fat_g_per_serving', 'nutrition_is_estimated']
for expected in pack['recipes']:
    actual = by_id[expected['id']]
    assert actual['is_published'] and actual['deleted_at'] is None, expected['name']
    for key in fields:
        assert actual[key] == expected[key], (expected['name'], key, actual[key], expected[key])
    ingredients = [dict(ingredient_id=i['ingredient_id'], name=i['ingredients']['name'],
        quantity=i['quantity'], unit=i['unit'], step_key=i['step_key']) for i in actual['recipe_ingredients']]
    key = lambda i: (i['ingredient_id'], i['unit'], i['step_key'])
    assert sorted(ingredients, key=key) == sorted(expected['ingredients'], key=key), expected['name']
for original in before:
    current = dict(by_id[original['id']])
    original = dict(original)
    for r in [current, original]:
        r['recipe_ingredients'] = sorted(r['recipe_ingredients'], key=lambda i: (i['ingredient_id'], i['unit']))
    assert current == original, ('Existing recipe changed', original['id'])
print(f'PASS: all 120 recipes published with exact metadata and ingredient quantities; all {len(before)} existing recipes unchanged. Public catalog: {len(live)} recipes.')

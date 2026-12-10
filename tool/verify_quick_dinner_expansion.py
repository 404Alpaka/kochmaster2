"""Verify a fresh public snapshot against the pack and its pre-import baseline."""
import copy
import json
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf-8-sig'))


def canonical(row):
    row = copy.deepcopy(row)
    row['recipe_ingredients'] = sorted(row['recipe_ingredients'], key=lambda i:
        (i['ingredient_id'], i['unit'], i.get('step_key') or ''))
    return row


def main():
    pack = read('supabase/data/quick_dinners_20261210.json')
    live = read('build/recipe-audit-source.json')
    before = read('build/quick-dinners-before.json')
    coverage = read('build/quick-dinners-proposed-coverage.json')
    by_id = {r['id']: r for r in live}
    assert len(by_id) == len(live), 'Duplicate recipe IDs'
    expected_ids = {r['id'] for r in before} | {r['id'] for r in pack['recipes']}
    assert set(by_id) == expected_ids, 'Unexpected public catalog changes'
    for original in before:
        assert canonical(by_id[original['id']]) == canonical(original), ('Existing recipe changed', original['id'])
    fields = ['id', 'name', 'prep_minutes', 'servings', 'steps', 'image_url', 'description', 'source_metadata',
        'primary_side', 'dish_type', 'main_ingredient', 'active_minutes', 'preparation_method', 'flavors',
        'cost_class', 'verified_allergens', 'verified_diets', 'categories', 'meal_types', 'adaptation_rules',
        'calories_kcal_per_serving', 'protein_g_per_serving', 'carbs_g_per_serving', 'fat_g_per_serving', 'nutrition_is_estimated']
    for expected in pack['recipes']:
        actual = by_id[expected['id']]
        assert actual['is_published'] and actual['deleted_at'] is None, expected['name']
        for field in fields:
            assert actual[field] == expected[field], (expected['name'], field)
        ingredients = [dict(ingredient_id=i['ingredient_id'], name=i['ingredients']['name'],
            quantity=i['quantity'], unit=i['unit'], step_key=i['step_key']) for i in actual['recipe_ingredients']]
        key = lambda i: (i['ingredient_id'], i['unit'], i['step_key'])
        assert sorted(ingredients, key=key) == sorted(expected['ingredients'], key=key), expected['name']
    # All fields consumed by the real planner match its already audited input.
    proposed = read('build/quick-dinners-proposed-catalog.json')
    assert len(proposed) == len(live)
    for row in proposed:
        actual = by_id[row['id']]
        for field in fields:
            assert actual[field] == row[field], ('Audited planner input differs', row['id'], field)
    assert coverage['profile_count'] == coverage['passing_profiles'] == 960
    assert coverage['failing_profiles'] == 0
    assert min(p['eligible_recipes'] for p in coverage['profiles']) >= 32
    assert len(coverage['simulations']) == 18
    assert all(s['all_days_filled'] and s['restrictions_respected'] and
        not s['repeat_found'] and not s['same_name_repeated'] for s in coverage['simulations'])
    report = dict(
        checked_at_utc=datetime.now(timezone.utc).isoformat(),
        passed=True,
        published_recipes=len(live),
        dinner_records=sum('dinner' in r['meal_types'] for r in live),
        new_recipes_verified=len(pack['recipes']),
        unchanged_existing_recipes=len(before),
        all_recipe_fields_and_ingredient_quantities_match=True,
        planner_input_matches_public_catalog=True,
        checked_filter_combinations=coverage['profile_count'],
        passing_filter_combinations=coverage['passing_profiles'],
        minimum_distinct_dinners=min(p['eligible_recipes'] for p in coverage['profiles']),
        four_week_simulations=len(coverage['simulations']),
        all_simulations_complete_and_without_repeated_names=True,
        recipes_without_images=sum(r['image_url'] is None for r in pack['recipes']),
        coverage_report='build/quick-dinners-proposed-coverage.json',
        scope=coverage['scope'],
        summary=coverage['summary'])
    output = ROOT / 'build/quick-dinners-live-verification.json'
    output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f"PASS: {len(pack['recipes'])} exact new recipes, {len(before)} existing recipes unchanged; "
          f"{len(live)} published recipes; all 960 filter combinations have at least 32 different dinners; "
          "18 complete four-week simulations without repeats. Public catalog matches audited planner input.")


if __name__ == '__main__':
    main()

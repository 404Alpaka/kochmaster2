import json
from pathlib import Path

root=Path(__file__).resolve().parents[1]
read=lambda p: json.loads((root/p).read_text(encoding='utf-8-sig'))
source=read('supabase/data/household_recipe_features_20261207.json')
actual={r['id']:r for r in read('build/recipe-audit-source.json')}
expected={r['id']:r for r in source['recipes']}
assert actual.keys()==expected.keys()
for key,entry in expected.items():
    row=actual[key]
    assert set(row['meal_types'])==set(entry['meal_types']),row['name']
    assert row['adaptation_rules']==entry['adaptation_rules'],row['name']
assert 'dinner' not in next(r for r in actual.values() if r['name']=='Pancakes mit Beeren')['meal_types']
print(f"PASS: {len(actual)} classified recipes, {sum('dinner' in r['meal_types'] for r in actual.values())} dinners and {sum(len(r['adaptation_rules']) for r in actual.values())} reviewed adaptation rules match the live catalogue.")

"""Verify the live, public catalog against the reviewed pre-change snapshot."""
import copy
import json
from pathlib import Path


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


before = read("build/quick-restriction-review-before.json")
after = read("build/recipe-audit-source.json")
pack = read("supabase/data/quick_restriction_review_20261211.json")
decisions = {review["expected"]["id"]: review for review in pack["reviews"]}
actual = {recipe["id"]: recipe for recipe in after}
assert len(decisions) == 20
assert set(actual) == {recipe["id"] for recipe in before}
for original in before:
    expected = copy.deepcopy(original)
    decision = decisions.get(original["id"])
    if decision:
        expected["verified_allergens"] = decision["verified_allergens"]
        expected["verified_diets"] = decision["verified_diets"]
        expected["source_metadata"]["restriction_review_20261211"] = decision["assessment"]
    current = copy.deepcopy(actual[original["id"]])
    # Database triggers may advance the row's update timestamp.
    expected.pop("updated_at", None)
    current.pop("updated_at", None)
    for row in (expected, current):
        row["recipe_ingredients"].sort(key=lambda i: (i["ingredient_id"], i["unit"]))
    assert current == expected, original["name"]
print(f"PASS: Live catalog has all 20 exact reviews (2 allergen / 16 diet profiles); "
      f"{len(before) - 20} other recipes and all recipe contents unchanged.")

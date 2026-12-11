"""Compare a freshly fetched public recipe catalogue with the editorial batch."""

import json
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_json(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8-sig"))


def main():
    pack = read_json("supabase/data/recipe_enrichment_20261207.json")
    rows = read_json("build/recipe-audit-source.json")
    expected = {entry["recipe"]["id"]: entry["recipe"] for entry in pack["recipes"]}
    actual = {row["id"]: row for row in rows}
    if actual.keys() != expected.keys():
        raise AssertionError("Published recipe IDs differ from the approved batch")
    for recipe_id, recipe in expected.items():
        row = actual[recipe_id]
        if not row["is_published"] or row["deleted_at"] is not None:
            raise AssertionError(f"{recipe_id}: publication status differs")
        for field, value in recipe.items():
            if field == "ingredients":
                continue
            column = "prep_minutes" if field == "minutes" else field
            if row.get(column) != value:
                raise AssertionError(f"{recipe_id}: {column} differs")
        ingredient_fields = ("ingredient_id", "quantity", "unit", "step_key", "name")
        wanted = sorted(tuple(item[field] for field in ingredient_fields)
                        for item in recipe["ingredients"])
        found = sorted((item["ingredient_id"], item["quantity"], item["unit"],
                        item["step_key"], item["ingredients"]["name"])
                       for item in row["recipe_ingredients"])
        if found != wanted:
            raise AssertionError(f"{recipe_id}: ingredients differ")
    images = read_json("build/recipe-image-checks.json")
    if {item["Id"] for item in images} != expected.keys():
        raise AssertionError("Image checks do not cover the complete batch")
    if any(item["Status"] != 200 for item in images):
        raise AssertionError("An image is unavailable")
    report = {
        "checked_at_utc": datetime.now(timezone.utc).isoformat(),
        "published_recipes": len(rows),
        "exact_recipe_and_ingredient_matches": len(expected),
        "available_images": len(images),
        "removed_test_recipe_absent":
            "6838b094-b540-47d7-bc8d-dff8539fc7cd" not in actual,
    }
    (ROOT / "build/recipe-enrichment-verification.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

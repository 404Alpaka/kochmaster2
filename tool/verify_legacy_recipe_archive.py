"""Verify merged supplementary data after refreshing the public recipe audit."""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_json(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8-sig"))


def main():
    legacy = read_json("supabase/data/legacy_recipe_catalog_20261207.json")
    current = read_json("build/recipe-audit-source.json")
    links = {}
    for row in current:
        imported = (row.get("source_metadata") or {}).get("legacy_km_20261119")
        if imported:
            key = imported["original_id"]
            assert key not in links, f"Duplicate source mapping: {key}"
            links[key] = row
    assert len(links) == len(legacy["km_recipes"]) == 50
    for source in legacy["km_recipes"]:
        row = links[source["id"]]
        assert row["name"] == source["title"]
        assert row["image_url"] == source["image_url"]
        assert row["description"] == source["description"].strip()
        imported = row["source_metadata"]["legacy_km_20261119"]
        assert imported["review_status"] == "historical_unverified"
        for field in ("slug", "category", "tags", "prep_time_minutes",
                      "cook_time_minutes", "total_time_minutes", "image_path"):
            assert imported[field] == source[field], f"{source['title']}: {field}"
        assert imported["original_servings"] == source["servings"]
    print("PASS: All 50 descriptions and supplementary import histories match the original source.")


if __name__ == "__main__":
    main()

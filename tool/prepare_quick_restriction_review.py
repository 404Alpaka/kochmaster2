"""Prepare individual restriction decisions for 20 existing quick dinners."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION = 'quick-restriction-review-20261211'
VEGETARIAN = ['Vegetarisch']
VEGAN = ['Vegetarisch', 'Vegan']

# None is intentionally unknown; [] is an explicitly reviewed negative match.
# In particular, known positive allergen hits are not a complete allergen review.
DECISIONS = [
    ('Belugalinsen-Schale mit Orange, Fenchel und Bergkäse', ['Milch'], None,
     'Bergkäse ist die Milchzutat; die übrigen benannten Grundzutaten ergeben keine der anderen fünf App-Gruppen.',
     'Die Art des Labs im Bergkäse ist nicht angegeben; Vegetarisch und Vegan werden nicht freigegeben.'),
    ('Bohnen-Penne mit Petersilie und Kapern', None, VEGETARIAN,
     'Penne: Getreidebasis und möglicher Eianteil sind nicht spezifiziert. Eine vollständige Allergenliste bleibt offen.',
     'Die beschriebene Rezeptur ist vegetarisch; Vegan bleibt wegen nicht spezifizierter Pasta ohne Bestätigung.'),
    ('Brokkoli-Räuchertofu-Pfanne mit Glasnudeln', None, VEGAN,
     'Sojasauce enthält Soja; Weizenanteil der Sauce sowie Würzung des Räuchertofus und Glasnudelzusammensetzung müssen deklariert werden. Sesamöl ist ein weiteres Allergen außerhalb der sechs App-Gruppen.',
     'Die benannten Rezeptzutaten sind pflanzlich: Tofu, Gemüse, Glasnudeln, Sojasauce und Pflanzenöle; keine tierische Zutat in Liste oder Anleitung.'),
    ('Bulgur-Schale mit Räuchertofu und sauren Äpfeln', None, VEGAN,
     'Bulgur liefert Gluten und Tofu Soja. Ohne Zusammensetzung des gewürzten Räuchertofus ist die vollständige Negativprüfung der übrigen Gruppen offen.',
     'Bulgur, Räuchertofu, Apfel, Kürbiskerne, Rapsöl, Apfelessig und Wasser bilden die ausdrücklich pflanzliche Rezeptur.'),
    ('Cremige Rote-Bete-Bohnen-Suppe mit Apfelwürfeln', None, VEGETARIAN,
     'Schmand enthält Milch. Die nicht spezifizierte Gemüsebrühe verhindert die vollständige Prüfung weiterer Allergene.',
     'Schmand schließt Vegan aus; mit der angegebenen Gemüsebrühe statt Fleischbrühe ist die Rezeptur vegetarisch.'),
    ('Fenchel-Grapefruit-Schale mit Räuchertempeh', None, VEGAN,
     'Tempehgrundlage und Räuchertempeh-Würzung sind nicht spezifiziert; Soja und mögliche weitere Gruppen müssen anhand der Zusammensetzung geprüft werden.',
     'Tempeh, Gemüse, Grapefruit, Ahornsirup, Kerne und Olivenöl sind die beschriebenen pflanzlichen Zutaten; Honig oder andere tierische Zutaten sind nicht angegeben.'),
    ('Frühlingszwiebel-Reisnudeln mit Räucherlachs und Gurke', None, [],
     'Soja durch Sojasauce; mögliche Weizenanteile der Sauce sowie Reisnudel- und Räucherlachszusammensetzung sind offen. Fisch und Sesam sind zusätzliche Gruppen außerhalb der App-Auswahl.',
     'Räucherlachs schließt Vegetarisch und Vegan eindeutig aus; die bestätigte Liste ist deshalb leer.'),
    ('Kalte Soba mit Nori und Zitronen-Sesam-Sauce', None, VEGAN,
     'Edamame und Sojasauce liefern Soja. Soba kann Weizen enthalten; Sauce und Nudeln sind nicht vollständig deklariert. Tahini enthält zusätzlich Sesam.',
     'Nudeln, Edamame, Nori, Gurke, Tahini, Sojasauce, Zitronensaft und Wasser ergeben die beschriebene pflanzliche Rezeptur.'),
    ('Knackiger Apfel-Rettich-Salat mit warmen Sojabohnen', None, VEGAN,
     'Sojabohnen und Sojasauce liefern Soja; geröstete Erdnüsse liefern Erdnüsse. Weizen in Sojasauce und die Röstzutaten sind nicht vollständig angegeben; zusätzlich Sesamöl.',
     'Sojabohnen, Rettich, Apfel, Erdnüsse, Reisessig, Sojasauce und Sesamöl sind die beschriebenen pflanzlichen Zutaten.'),
    ('Lauch-Bergkäse-Spätzle aus der Pfanne', None, None,
     'Kochsahne, Butter und Bergkäse liefern Milch. Die Zutaten der fertigen Spätzle, insbesondere Getreide und Ei, fehlen.',
     'Milchprodukte schließen Vegan aus. Für Vegetarisch fehlen die Labangabe des Bergkäses und die Zusammensetzung der Fertigspätzle.'),
    ('Mais-Avocado-Reisschale mit Räucherpaprika-Limetten-Butter', None, VEGETARIAN,
     'Butter liefert Milch. Die Mikrowellen-Reispackung ist nicht als reiner ungewürzter Reis spezifiziert; weitere Zutaten müssen geprüft werden.',
     'Butter schließt Vegan aus. Die benannte Rezeptur aus Reis, Mais, Avocado, Kürbiskernen, Butter und Gewürz ist vegetarisch.'),
    ('Mais-Kokos-Suppe mit Limette und Bohnen', None, VEGETARIAN,
     'Kokosmilch ist keine Milchzutat. Die konkrete Gemüsebrühe ist nicht deklariert, deshalb keine vollständige Allergenfreigabe.',
     'Die Rezeptur mit Gemüsebrühe ist vegetarisch. Vegan bleibt offen, da Gemüsebrühe weitere, beispielsweise milchbasierte Zutaten enthalten kann.'),
    ('Miso-Rührei-Reisschale mit Gurke', None, VEGETARIAN,
     'Hühnerei liefert Eier. Grundlage und Getreideanteil der hellen Misopaste sowie die Reispackung sind nicht spezifiziert; zusätzlich Sesam.',
     'Ei schließt Vegan aus. Mit Misopaste statt Dashi-/Fischbrühe ist die beschriebene Rezeptur vegetarisch.'),
    ('Orzo mit Oliven, Zitrone und Ziegenkäse', None, None,
     'Ziegenfrischkäse liefert Milch. Getreidebasis und möglicher Eianteil der Orzo-Nudeln sind nicht vollständig angegeben.',
     'Die Lab-/Gerinnungsmittelangabe des Ziegenfrischkäses fehlt; keine vegetarische Freigabe. Milch schließt Vegan aus.'),
    ('Paprika-Mandel-Suppe mit knusprigen Kichererbsen', None, VEGETARIAN,
     'Mandelmus liefert Schalenfrüchte. Gemüsebrühe und eingelegte Paprika sind nicht vollständig deklariert; keine Negativfreigabe der anderen Gruppen.',
     'Die mit Gemüsebrühe beschriebene Rezeptur ist vegetarisch. Vegan bleibt ohne konkrete Zusammensetzung der Brühe offen.'),
    ('Paprika-Rauchforellen-Salat mit Pellkartoffeln', ['Milch'], [],
     'Naturjoghurt liefert Milch. Die weiteren benannten Grundzutaten sind Kartoffeln, Paprika, Dill, Weißweinessig und unverändert verwendete Räucherforelle; daraus ergibt sich keine weitere der sechs App-Gruppen. Fisch liegt außerhalb der App-Auswahl.',
     'Forelle schließt Vegetarisch und Vegan eindeutig aus; bestätigte Liste ohne Treffer.'),
    ('Räucherlachs-Stulle mit Apfel und Dillquark', None, [],
     'Quark liefert Milch. Getreide- und weitere Zutaten des Vollkornbrots sind unbekannt; Fisch liegt zusätzlich außerhalb der sechs App-Gruppen.',
     'Räucherlachs schließt beide angebotenen Ernährungsweisen eindeutig aus.'),
    ('Schnelle Polenta mit Zucchini, Zitrone und Parmesan', None, [],
     'Parmesan liefert Milch; Gemüsebrühe und Instant-Polenta sind nicht vollständig spezifiziert, deshalb keine vollständige Allergenfreigabe.',
     'Der ausdrücklich genannte Parmesan wird mit tierischem Lab hergestellt und ist nicht vegetarisch; Milch schließt Vegan aus.'),
    ('Spanische Erbsen-Rühreier mit Serrano', None, [],
     'Hühnerei liefert Eier. Baguettezusammensetzung und weitere Produktzutaten sind nicht vollständig angegeben.',
     'Serranoschinken schließt Vegetarisch und Vegan eindeutig aus.'),
    ('Tom-Yum-Glasnudelsuppe mit Pilzen', None, None,
     'Tom-Yum-Paste, Gemüsebrühe und Glasnudeln sind nicht vollständig deklariert. Paste kann zusätzliche Fisch-/Krebstierzutaten enthalten; keine vollständige Negativprüfung möglich.',
     'Ohne deklarierte Tom-Yum-Paste ist nicht belegt, dass die Rezeptur vegetarisch oder vegan ist; beide Freigaben bleiben unbekannt.'),
]


def basis(row):
    return dict(id=row['id'], name=row['name'], prep_minutes=row['prep_minutes'],
        servings=row['servings'], steps=row['steps'], ingredients=[
            dict(ingredient_id=i['ingredient_id'], name=i['ingredients']['name'],
                 quantity=i['quantity'], unit=i['unit'], step_key=i['step_key'])
            for i in sorted(row['recipe_ingredients'], key=lambda i: (i['ingredient_id'], i['unit']))])


def main():
    rows = json.loads((ROOT / 'build/recipe-audit-source.json').read_text(encoding='utf-8-sig'))
    by_name = {r['name']: r for r in rows}
    reviews = []
    for name, allergens, diets, allergen_reason, diet_reason in DECISIONS:
        row = by_name[name]
        assert row['prep_minutes'] < 15 and 'dinner' in row['meal_types']
        assert row['verified_allergens'] is None and row['verified_diets'] is None, name
        reviews.append(dict(
            expected=basis(row), verified_allergens=allergens, verified_diets=diets,
            assessment=dict(version=VERSION, reviewed_on='2026-12-11',
                allergens_complete=allergens is not None, diet_complete=diets is not None,
                allergen_reason=allergen_reason, diet_reason=diet_reason,
                scope='Rezepturbezogene Prüfung der benannten Zutaten und Anleitung; sechs App-Allergengruppen. Keine Handelsprodukt- oder Spurenprüfung.')))
    assert len(reviews) == 20
    pack = dict(version=VERSION, reviews=reviews, references=[
        'https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html',
        'https://www.parmigianoreggiano.com/de/produkt-kunst-produktion'])
    (ROOT / 'supabase/data/quick_restriction_review_20261211.json').write_text(
        json.dumps(pack, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    template = (ROOT / 'tool/quick_restriction_review.sql').read_text(encoding='utf-8')
    (ROOT / 'supabase/migrations/202612110001_review_quick_recipe_restrictions.sql').write_text(
        template.replace('/* REVIEW_DATA */', json.dumps(pack, ensure_ascii=False, separators=(',', ':'))), encoding='utf-8')
    (ROOT / 'build/quick-restriction-review-before.json').write_text(
        json.dumps(rows, ensure_ascii=False), encoding='utf-8')
    print(f"Prepared {len(reviews)} individual reviews: "
          f"{sum(r['verified_allergens'] is not None for r in reviews)} complete allergen profiles, "
          f"{sum(r['verified_diets'] is not None for r in reviews)} diet profiles. Unknown fields stay NULL.")


if __name__ == '__main__':
    main()

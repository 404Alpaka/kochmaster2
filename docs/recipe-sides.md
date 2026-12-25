# Rezepte mit wählbaren Beilagen

Zutio lädt das Grundrezept und alle Beilagen gemeinsam aus Supabase. Als
Vorlage dient die [Weihnachtsente](../supabase/migrations/202612250001_recipe_side_dishes.sql).
Ihre ID lautet `zutio-christmas-duck`. Weitere Gerichte können über den
Supabase Table Editor oder SQL angelegt werden. Die Rezeptverwaltung in
Flutter bearbeitet weiterhin das Grundrezept.

## Ein Gericht anlegen

1. In `recipes` einen Entwurf mit einer vollständigen Zubereitung ohne
   Beilagen anlegen. Nur die Zutaten des Grundrezepts gehören in
   `recipe_ingredients`. Das Bild in den öffentlichen Bucket `recipe-images`
   hochladen und die öffentliche HTTPS-Adresse als `image_url` speichern.
2. In `recipe_side_dishes` pro Beilage eine Zeile mit der `recipe_id`
   und einer innerhalb des Rezepts eindeutigen `id` anlegen. Die ID bleibt
   auch bei Umbenennungen gleich, damit Wochenvorlagen sie wiederfinden.
3. In `recipe_side_ingredients` die Zutaten über `recipe_id`, `side_id`
   und `ingredient_id` zuordnen. Mengen gelten für die in `recipes.servings`
   angegebene Portionenzahl. Die Hauptzutat der Beilage erhält die kleinste
   `sort_order`, denn ihre Menge steht direkt bei der Auswahl. Die Einheiten
   sind `g`, `ml` und `Stück`. Gleiche Zutaten mit gleicher Einheit werden
   addiert. Salz daher nur mit der zusätzlichen Menge eintragen.
4. Das fertige Rezept mit `is_published = true` veröffentlichen. In Zutio
   die Rezeptliste nach unten ziehen. Änderungen an Beilagen eines bereits
   veröffentlichten Gerichts am besten gemeinsam in einer Transaktion speichern.

## Felder für die Auswahl

| Feld | Wirkung |
|---|---|
| `label` | Name der Beilage in der App |
| `selected_by_default` | Beim Öffnen vorausgewählt |
| `sort_order` | Reihenfolge der Auswahl und bei gleicher Einfügeposition |
| `after_step` | Anzahl der Grundschritte vor den Beilagenschritten. 0 steht für den Anfang. |
| `steps` | Kochschritte der Beilage in der gewünschten Reihenfolge |
| `active_minutes` | Zusätzliche aktive Arbeit |
| `extra_minutes` | Verlängerung der Gesamtzeit. Bei paralleler Zubereitung 0. |
| `category` | Optionale Rezeptkategorie der ausgewählten Beilage |

Auf dem Grundrezept ergänzt `side_dish_hint` einen Hinweis unter der Auswahl.
`search_terms` enthält weitere Suchbegriffe. Die App durchsucht auch die
Beilagennamen. `occasion = 'christmas'` ordnet das Gericht dem Weihnachtsfilter
zu und begrenzt automatische Wochenvorschläge auf Dezember.

## Bestehende Pläne und Offline-Nutzung

Der Katalogcache enthält die Auswahlmöglichkeiten. Wochenpläne und laufende
Kochvorgänge speichern die gewählten Zutaten und Schritte. Wochenvorlagen
verwenden die IDs mit dem aktuellen Katalog. Fehlt eine gewählte Beilage,
meldet Zutio das Gericht als nicht mehr vollständig verfügbar.
Ein manueller Zutatentausch fixiert die gewählte Variante, damit die
Ersetzung beim Neuberechnen nicht verloren geht. Für Kombinationen werden
Nährwerte und geprüfte Ernährungsangaben des Grundrezepts nicht übernommen.
Wie andere externe Rezeptbilder braucht das Foto eine Verbindung, falls es
nicht mehr im Bildercache liegt.

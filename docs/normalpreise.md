# Normalpreise für Zutio

Im REWE-Onlinekatalog werden Preise je Filiale, Einkaufsart und Produkt getrennt behandelt. Eine neue Veröffentlichung setzt das Alter einer Beobachtung nicht zurück. Der Zeitpunkt der Preisbeobachtung zählt. Ab mehr als 48 Stunden oder bei einem künftigen Einkauf wird der Normalpreis als Schätzung angezeigt. Aktionspreise benötigen eine höchstens 48 Stunden alte Beobachtung, einen belegten Zeitraum und ggf. die aktivierte App-Option. Ein fehlender Normalpreis lässt sich nicht aus einem Rabatt ableiten.

| Warengruppe | Prüfung nach Tagen | Höchstalter am Einkaufstag in Tagen |
| --- | ---: | ---: |
| Milchprodukte einschließlich Butter | 14 | 60 |
| Trockenvorrat und Konserven | 30 | 180 |
| Gewürze | 60 | 365 |
| Fleisch und Fisch | 7 | 30 |
| Obst, Gemüse und unklare Gruppen | 7 | 21 |
| Tiefkühlprodukte und Getränke | 30 | 90 |

Die Zuordnung nutzt Kategorien und Produktnamen. In der Einkaufsliste mit offenen Artikeln prüft die App bei fälligen Produkten den veröffentlichten Supabase-Stand höchstens einmal täglich je Markt und Service innerhalb einer Sitzung. Die Prüfung startet keinen kostenpflichtigen Anbieterauftrag. Eine neue Preisbeobachtung entsteht erst beim Einlesen einer neuen Quelle. Für die private Bonhistorie und regionale Open-Prices-Beobachtungen gelten weiterhin die separaten [Regeln des Pilotgebiets](open-prices-pilot.md).

## Erstbestand oder Ergänzung aus einer Lieferdatei

Das Werkzeug benötigt Node und Dart. Die Eingabe ist eine JSON-Datei je Markt mit market_id als Zeichenfolge, service (pickup oder delivery), optional name und address sowie dem Array products. Pro Artikel werden folgende Felder benötigt.

- id als REWE-Artikelnummer, name, url als offizielle REWE-Produkt-URL mit ID, pack_size mit Menge und Einheit
- price_market und price_service aus der Quelle, currency EUR, regular_price als Euro-Zahl, on_offer false, available true, fetched_at als tatsächlicher Beobachtungszeitpunkt in ISO 8601 mit Zeitzone
- Optional brand, gtin, categories, ingredients, allergens, tags, deposit und ingredient_ids als Liste der Kandidaten aus dem Zutatenkatalog

Mit `node tool/prepare_normal_prices.mjs datei.json` wird die Datei lokal aufbereitet. Die Ausgaben snapshot.json und review.json liegen unter build/normal-prices im Unterordner für Markt und Service. Eine vorhandene Katalogdatei kann separat über `dart tool/price_review.dart < snapshot.json` nach fälligen Artikeln gefiltert werden.

Nur mit dem zusätzlichen Schalter `--publish` und serverseitig gesetzten SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY liest das Werkzeug den bestehenden Stand und ergänzt ihn über die vorhandene Supabase-Funktion. Ältere Beobachtungen überschreiben keine neueren. Bei abweichender Produktidentität bricht der Import ab. Neue Zutatentreffer bleiben zur Prüfung vorgemerkt. Die Freigabe ist ein eigener Schritt. Das Werkzeug ruft keine Händler-API auf.

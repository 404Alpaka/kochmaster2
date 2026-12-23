# Offene Preise in Zutio

[Vorino 2.0.1](https://vorinoapp.de/opendata/packungspreise-v2.0.1.json) basiert auf [Open Prices von Open Food Facts](https://prices.openfoodfacts.org/). Die offenen Preisdaten und abgeleiteten Preisansichten stehen unter [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).

Die vollständige offene Teilmenge ist über die Supabase-REST-Schnittstelle unter `/rest/v1/zutio_open_food_prices?select=source,data&order=source.desc,data->>id.asc` mit dem öffentlichen Projektschlüssel lesbar. Für weitere Seiten offset und limit verwenden. Diese Datenbank enthält weder persönliche Bons noch Zutios interne Produktzuordnungen. Bei Veröffentlichung die Datenbank inklusive Quellen und Lizenz als maschinenlesbaren Download zugänglich halten.

## Betrieb

Der Vorino-Snapshot vom 24.09.2026 enthält 55 Zutaten und 27 Warengruppen. Packungseinheiten sind in der JSON-Datei nicht explizit enthalten. Die Zuordnung in open_estimates.dart ist eine Annahme. Mehrdeutige Einheiten wie Dosen werden nicht umgerechnet. Einige Zutaten ohne Einzelpreise erhalten einen ausdrücklich markierten Warengruppenwert.

Um 02:35 UTC fordert pg_cron täglich die ersten fünf Seiten deutscher Open-Prices-Normalpreise an. Um 02:38 und 02:52 UTC werden die Antworten verarbeitet. Die letzten 90 Tage sind zulässig. Keine Vollsynchronisierung, nachträglich gelöschte oder rabattierte Beobachtungen können bis zur Altersgrenze verbleiben. Der Import ist unabhängig vom Pilotgebiet Geltow.

```sql
select started, result from zutio_prices.de_runs order by started desc limit 10;
select count(*) observations, count(distinct ean) products, max(observed) latest from zutio_prices.de_prices;
```

Die App liest die jüngste Beobachtung je EAN aus der offenen Teilmenge. Sie lädt freigegebene Barcodes separat und verbindet beide Quellen nur im Arbeitsspeicher. Bei widersprüchlicher Freigabe oder abweichender Packungsgröße wird der Barcode ausgelassen. Die optionale SQL-Ansicht zutio_open_estimates bleibt für Zusammenfassungen nach Produktnamen verfügbar.

Ohne Freigabe verwendet PriceProductMatcher vollständige normalisierte Bezeichnungen, das Bon-Wörterbuch und enge Aliase. Eine spezifische Sorte darf für eine allgemeinere Anfrage einspringen, etwa Penne für Nudeln. Der Preis ist der Median je Zuordnung, Menge und Einheit. Bei mehreren Packungen gilt das jüngste Beobachtungsdatum der jeweiligen Gruppe. Die Zuordnung dient ausschließlich der Kostenschätzung. Sie ändert weder den Vorrat noch die Zutaten oder Allergenangaben. Fehlt ein passender Name, bleibt der Open-Prices-Wert offen. Vorrang haben passende Open-Prices-Werte vor Vorino. Pro Portion zählt der anteilige Verbrauch. Für den Einkauf zählt die günstigste passende Packungsvariante mit ganzen Packungen oder der lose Preis. Bestehende regionale Preise, persönliche Bonmittel und REWE-Referenzen behalten ihren Vorrang im Einkauf. Bonmittel sind anteilige Schätzungen. Bei fehlenden Werten zeigt die App Teilsummen.

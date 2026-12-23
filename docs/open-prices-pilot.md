# Preisvergleich im Pilotgebiet Geltow

Unter Einkauf → Preise vergleichen zeigt Zutio die Abdeckung der offenen, noch zu kaufenden Artikel. Die obere Zahl zählt jeden Artikel höchstens einmal. Sie bezieht sich auf alle verfügbaren Quellen zusammen. Nur der Abschnitt „Gleiche Einkaufsliste“ vergleicht dieselben Positionen der Märkte mit verfügbaren Preisen. Packungsgrößen und Marken können abweichen. Ein Warenwert enthält kein Pfand.

## Quellen

- Für jede gespeicherte Filiale werden passende, gültige lokale Angebote aus dem bestehenden Angebotsbestand und danach eigene Bonpreise der explizit gewählten Filiale berücksichtigt. App- und Bonusbedingungen werden im Filialvergleich ausgeschlossen. Bonwerte sind Schätzungen anhand der jüngsten passenden Beobachtungen innerhalb von 30 Tagen.
- REWE-Abholung und Lieferung haben getrennte Spalten, sofern ein Katalog geladen ist. Hier gelten weiterhin die geprüften Zuordnungen, Gültigkeitsfristen und die [Fristen für Normalpreise](normalpreise.md). Das Öffnen der Preisübersicht löst keinen kostenpflichtigen Katalogimport aus.
- Die Orientierungspreise sind von den Filialsummen getrennt. Bei einem gespeicherten Markt mit PLZ 14548 wird die jüngste passende regionale Beobachtung bevorzugt. Erforderlich sind eine eindeutige freigegebene EAN, passende Zutat und bekannte Packungsgröße. Rabatte werden ausgeschlossen. Sonst wird das Mittel passender persönlicher Bon-Grundpreise aus höchstens 180 Tagen angezeigt. Die bisherige persönliche Bonprognose bleibt separat verfügbar.
- Beim Import können Nutzer die Filiale unter „Bonpreise auf diesem Gerät merken“ auswählen. Nur bei eindeutig zugeordneten freigegebenen Produkten werden Katalog-ID und ggf. EAN lokal am Bonpreis gespeichert. Eine manuelle Änderung der Zutat hebt den Produktbezug auf. Die Bonpreise werden nicht in die öffentliche Preistabelle hochgeladen.

## Betrieb

Quelle [Open Prices von Open Food Facts](https://prices.openfoodfacts.org/) unter [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). [API](https://prices.openfoodfacts.org/api/docs). Die Tabelle public.open_price_observations enthält ausschließlich einen gefilterten Ausschnitt dieser öffentlichen Quelle. Keine Verknüpfungen mit privaten Daten werden veröffentlicht.

Die Migration 202612230001_open_price_pilot.sql setzt pg_cron, pg_net und public.valid_product_ean voraus. Bei neuen Projekten die Erweiterungen vor der Migration aktivieren. Der Zeitplan lädt um 02:10 Uhr in der Cron-Zeitzone die jüngsten 100 Produktbeobachtungen im Radius von 25 km um 52.36, 12.97. Höchstens ein Abruf in 23 Stunden. Die Verarbeitung um 02:13 und 02:25 Uhr startet keinen weiteren Abruf. Bei manueller Erstinstallation nach Abschluss des HTTP-Abrufs einmal select zutio_prices.collect() ausführen.

Der Import akzeptiert Euro-Produktpreise mit gültiger EAN und PLZ aus den letzten 90 Tagen. Der ursprüngliche Beobachtungstag bleibt erhalten. Bei einem Abruffehler bleibt der letzte Stand erhalten, nach 48 Stunden ohne erfolgreiche Aktualisierung blendet die Leseregel ihn aus. Status partial weist auf mehr als 100 Quelltreffer hin. Für größere Datenmengen auf die täglichen Exporte der Quelle wechseln.

```sql
select started_at, finished_at, status, row_count
from zutio_prices.runs order by started_at desc limit 10;
select jobname, schedule, active from cron.job
where jobname like 'zutio-open-prices%';
select count(*) as observations, max(observed_on) as latest
from public.open_price_observations;
```

Der Zeitplan ruft weder ReefAPI noch API.SH auf. Die bestehenden REWE-Importaufträge und deren Zeitpläne bleiben unverändert. Supabase-Kontingente für Speicher, Rechenzeit und Datenverkehr gelten weiter.

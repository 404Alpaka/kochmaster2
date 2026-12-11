# Rezeptpflege vom 07.12.2026

88 bestehende Rezepte wurden in Supabase um vollständige Planungsmerkmale und
Bildadressen ergänzt. Der Import ist am 07.12.2026 erfolgreich abgeschlossen.
Der auf ausdrücklichen Nutzerwunsch entfernte Testeintrag „jannic wirs gefeuert“
wurde in den wiederherstellbaren Papierkorb verschoben.

## Inhalt

Alle 88 Rezeptfassungen enthalten Gesamtzeit, aktive Arbeitszeit, Basisportionen,
Zutaten mit Mengen und Einheiten, Schritte mit stabilen Zutatenverweisen,
Kategorien, Hauptbeilage, Gerichtsart, dominante Hauptzutat beziehungsweise
Gemüsemischung, Zubereitungsart, Geschmacksmerkmale, Kostenklasse und geprüfte
Angaben für die derzeit angebotenen Ernährungs- und Allergenausschlüsse.

Die bisher unvollständigen Einträge „Thunfischsalat“ und „Hähnchen mit Nudeln“
erhalten vollständige eigene Rezeptfassungen. Beim Tiramisu kommen 120 Minuten
Kühlzeit zur Gesamtzeit hinzu; Brownies berücksichtigen das Abkühlen.
Hülsenfruchtmengen bezeichnen ausdrücklich gegarte, abgetropfte Ware.

Zubereitungszeiten und Kostenklassen sind redaktionelle Planungswerte. Sie sind
keine gemessenen Kochversuche oder aktuellen Ladenpreise. Eine Kostenklasse
ersetzt weiterhin keine persönliche Kostenschätzung in Euro.

## Bilder

53 bereits vorhandene Bilder bleiben erhalten. Für die übrigen 35 Rezepte wurden
eigene Bilder mit dem eingebauten Imagegen-Werkzeug erzeugt und hochgeladen. Die Bilder sind
Illustrationen des jeweiligen Gerichts und werden in der App als
„KI-generiertes Bild · Serviervorschlag“ gekennzeichnet.

Die finalen WebP-Dateien liegen unter `assets/images/recipes/`; die
reproduzierbare Zuordnung mit Prompt und Dateiprüfsumme steht in
[supabase/data/recipe_image_prompts_20261207.json](../supabase/data/recipe_image_prompts_20261207.json).
Die Dateien wurden vor Anwendung der Migration unter unveränderten Dateinamen
in den bereits öffentlichen Bucket `km-recipe-images` hochgeladen. Bestehende
Dateien wurden nicht ersetzt.

## Nährwerte

Die Live-Datenbank enthielt bereits Nährwertschätzungen für 50 Rezepte, die das
bisherige Flutter-Modell noch nicht geladen hatte. Diese Angaben bleiben
erhalten. Bei den übrigen 38 Rezepten werden gerundete Schätzwerte aus der
Zutatenzusammensetzung ergänzt. Alle Werte bleiben ausdrücklich geschätzt.

Berechnungsbasis und angenommene essbare Stückgewichte stehen in
`supabase/data/recipe_nutrition_estimation_basis_20261207.json`. Die Werte sind
allgemeine Autoren-Schätzwerte und keine geprüften Produktanalysen. Der Generator
berechnet Energie, Eiweiß, Kohlenhydrate und Fett je Basisportion. Die Anzeige
bleibt je Portion und verändert sich beim bloßen Skalieren der Gesamtmenge nicht.

Das Modell lädt und speichert diese Angaben jetzt auch in Rezept-Snapshots.
Zutatenersatz entfernt unpassende Nährwerte. Persönliche Rezepte behalten die
Werte bei unveränderter Zusammensetzung und passen sie bei einer geänderten
Basisportionenzahl an. Der serverseitige Admin-Speicherweg entfernt alte Werte,
wenn Zutaten, Mengen, Basisportionen oder die Zubereitung verändert werden.
Bestätigte Menüzeiten werden durch reine Nährwertänderungen nicht ungültig.

## Grundlage der Ernährungsprüfung

Die Deklarationen gelten für die ausdrücklich beschriebenen Rezeptzutaten.
Unspezifische Produkte werden genauer festgelegt, beispielsweise eifreie
Hartweizenpasta, Käse mit mikrobiellem Lab oder vegane, glutenfreie Gemüsebrühe.
Die Zubereitung enthält die notwendigen Hinweise zur Produktwahl. Parmesan
erhält keine vegetarische Freigabe. Die sechs angebotenen Ausschlüsse bleiben
Milch, Eier, Erdnüsse, Schalenfrüchte, Gluten und Soja. Andere Allergene und
Spuren sind damit nicht vollständig abgedeckt; die tatsächliche
Produktkennzeichnung bleibt maßgeblich.

Fachliche Grundlagen: [BZfE zu guten Rezeptangaben](https://www.bzfe.de/presse/pressemeldungen-archiv/oma-app-oder-kochbuch),
[Lebensmittelklarheit zu vegetarischem Käse](https://www.lebensmittelklarheit.de/fragen-antworten/zutaten-von-vegetarischem-kaese),
[LAVES zur Allergenkennzeichnung](https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html)
und [BfR zur Geflügelzubereitung](https://www.bfr.bund.de/fragen-und-antworten/thema/ausgewaehlte-fragen-und-antworten-zu-gefluegelfleisch/).
Die Rezepttexte sind eigene Formulierungen; die Quellen liefern keine
Prüfbestätigung für die einzelnen Gerichte oder die verwendeten Nährwertschätzungen.

## Anwendung und Absicherung

Der öffentliche Ausgangsstand steht in
`supabase/data/recipe_enrichment_source_20261207.json`; die bearbeiteten Daten in
`supabase/data/recipe_enrichment_20261207.json`. Der Generator
`tool/prepare_recipe_enrichment.py` erzeugt daraus zusammen mit
`tool/recipe_enrichment.sql` die Migration
`202612070001_complete_recipe_information.sql`.

Die Migration vergleicht sämtliche ursprünglichen Rezept- und Zutatenfelder.
Hat jemand seit der Prüfung ein Rezept geändert, wird die gesamte Transaktion
abgebrochen. Erfolgreich geänderte Originale werden einmalig samt Zutaten in
`recipe_editorial_backups` gespeichert. Diese Tabelle ist per RLS und fehlenden
API-Rechten für normale Nutzer und Gäste gesperrt. Wiederholte Ausführung
überschreibt weder spätere Bearbeitungen noch bestehende Sicherungen.
Gespeicherte private und gemeinsame Plan- und Menü-Snapshots bleiben erhalten.

Prüfungen:

```powershell
python tool/prepare_recipe_enrichment.py
node tool/test_recipe_enrichment.mjs
flutter test test/recipe_enrichment_test.dart
.\tool\check_recipe_images.ps1
.\tool\fetch_recipe_audit.ps1
dart run tool/audit_recipe_parameters.dart
python tool/verify_recipe_enrichment.py
```

Der SQL-Test verwendet eine isolierte PGlite-Datenbank mit den echten
Schema-Migrationen und prüft Vollständigkeit, Wiederholung, Abbruch nach fremder
Bearbeitung, geschützte Sicherungen, unveränderte Plan-Snapshots und das
Entfernen veralteter Nährwerte bei späteren Admin-Änderungen.

## Ergebnis der Abschlussprüfung

Die Datenbankabfrage nach dem Import bestätigt 88 veröffentlichte Rezepte mit
Bild, Arbeitszeit, Kostenklasse, geprüften Ernährungsmerkmalen und Nährwerten.
Der anschließend erneut geladene öffentliche Katalog wird feldweise samt
Zutaten mit der vorbereiteten Fassung verglichen. Alle 88 Bildadressen wurden
erfolgreich geprüft; lokale Asset-Bilder sind im Web-Build enthalten.

Die vollständige Flutter-Testsuite besteht mit 422 erfolgreichen und drei
übersprungenen Tests. Der Web-Build ist erfolgreich. Die neuen Anzeigen und
Speicherregeln sind im App-Code umgesetzt; ein Deployment auf eine externe
App-Hosting-Plattform ist nicht Teil dieses Imports.

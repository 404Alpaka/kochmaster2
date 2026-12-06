# Schnelle Gerichte für den Gerichtetausch

## Umfang vom 05.12.2026

Die öffentliche Bestandsaufnahme ergab 73 veröffentlichte Rezepte, davon 47 mit
höchstens 30 Minuten Zubereitungszeit. `verified_allergens` und `verified_diets`
waren bei allen 73 Rezepten unbekannt. Die älteren Angaben in
[Rezeptdatenpflege](recipe-data-review.md) dokumentieren den damaligen Stand.

`202612050001_quick_swap_catalog.sql` ergänzt 16 eigenständig formulierte
Abendessen für zwei Portionen mit etwa 25 bis 30 Minuten Zubereitungszeit.
Die Zeiten sind redaktionelle Richtwerte; die Rezepte wurden nicht probegekocht.
Es werden keine Fotos anderer Gerichte zugeordnet und keine Preise geschätzt.

| Gemeinsamer Einkauf | Neue Gerichte |
| --- | --- |
| Reis, Brokkoli, Tomaten, Zwiebel, Olivenöl | Reistopf, Reissuppe, Tomatenreis mit gedünstetem Brokkoli |
| Hartweizennudeln ohne Ei, Tomaten, Spinat, Knoblauch, Olivenöl | Pasta aus einem Topf, Pasta mit Ofentomaten, Nudelsuppe, gebratene Nudeln |
| Kartoffeln, Karotten, Zwiebel, Olivenöl | Eintopf, Stampf mit Röstzwiebeln, Gemüsepfanne |
| Kartoffeln, Spinat, Ei, Milch, Olivenöl | Pfanne mit Rührei, Stampf mit gekochtem Ei, Suppe mit Ei |
| Gekochte und abgetropfte Kichererbsen, Reis, Tomaten, Olivenöl | Reistopf, warmer Salat, Reissuppe |

Innerhalb jeder Gruppe stimmen Zutaten-IDs, Mengen und Einheiten überein.
Jeder der 16 Einkäufe erlaubt dadurch mindestens zwei weitere Gerichte für
dieselben Portionen. Gramm, Milliliter und Stück sind ausdrücklich angegeben;
Kichererbsen beziehen sich auf das gekochte Abtropfgewicht. Kochwasser wird in
den Schritten erklärt und erzeugt keinen zusätzlichen Einkaufsartikel.
Alle Zutaten sind über stabile `step_key`-Verweise mit den Kochschritten verbunden;
ihre Mengen skalieren in der Rezeptansicht und im Kochmodus mit den Portionen.

Die 16 Rezepte verwenden vorhandene Zutaten-IDs weiter. Nur für eindeutig
eifreie Hartweizennudeln wird bei Bedarf eine weitere Zutat angelegt. Generische
„Nudeln“ werden nicht still mit dieser genaueren Produktangabe gleichgesetzt.
Eine bereits vorhandene Zutat gleichen Namens wird über ihre bestehende ID genutzt.

## Prüfung der Ernährungsangaben

13 neue Gerichte sind nach ihrer beschriebenen Zusammensetzung vegan und
vegetarisch; die drei Gerichte mit Ei und Milch sind vegetarisch. Für die
eifreien Hartweizennudeln wird Gluten geführt, für die Ei-Gerichte Milch und Eier.
Bei den übrigen neuen Rezepten enthält die beschriebene Zutatenliste keines
der sechs derzeit in der App geführten Allergene. Das ist keine Aussage über
Spuren oder sämtliche möglichen Lebensmittelallergien.

Die Deklarationen beziehen sich auf die ausdrücklich genannten unverfeinerten
Produkte und Zutaten. Die tatsächliche Packungskennzeichnung bleibt maßgeblich;
auch andere als die sechs App-Allergene können relevant sein. Grundlage für
diese Abgrenzung ist die [Allergeninformation des LAVES](https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html).
Die neuen Ei-Gerichte verlangen vollständig gegartes Ei; Reis und Nudeln werden
frisch zubereitet. Zur Prüfung der Zubereitungshinweise wurde die
[BfR-Information zur Lebensmittelhygiene](https://www.bfr.bund.de/fragen-und-antworten/thema/lebensmittelinfektionen-im-privathaushalt-quellen-erkennen-risiken-vermeiden)
herangezogen. Die Rezepttexte sind eigene Formulierungen.

Zusätzlich wurden drei bestehende Einträge anhand ihrer vollständigen Zutaten
und Schritte geprüft: Brokkoli-Reis-Pfanne, Kartoffel-Spinat-Frittata und herzhafte
Gemüsepfannkuchen. Fehlende Ernährungs-/Allergenfelder werden nur ergänzt, wenn
ID, Name, Portionen, Kochzeit, sämtliche Schritte und sämtliche Zutaten samt
Mengen, Einheiten und Zutatennamen noch dem geprüften Stand entsprechen.
Eigene vorhandene Deklarationen bleiben erhalten. Unklare andere Rezepturen,
insbesondere mit unspezifischen Fertigprodukten, bleiben ungeprüft.

## Einspielen und Wiederholung

Die Migration muss im Supabase-Projekt als SQL mit Verwaltungsrechten ausgeführt
werden. Der öffentliche App-Key hat diese Rechte nicht. Vorhandene Rezepte,
private Plan-Snapshots, Bilder und Veröffentlichungsentscheidungen bleiben
erhalten. Bestehende IDs werden übersprungen; auch ein später in die Entwürfe
verschobenes neues Rezept wird durch erneute Ausführung nicht veröffentlicht.
Zutatenzeilen werden nur für in dieser Transaktion neu angelegte Rezepte geschrieben.
Bei einem Namenskonflikt einer geprüften Zutaten-ID wird die Transaktion abgebrochen.

Die erwarteten Prüfzahlen für den unveränderten Ausgangsbestand sind 89
veröffentlichte Rezepte, darunter 16 neue Tauschgerichte und 19 Einträge mit
beiden geprüften Deklarationen. Abweichende oder bearbeitete Rezepte können die
Zahl der ergänzten Bestandsprüfungen reduzieren. Diese Sollwerte ersetzen keine
Live-Prüfung nach dem Einspielen. Die normale App lädt den Katalog anschließend
aus Supabase; der kleine Demo-Katalog bleibt ein eigener Testbestand.

## Wiederholbare Prüfungen

- Autorendaten und Migration abgleichen: `node tool/prepare_quick_swap_catalog.mjs --check`
- SQL mit echten Schema-Migrationen, RLS, Wiederholung, Namenskonflikt und Erhalt eigener Änderungen: `node tool/test_quick_swap_catalog.mjs`
- Portionsskalierung, Zutatenverweise, Tausch ohne zusätzlichen Einkauf und vegane Wochenplanung: `flutter test test/quick_swap_catalog_test.dart`

Autorentexte und Gruppierung stehen in `tool/prepare_quick_swap_catalog.mjs`.
Der geprüfte Ausschnitt des Ausgangsbestands steht in
`supabase/data/quick_swap_review_20261205.json`. Der erzeugte Datenbestand ist
`supabase/data/quick_swap_recipes_20261205.json`; mit dem Generator wird daraus
zusammen mit `tool/quick_swap_catalog.sql` die vollständige Migration erstellt.

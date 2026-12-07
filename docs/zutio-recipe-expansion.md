# Zutio.: 120 zusätzliche Rezepte

Der eigenständig formulierte Rezeptpack enthält 100 herzhafte Abendessen sowie
zusätzlich zehn Desserts und zehn kleine Vorspeisen. Die 88 bestehenden
Katalogeinträge bleiben erhalten. Die neuen Namen wurden gegen den am
07.12.2026 öffentlich gelesenen Katalog geprüft.

| Abendessen | Anzahl |
|---|---:|
| Asiatische Küchen: China, Thailand, Japan, Korea, Vietnam, Indien, Indonesien, Malaysia | 30 |
| Deutschland | 20 |
| Spanien | 10 |
| Italien | 10 |
| Frankreich | 6 |
| Griechenland | 5 |
| Türkei | 5 |
| Mexiko | 5 |
| Levante | 4 |
| Marokko | 2 |
| Portugal, Äthiopien, USA/Louisiana | je 1 |

Jedes Rezept besitzt Basisportionen, Mengen und Einheiten, stabile
Zutatenverknüpfungen in den Schritten, Gesamt- und Arbeitszeit, Kategorien,
Hauptbeilage, Gerichtsart, Hauptzutat, Zubereitungsart, Geschmacksmerkmale,
Kostenklasse sowie geschätzte Kalorien, Eiweiß, Kohlenhydrate und Fett je Portion.
Marinier-, Quell-, Ruhe- und Kühlzeiten sind in der Gesamtzeit enthalten.
Die Anleitungen sind alltagstaugliche eigene Fassungen; Abweichungen wie frischer
Kabeljau statt Stockfisch werden ausdrücklich genannt.

Abendessen sind als `lunch`/`dinner` markiert. Desserts haben ausschließlich
`dessert`, Vorspeisen die Kategorie `starter` und den Mahlzeitentyp `snack`.
Beide erscheinen dadurch nicht als Abendessen im automatischen Wochenplan.
Es werden keine ungeprüften Zutatenanpassungen oder erfundenen Favoritenzahlen
eingetragen.

Ernährungsangaben und die sechs von der App unterstützten Allergengruppen
gelten für die beschriebenen Zutaten. Bei zusammengesetzten Produkten wird die
Zusammensetzung konkret eingegrenzt. Zusätzlich enthaltene Gruppen wie Fisch,
Krebstiere, Sesam, Sellerie, Senf oder Sulfite stehen in Beschreibung und
`source_metadata.additional_allergens`; diese erweitern die bestehenden sechs
Planungsfilter nicht automatisch. Tatsächliche Produkt- und Spurenangaben bleiben
gesondert zu prüfen. Grundlage:
[LAVES zur Allergenkennzeichnung](https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html).
Hinweise zum Durchgaren orientieren sich an den
[BfR-Hinweisen zur Lebensmittelhygiene](https://www.bfr.bund.de/fragen-und-antworten/thema/lebensmittelinfektionen-im-privathaushalt-quellen-erkennen-risiken-vermeiden/).
Die Quellen sind keine Prüfung der einzelnen Rezeptfassungen.

Nährwerte und Kostenklassen sind gerundete Autoren-Schätzungen, keine
Produktanalysen oder aktuellen Ladenpreise. Die Rechenbasis pro Zutat steht in
`supabase/data/zutio_nutrition_basis_20261207.json`; gegarte und abgetropfte Ware
ist entsprechend benannt. Reine Kochwassermengen werden relativ zum Gargut
beschrieben. Die Nährwertanzeige bleibt als Schätzung markiert.

Für jedes neue Rezept wird ein eigenes Bild mit dem eingebauten Imagegen-Werkzeug
erzeugt. Die Bilder sind Serviervorschläge, keine Fotografien getesteter
Kochversuche. Die vorhandene App-Kennzeichnung „KI-generiertes Bild ·
Serviervorschlag“ greift über den Dateinamen. Finale WebP-Dateien liegen unter
`assets/images/recipes/editorial-20261207-zutio-*.webp`. Zuordnung, genaue
Bildprompts, Maße und Prüfsummen stehen in
`supabase/data/zutio_recipe_image_prompts_20261207.json`.

Die Migration fügt ausschließlich neue Katalogzeilen hinzu. Bestehende Zutaten
werden anhand zuvor gelesener, gleichwertiger Bezeichnungen wiederverwendet;
ihre Namen werden nicht umgeschrieben. Ein fremd bearbeiteter Zutatenname oder
ein inzwischen unter anderer ID vorhandener Rezeptname stoppt den gesamten
Import. Wiederholung überspringt vorhandene stabile Rezept-IDs und veröffentlicht
später zurückgezogene oder gelöschte Einträge nicht erneut.

Vor der Anwendung werden alle Bilder unter ihren neuen Dateinamen in den
bestehenden öffentlichen Bucket `km-recipe-images` geladen. Danach kann
`supabase/migrations/202612070006_zutio_recipe_expansion.sql` angewendet werden.
Die App lädt nun den ganzen veröffentlichten Katalog in Seiten zu 100 Rezepten,
mit expliziter Sortierung nach Name und ID. Ein Fehler auf einer Folgeseite
liefert keinen still abgeschnittenen Katalog.

Reproduktion und Prüfungen:

```powershell
python tool/build_zutio_recipe_expansion.py
python tool/prepare_zutio_recipe_images.py
node tool/test_zutio_recipe_expansion.mjs
flutter test test/zutio_catalog_test.dart test/recipe_catalog_pagination_test.dart
```

Die SQL-Prüfung arbeitet in einer isolierten Datenbank mit den echten
Schema-Migrationen. Sie kontrolliert alle 120 Einträge, unveränderte Bestandsdaten
und RPCs, Wiederholung, Erhalt späterer Bearbeitungen sowie vollständiges Rollback
bei Namens- und Zutatenkonflikten. Nach dem Live-Import prüft
`tool/verify_zutio_recipe_expansion.py` einen frisch geladenen öffentlichen
Katalog feldweise einschließlich jeder Zutatenmenge gegen den Rezeptpack.

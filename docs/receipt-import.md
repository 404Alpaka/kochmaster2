# Bon-Import und Barcode-Erfassung

Die Web-App unterstützt digitale PDF-Bons, Bonbilder (JPG/PNG/WebP), Textdateien und eingefügten Bontext. „Kassenbon scannen“ öffnet die Bildaufnahme beziehungsweise Bildauswahl des Browsers. „Bon importieren“ steht in der leeren Vorratsansicht und im Plus-Menü bereit.

PDF.js liest digitale PDFs im Browser. Bildbons und gescannte PDF-Seiten werden lokal mit Tesseract.js erkannt. Das Dokument wird nicht hochgeladen oder gespeichert. Für die Fotoerkennung lädt der Browser einmalig OCR-Programmdateien und deutsche/englische Sprachdaten von jsDelivr/Project Naptha; dafür ist eine Internetverbindung nötig. Maximal 15 MB und 15 PDF-Seiten sind erlaubt.

Die Vorschau übernimmt nur ausgewählte Positionen nach ausdrücklicher Bestätigung. Mengen, Namen, Lagerort und Haltbarkeit sind editierbar. Stückangaben auf Bons zählen gekaufte Packungen, nicht deren unbekannten Inhalt. Ohne Mengenzeile bleibt „1 Packung“ als zu prüfende Angabe. Haltbarkeitsdaten werden nicht erfunden. Bekannte Haushaltsartikel und unspezifische Artikelbezeichnungen sind zunächst abgewählt. Diese Heuristik ersetzt die Prüfung nicht.

Der Parser ist anhand eines mehrseitigen REWE-eBons getestet. Andere Händlerlayouts und unscharfe Bilder können manuelle Korrekturen benötigen. Erstattungen, Rabatte und Pfand sind keine Vorratspositionen. Zahlungs- und Bonusdaten nach der Summenzeile werden ignoriert. Ein gespeicherter Fingerabdruck verhindert den erneuten Import derselben Datei beziehungsweise desselben eingefügten Textes. Neu erzeugte oder veränderte Dateien können einen anderen Fingerabdruck haben.

Nach der Übernahme gelten die vorhandenen Speicherregeln: ohne Konto lokal, angemeldet im Kundenkonto und bei aktivem Haushalt im gemeinsamen Vorrat. Bonfoto und kompletter Bontext werden nicht gespeichert. Konto-Synchronisierungsfehler werden durch die vorhandene Kontoverwaltung angezeigt. Der lokale Duplikatindex gehört zum jeweiligen Kundenkonto; gemeinsame Vorratspositionen enthalten zusätzlich die ursprünglichen Importkennungen.

Die Web-App unterstützt Live-Kamera, Barcode-Foto und manuelle EAN-Eingabe mit Prüfziffernprüfung. Die iPhone-Anbindung erkennt Barcodes aus Kameraaufnahmen oder ausgewählten Bildern. Live-Kamera benötigt Browserberechtigung und HTTPS oder localhost. ZXing erkennt den Barcode lokal, bei fehlender Zuordnung oder Packungsgröße fragt Zutio die Barcodenummer bei Open Food Facts ab. Name und Packungsgröße werden vor dem Speichern im editierbaren Produktformular angezeigt. Unbekannte Produkte können manuell ergänzt werden. Quelle: [Open Food Facts](https://world.openfoodfacts.org/), Daten unter ODbL. Die iPhone-App verwendet für Dateien und Kamera eine eigene native Anbindung: PDFKit liest PDF-Text, Vision erkennt Bilder und EAN-Barcodes, VisionKit stellt den Dokumentenscanner bereit. Die Erkennung läuft auf dem Gerät. Nur die Produktnummer wird bei der Produktsuche übertragen. Andere native Plattformen besitzen bislang keine entsprechende Implementierung.

## Vom Bon zur Rezeptzutat

In der Bonvorschau steht unter dem Produktnamen die zugeordnete Rezeptzutat. Über „Zutat auswählen“ oder „Zuordnung ändern“ lässt sich der Rezeptkatalog durchsuchen. „Ohne Zuordnung übernehmen“ entfernt die Verknüpfung für diese Position und löscht beim bestätigten Import eine zuvor gemerkte Händlerzuordnung. Eine automatische Wörterbuchregel kann beim nächsten Bon wieder greifen.

Mit „Packungsinhalt ergänzen“ gibst du die Menge **pro Packung** an. Bei zwei Packungen zu je 250 g landen 500 g im Vorrat. Eindeutige Gewichte am Ende des Produktnamens werden berücksichtigt. Bei loser Ware hat das gewogene Gesamtgewicht Vorrang. Unbekannte Packungsgrößen decken keinen Bedarf in Gramm oder Millilitern.

Zutio prüft zuerst die persönliche Zuordnung für den Händler. Danach prüft es den freigegebenen Händlerkatalog und vergleicht den Namen und bekannte Schreibweisen mit dem geladenen Rezeptkatalog. Ein eindeutiger Tippfehlervorschlag erfordert eine Bestätigung. Neue Schreibweisen lassen sich in `lib/features/shopping/domain/ingredient_dictionary.dart` ergänzen. Für jeden Eintrag sollten auch ähnliche Produkte getestet werden, die nicht passen dürfen.

Manuelle Korrekturen für ausgewählte Zeilen erkannter Händler werden erst beim Import gespeichert. Das Feld `productMappings` in den persönlichen Einstellungen enthält die Zutaten-ID unter einem Hash aus Händler und normalisierter Produktbezeichnung. EAN-Zuordnungen verwenden einen eigenen Schlüssel. Gäste speichern lokal. Auch bei gemeinsamer Planung bleibt das Wörterbuch privat. Die ausgewählten Vorratsartikel sind im jeweiligen Planungsbereich sichtbar.

Unter „Vorrat → Was kann ich kochen?“ zählt Rinderhack auch für einen allgemeinen Hackfleischbedarf. Bei gemischtem Hack erscheint es gegebenenfalls als Ersatzhinweis. Der fehlende Bedarf bleibt bestehen. Für Schweinehack gilt es nicht als Treffer.

## Kochen aus dem Vorrat

Nach dem Import öffnet „Kochideen“ die Rezeptauswahl. Sie ist auch über „Start → Kochen aus dem Vorrat“ und „Vorrat → Was kann ich kochen?“ erreichbar. Die Übersicht zeigt für die eingestellte Personenzahl, wie viele Gerichte sofort kochbar sind. Abgelaufene Vorräte, ungültige Datumsangaben und unpassende Einheiten decken keinen Bedarf.

Mit „Zutaten bevorzugen“ bleiben Gerichte mit mindestens einer gewählten Zutat sichtbar. „Bald verbrauchen“ berücksichtigt das heutige Datum und die nächsten drei Tage. Die Filterzahlen können sich überschneiden. „Mit Ersatz“ setzt für jede fehlende Zutat einen passenden Ersatzhinweis voraus. Der direkte Kochstart bleibt vollständig gedeckten Gerichten vorbehalten.

„Max. Zukauf“ bezieht sich auf alle ausgewählten Portionen zusammen. Zutio berechnet die fehlenden Mengen in ganzen Packungen mit verfügbaren Preisen des ausgewählten REWE-Markts für heute. Bei aktivem Limit entfallen Gerichte mit unvollständigen Preisen. Der Abgleich ändert den Vorrat erst nach Bestätigung im Kochablauf.

## Gemeinsamer Produktkatalog

Die Migration `supabase/migrations/202612140001_retail_products.sql` nach den bestehenden REWE- und Rezeptmigrationen ausführen. Sie übernimmt eindeutige, geprüfte REWE-Zuordnungen mit passendem Fingerabdruck einmalig als Entwürfe. Produktnamen aus dem Markt können vom Bon abweichen. Rezeptadmins prüfen unter „Profil → Produktkatalog verwalten“ die Bonbezeichnung, Rezeptzutat und optional EAN und Packungsinhalt. „Für alle freigeben“ macht den Eintrag öffentlich. Änderungen erfordern eine erneute Freigabe. Die unterstützten Händler sind REWE, EDEKA, Lidl, Aldi und Kaufland. Der [REWE-Abgleich](rewe-catalog.md#automatischer-import-in-den-bonkatalog) ergänzt nach der zweiten Migration neue Entwürfe aus Marktimporten. Für die anderen Händler gibt es keinen automatischen Sortimentsimport.

Die App lädt freigegebene Datensätze ohne Übermittlung von Bontexten und verwendet bei Ausfällen bis zu sieben Tage alte lokale Kopien. Damit können zurückgezogene Zuordnungen offline noch vorübergehend erscheinen. Persönliche Korrekturen bleiben privat. Bei widersprüchlichen EAN-Einträgen entfällt die automatische Zuordnung aus dem Katalog. Bei unbekannten Namen vergleicht Zutio lokal Gruppen von drei Zeichen mit bekannten Produkt- und Zutatennamen. Ähnlichkeitstreffer müssen bestätigt werden.

Gewogene Mengen und eindeutige Größen auf dem Bon haben Vorrang vor dem Katalog. Die Katalogmenge lässt sich in der Bonvorschau auf die ursprüngliche Packungsanzahl zurücksetzen.

## Entwicklung und Tests

- `supabase/tests/retail_products.sql` prüft Zugriffsrechte, Freigaben, EAN-Prüfziffern und doppelte Bezeichnungen in einer zurückgerollten Transaktion.

- `flutter test test/ingredient_dictionary_test.dart test/receipt_link_flow_test.dart` prüft Erkennung, Mengen, Rezeptabgleich und Händlergrenzen nach dem Neustart.

- `flutter test test/receipt_parser_test.dart test/receipt_import_test.dart test/pantry_layout_test.dart`
- `node tool/test_receipt_tools.mjs /pfad/zum/bon.pdf` prüft die PDF-Auswertung in einem isolierten Chrome. Playwright und Chrome müssen verfügbar sein. Mit weiteren Bildpfaden werden Barcode und OCR getestet. `PLAYWRIGHT_MODULE` kann auf ein vorhandenes Playwright-Modul zeigen.
- `REWE_TEST_TEXT` kann auf eine lokal extrahierte Textdatei für den optionalen Test des REWE-Bons gesetzt werden. Echte Kundenbelege gehören nicht in Repository-Fixtures.
- Nach `flutter build web --dart-define=USE_DEMO=true --no-wasm-dry-run` prüft `node tool/test_receipt_app.mjs /pfad/zum/bon.pdf` die gesamte UI bis zur lokalen Speicherung und dem erneuten Laden.

Bibliotheken und Lizenzen liegen unter `web/vendor/receipts/`. Bilder für Erkennungstests lassen sich mit `tool/make_receipt_test_images.py` erzeugen (Pillow, unter Windows).


## iPhone-Build nach der nativen Ergänzung

Die Änderung betrifft Swift und die iOS-Projektregistrierung. Hot Reload, Hot Restart oder das bloße Aktualisieren der Web-App reichen nicht. Auf einem Mac muss der aktuelle Projektstand mit Xcode/Flutter neu gebaut und auf dem iPhone installiert werden, beispielsweise mit `flutter pub get` und anschließend `flutter run -d <iphone-id>`. Für TestFlight ist ein neuer signierter Build erforderlich.

Die neue Datei `ios/Runner/ReceiptNativeReader.swift` ist im Runner-Target und im AppDelegate registriert. Die iOS-Berechtigungstexte umfassen Bons, Barcodes und Rezeptbilder. Ein abgebrochener Dateidialog speichert nichts; nach erkannter Datei folgt weiterhin die bestehende Produktvorschau. Importkopien aus dem App-Sandbox-Inbox-/tmp-Verzeichnis werden nach dem Lesen entfernt. Externe Originaldateien werden nicht gelöscht.

Flutter-Brückentests: `flutter test test/receipt_reader_native_test.dart test/receipt_import_test.dart`. Native Tests liegen im Xcode-Target `RunnerTests` und prüfen die Zeilenzuordnung, PDF-Auswertung und Dateifingerabdrücke. Der native iOS-Build und die Apple-Framework-Tests benötigen macOS/Xcode; sie können auf Windows nicht ausgeführt werden.

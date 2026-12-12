# Zutio.

Flutter-Befehle werden im Repository-Hauptverzeichnis mit pubspec.yaml ausgeführt.
Ein zusätzlicher Checkout im Unterordner kochmaster ist nicht erforderlich.


Der [REWE-Produktkatalog](docs/rewe-catalog.md) ergänzt eine freie Filialauswahl,
begrenzte Hintergrundimporte, getrennte Normal- und Angebotspreise mit Verlauf,
bestätigte Zutatenzuordnungen und eine Planung anhand gemeinsamer Packungskosten.
Serveraktivierung und Grenzen der Datenquellen sind dort beschrieben.

Der App-Name wird für die Flutter-Oberfläche zentral in
`lib/core/config/app_config.dart` festgelegt. Die Plattform-Anzeigenamen stehen
zusätzlich in den jeweiligen Manifesten. Paket-, Anmelde- und Speicherkennungen
bleiben für bestehende Installationen kompatibel.

Der [Funktionsausbau](docs/next-functions.md) ergänzt Bonbudget, Wochenvorlagen,
Web-Push-Vorbereitung, Offline-Bearbeitung, Rezeptprüfung und mobile Anmeldelinks.
Server-Aktivierung und ausstehende Geräteprüfungen sind dort beschrieben.

Flutter-Web-App mit Rezepten aus dem Supabase-Katalog.

Die Startseite zeigt vorbereitete Portionen, offene Einkaufsartikel und Vorräte
mit nahem Datum. Eine passende Kochidee berücksichtigt vorhandene Mengen,
Haltbarkeit und Essenspräferenzen; ein laufender Kochvorgang oder das heutige
geplante Gericht hat Vorrang. Die Startseite verwendet dieselben Theme-Farben wie
die übrigen Seiten, auch im Dunkelmodus. Ohne passenden Vorrat zeigt sie eine
Kochinspiration mit größerem Rezeptbild, „Andere Idee“ und einer Merken-Funktion.
Beim Ideenwechsel gelten weiterhin die eingestellten Essenspräferenzen.
Plan und Rezepte bleiben über die untere Navigation erreichbar.
Neue Nutzer wählen beim Erstellen eines Plans Personen und einzelne Abendessen ab heute;
Kochzeit und Budget sind optional. Gastpläne, Entwürfe und Einkaufsstatus bleiben
auf dem Gerät gespeichert. Nach der Anmeldung kann ein lokaler Plan zuerst als
Entwurf geprüft werden, bevor er einen gespeicherten Kontoplan ersetzt.

Fehlen im Wochenvorschlag Gerichte wegen der 30-Tage-Pause, lässt sich die Pause
direkt im Vorschlag oder in der manuellen Auswahl für diesen Entwurf aufheben.
Feste Ausschlüsse und Kochzeiten gelten weiterhin. Geänderte Präferenzen werden
direkt auf einen neuen Vorschlag angewendet; fehlende künftige Marktangebote
verhindern keine normale Rezeptplanung.

Die untere Navigation enthält Start, Rezepte, Plan, Vorrat und Einkauf. In den
Rezeptdetails stehen Portionen, Zutaten und Zubereitung im Vordergrund. Die
Einkaufsliste gruppiert Artikel nach Einkaufsbereich; der zuschaltbare
Vorratsabgleich zeigt die noch zu kaufende Menge. Bewusst hinzugefügte Artikel
werden dabei nicht ein zweites Mal um vorhandene Vorräte gekürzt.

Wiederkehrende Wochenartikel, Packungsgrößen und bestätigte Einkaufsübernahme
ergänzen die Einkaufsliste. Haltbarkeitshinweise, Rezept-Linkimport und gemeinsame
Rezeptwünsche sind im Projekt eingebaut. Einrichtung und Grenzen einschließlich
der neuen Supabase-Migration und Edge Function: [Alltagserweiterungen](docs/everyday-features.md).
Gäste und mehrgängige Menüs sind über [Gäste & Menüs](docs/guest-menus.md) planbar.

Auf der Startseite öffnet das Chat-Symbol in der Kopfzeile den lokalen
[Koch-Assistenten](docs/cooking-assistant.md): Zutaten und Wünsche im Gespräch
eingrenzen, passende Rezepte finden und neue Ideen als Entwurf prüfen.

16 schnelle [Tauschgerichte](docs/quick-swap-catalog.md) teilen sich Zutaten und
Einkaufsmengen in fünf Gruppen. Die zugehörige Katalogmigration ergänzt außerdem
gezielt geprüfte Ernährungsangaben und erhält bestehende Rezepte und Wochenpläne.

```powershell
flutter pub get
flutter run -d chrome
```

Der normale Start lädt veröffentlichte Rezepte einschließlich Zutaten und
Zubereitung aus dem konfigurierten Supabase-Projekt. Suche, Rezeptdetails,
Portionswahl, Wochenplan und Einkaufsliste verwenden diese Daten.
Mit Konto werden Wochenplan und abgehakte Einkaufspositionen je Kalenderwoche in Supabase gespeichert. Rezepte sind ohne Anmeldung sichtbar.

Der öffentliche Publishable-Key in `lib/core/config/app_config.dart` erlaubt
ausschließlich die durch die Datenbankrichtlinien freigegebenen Zugriffe.
Ein anderes Projekt lässt sich mit `--dart-define-from-file=config/supabase.local.json`
konfigurieren. Secret- oder service_role-Keys gehören niemals in die App.

Offline-Demo ausdrücklich starten:

```powershell
flutter run -d chrome --dart-define=USE_DEMO=true
```

Prüfung und Web-Build:

```powershell
flutter analyze
flutter test
flutter test test/supabase_live_test.dart --dart-define=RUN_LIVE_TESTS=true
flutter build web --no-wasm-dry-run --no-web-resources-cdn
node tool/prepare_offline_web.mjs
```

Der Live-Test benötigt Netzwerk und liest nur den öffentlichen Katalog.
Die Standardtests greifen nicht auf die Datenbank zu.
Weitere Planung: [Architektur](docs/architecture.md), [Datenbank](docs/database.md).

Konten: Registrierung mit E-Mail-Bestätigung, Anmeldung, Abmeldung und Passwort-Reset.
Die Registrierung erfasst Vor- und Nachnamen; eine Kundennummer wird serverseitig
erzeugt. Dafür zusätzlich `202611180002_customer_profiles.sql` anwenden.
Die Web-Sitzung wird beim Neustart wiederhergestellt.
Android und iOS speichern Sitzungen im geschützten Gerätespeicher; Gerätetests
stehen noch aus. Android benötigt mindestens API 24.
Details und Testumfang: [docs/accounts.md](docs/accounts.md).


Kontoweite persönliche Daten und echte Haushalte: [docs/households.md](docs/households.md).
Bei neuer Einrichtung alle Migrationen gemäß [Datenbankeinrichtung](docs/database.md)
anwenden. Die App führt Migrationen nicht automatisch aus.
Haushalte teilen Plan, Einkauf und Vorrat; persönliche Favoriten und Regeln bleiben privat.
Gemeinsame Änderungen werden [automatisch abgeglichen](docs/household-live.md).
Alle Mitglieder erhalten bei bearbeiteten Wochenrezepten oder verwendeten
Katalogrezepten eine eigene Meldung. Die neue Migration ist dafür erforderlich.

Datenexport und getrennte Löschaktionen: [Datenverwaltung](docs/data-management.md).
Weitere Überarbeitungsthemen einschließlich wiederkehrender wöchentlicher
Einkäufe: [Aufgabenliste](docs/overhaul-roadmap.md).

Rezepte, geladene Wochenpläne und Vorrat sind nach dem ersten Laden offline
verfügbar. Einkaufshäkchen werden lokal gesichert und später mit dem Cloudstand
abgeglichen. Gastdaten und Einstellungen bleiben auch auf Mobilgeräten dauerhaft
erhalten. Umfang und Grenzen: [Offline-Nutzung](docs/offline.md).

Gäste & Menüs: private und gemeinsame Haushaltsanlässe mit Gästen, drei optionalen
Gängen, Alternativen für einzelne Gäste und passender Einkaufsliste. Menüs lassen
sich kopieren und als persönliche Vorlagen speichern. Aufgaben, Menüreste und
Kosten pro Person ergänzen die Planung. Mit Konto gespeichert, ohne Anmeldung
lokal; gemeinsame Menüs benötigen die neue Datenbankmigration. Umfang und Prüfungen:
[Menüplanung](docs/guest-menus.md).

Menüs enthalten einen Kochzeitplan mit ausdrücklich bestätigten Vorbereitungs-,
Gar- und Ruhezeiten, Küchenüberschneidungen und mehreren lokal gespeicherten
Timern. Fehlende Zeiten werden angezeigt; Startzeiten werden nicht geschätzt.

REWE- und EDEKA-Angebote: Marktauswahl, Angebotsübersicht und Produktauswahl mit
ganzen Packungskosten im Einkauf. Die Livequellen benötigen serverseitige
Anbieterzugänge. Einrichtung und Grenzen: [Marktangebote](docs/market-offers.md).
Bei der Planerstellung kann die Option „Nach REWE-Angeboten planen“ passende
Gerichte für eine gewählte Filiale und einen Einkaufstag bevorzugen. Der
Vorschlag zeigt gemeinsame Packungen und bekannte Teilkosten; fehlende Preise
bleiben offen.

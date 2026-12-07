# Regelbasierter Wochenplaner

Erweiterung vom 07.12.2026: [persönliche Essensprofile, Tagesanwesenheit,
Rezeptanpassungen und Abendessen-Zuordnung](household-food-preferences.md).
Gemeinsam geteilte Geschmacksprofile ergänzen die nachfolgend beschriebenen
festen Regeln; private Bewertungen und Notizen bleiben weiterhin persönlich.

Zunächst werden Allergien, Ernährungsregeln, persönliche Ausschlüsse,
Ein-Stern-Bewertungen, Tageszeitlimits und eine Pause von 30 Kalendertagen
geprüft. Erst danach vergleicht eine Beam Search mit Breite 50 mögliche Wochen.
Ein hoher Geschmackspunktwert kann einen Ausschluss nicht aufheben.

## Verlauf und Auswahl

Gekochte Gerichte und bestätigte Planpositionen vor und nach dem Zieldatum
sperren. „Nicht gekocht“ hebt nur die jeweilige Planposition auf. Reale
Kochprotokolle bleiben gültig, auch nach Entfernen eines geplanten Gerichts.
Ein unbestätigter, ersetzbarer Entwurf sperrt nicht gegen sich selbst.
Benachbarte Cloudwochen werden vor der Erzeugung geladen; Ladefehler brechen ab.

„Passt“ fixiert Gerichte und Portionen beim Erzeugen einer neuen Kombination.
Ein gespeicherter Startwert entscheidet reproduzierbare Gleichstände. Eigene
Einplanungen können Wiederholungs- und Abwechslungsregeln umgehen; erkannte
Ernährungskonflikte oder unbekannte Eignung werden vorher angezeigt.
Eine ausdrückliche Wiederholungsfreigabe gilt nur für den aktuellen Entwurf.

## Bewertung und Lernen

Die Ausgangsgewichte sind Geschmack 50 %, Tagespassung 20 %, Vorräte 15 %,
Budget 10 % und Entdecken 5 %. Ohne nutzbare Vorratsdaten oder Budgetvorgabe
werden die verbleibenden Gewichte normalisiert. Die Wochenbewertung ergänzt
Abzüge für wiederholte Hauptbeilagen, Gerichtsarten und Hauptzutaten sowie
einen begrenzten Bonus für gemeinsame Zutaten. Fehlende Planungsmerkmale
bleiben unbekannt und werden im Vorschlag kenntlich gemacht.

Sterne und private Notizen stehen in den Rezeptdetails. Ein Stern sperrt,
zwei werten ab, drei sind neutral, vier und fünf bevorzugen. Favoriten erhalten
einen kleinen Bonus. Merkmalslernen erfordert mindestens drei unabhängige
bewertete oder ausdrücklich abgelehnte Rezepte und bleibt auf zehn
Geschmackspunkte begrenzt. Automatische Übernahme und Notizen liefern kein
Geschmackssignal. Eigene Auswahlen liefern einen kleinen zusätzlichen Bonus.

Austauschgründe unterscheiden Zurückstellen nur für diesen Entwurf, Aufwand
und Rezeptabneigung. Sie wirken erst beim Übernehmen des Austauschs. Zeitlimits
lassen sich für jeden Tag ausdrücklich ändern. Der Zielwert für Entdeckungen
beträgt zwei bisher nicht als gekocht erfasste Rezepte; Abweichungen werden
angezeigt. Ein neues Rezept kann trotzdem zu vertrauten Geschmacksmerkmalen passen.

## Vorräte und Budget

Unter „Vorräte & Budgetpassung“ kann die Vorratsnutzung aktiviert und eine grobe
Kostenklasse gewählt werden. Vorräte benötigen entweder eine ausdrücklich
zugeordnete Zutaten-ID oder einen eindeutigen exakten Namen aus dem Katalog.
Die Zuordnung lässt sich beim Bearbeiten eines Vorrats ergänzen. Es gibt keine
ungefähre Namens- oder Produktidentifikation.

Der Planer skaliert Rezeptmengen mit den tatsächlich geplanten Portionen und
verteilt Bestände chronologisch. Ein Vorrat wird innerhalb eines Vorschlags
höchstens einmal verbraucht. Früh ablaufende Chargen werden zuerst zugeordnet;
Chargen mit Datum vor dem Essenstag tragen nicht zum Vorratsbonus bei.
Umgerechnet werden kg/g, l/ml und Stück. Unbekannte Mengen und Einheiten
wie „Dose“ erzeugen keine erfundene Deckung. Die Planung verändert keine Bestände.

In den Rezeptdetails lassen sich eigene Kosten pro Portion hinterlegen.
Diese werden mit den geplanten Portionen skaliert und gegen das Planbudget
bewertet. Grobe Kostenklassen beeinflussen die Auswahl, wenn eine entsprechende
Vorgabe besteht. Fehlende Kosten bleiben neutral; ein unvollständig prüfbares
Budget und eine bereits erkennbare Überschreitung werden ausdrücklich angezeigt.
Die Beträge sind eigene Schätzungen, keine Live-Preise, Packungskosten oder
Ausgabenprognosen. Vorräte werden nicht rechnerisch vom geschätzten Preis abgezogen.

## Haushalte und Datenschutz

Unter „Mitessende & feste Regeln“ werden aktive Mitglieder und zusätzliche
Personen mit ihren ausdrücklich bestätigten Ernährungsregeln erfasst.
Nicht mitessende Personen lassen sich abwählen. Bei aktiven Personen mit
unbestätigten Angaben entstehen keine automatischen Freigaben. Alle festen
Regeln werden für die jeweils zugeteilte Portion geprüft. Ausdrücklich geteilte
Abneigungen und Lieblingszutaten ergänzen die Planung; Sterne, Favoriten und
private Notizen bleiben beim persönlichen Profil des Planenden.

Vor einem neuen Haushaltsvorschlag werden die aktuelle Mitgliederliste und der
geteilte Regelstand geladen. Private Profile anderer Konten werden nicht gelesen
oder automatisch geteilt. Gemeinsame Deklarationen, Vorräte, Kostenangaben und
Budgetwünsche sind ausdrücklich geteilte Haushaltsdaten. Zuschauer können diese
Angaben ansehen und nur ihr eigenes Essensprofil bearbeiten. Die Speicherung verwendet die vorhandene
Versionsprüfung. Alte Clients können die neuen Deklarationen nicht versehentlich
beim Speichern eines älteren Dokuments entfernen.

## Datenbank und Betrieb

Diese Migrationen müssen in der Reihenfolge ihrer Namen angewandt werden:

- `supabase/migrations/202611190005_weekly_planner.sql`: Rezeptmerkmale und Admin-Speicherfunktion.
- `supabase/migrations/202611190006_planner_household_resources.sql`: gemeinsame Deklarationen und Ressourcenoptionen samt Validierung und Schutz vor dem Überschreiben durch ältere Clients.

Bestehende Rezepte erhalten keine ungeprüften Merkmale automatisch. Die Angaben
können im Rezepteditor gepflegt werden. Ohne Migration 006 nennt die Anwendung
beim Speichern gemeinsamer Planerregeln die fehlende Migration.

Der Nutzer hat beide Migrationen im Supabase SQL Editor angewandt. Die öffentliche
API-Prüfung bestätigt die neuen Rezeptspalten sowie die anonymen Zugriffssperren.
Die Haushalts-Speicherfunktion ist anonym gesperrt; ihr authentifiziertes Verhalten
wurde lokal mit PGlite geprüft, nicht über das persönliche Live-Konto verändert.

Die bereits vorhandene PGlite-Testumgebung unter `build/sql-validation` wurde für
`tool/test_weekly_planner_schema.mjs` verwendet. Dabei bestehen die neuen SQL-Tests
und die bisherigen Haushaltsprüfungen einschließlich Versionskonflikten,
Eingabevalidierung, privaten Datengrenzen und Kompatibilität älterer Clients.

## Prüfungen und Grenzen

Dart-Tests prüfen Kalendergrenzen, zukünftige Sperren, übersprungene Termine,
harte Ausschlüsse, Teilpläne, Abwechslung, Reproduzierbarkeit, Fixierungen,
Merkmalslernen, Mengenverbrauch, Einheiten, Haltbarkeit, Kostenschätzungen,
Mitgliederregeln, Datenschutz und die zugehörigen Oberflächen und Speicherwege.
`supabase/tests/planner_household_resources.sql` ergänzt eine SQL-Prüfung für
Deklarationen, ungültige Eingaben, alte Clients und Versionskonflikte.

Nicht angeschlossen sind Live-Produktpreise, Packungsoptimierung und automatische
Allergendatenprüfung. Diese Daten werden nicht geschätzt. Für Gerichte mit festen
Ausschlüssen bleiben verlässlich geprüfte Rezeptangaben notwendig.

Abschließende lokale Validierung: 122 Flutter-Tests bestanden, ein optionaler Live-Test übersprungen. Gezielte Analyse der erweiterten Planer-, Haushalts- und Editor-Dateien ohne Befund. Web-Build mit --no-pub --no-wasm-dry-run erfolgreich. SQL-Prüfungen wurden anschließend mit der vorhandenen lokalen PGlite-Umgebung erfolgreich nachgeholt.


## Lokaler Test nach Anwendung der Migrationen

Die aktuelle App läuft für den Nutzertest unter `http://localhost:62926`.
Im Browser wurden der vorhandene Wochenplan, dessen Bearbeitungsansicht und der
neue Vorrats-/Budgetdialog geprüft. Dialog und Bearbeitung wurden abgebrochen;
der gespeicherte Plan wurde nicht verändert. Ein persönlicher Live-Schreibtest
für gemeinsame Regeln steht noch aus.

Die öffentliche Katalogprüfung ergab 23 veröffentlichte Rezepte. Bei allen fehlen
noch Hauptbeilage, Gerichtsart, Hauptzutat, aktive Arbeitszeit, Kostenklasse und
geprüfte Allergen- und Ernährungsangaben. Migrationen ergänzen das Schema, keine
inhaltlichen Freigaben. Für abwechslungsreiche und eingeschränkte Vorschläge
müssen die Rezeptdaten im Admin-Editor gepflegt werden. Allergene und Ernährungs-
freigaben dürfen dabei nur nach tatsächlicher Prüfung gesetzt werden.

Wiederholbare Prüfungen:

```powershell
./tool/check_supabase_schema.ps1
./tool/audit_weekly_planner.ps1
& 'C:/Users/klaeh/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node.exe' tool/test_weekly_planner_schema.mjs
```

`check_supabase_schema.ps1` bestätigt die veröffentlichten Felder und anonymen
Zugriffssperren. `audit_weekly_planner.ps1` liest nur öffentliche Rezeptmetadaten
und zeigt die Anzahl gepflegter Angaben. Die SQL-Prüfung arbeitet ausschließlich
in einer eigenen lokalen Testdatenbank und schreibt keine Produktionsdaten.

Der explizite Flutter-Live-Test gegen den öffentlichen Katalog bestand ebenfalls: flutter test test/supabase_live_test.dart --no-pub --dart-define=RUN_LIVE_TESTS=true. Er prüfte 23 geladene Rezepte mit Zutaten und Zubereitung.


## Mahlzeitenumfang

Aktuell werden Abendessen entdeckt und geplant. Rezepte mit der Kategorie
`breakfast` sowie eindeutig benannte Frühstücksgerichte wie Porridge,
Overnight Oats und Müsli erscheinen nicht in Entdecken, Sammlung, Tagesempfehlungen
oder der automatischen Planung. Der Namensabgleich erfasst nur Rezeptnamen,
keine Zutaten: Ein herzhaftes Gericht mit Haferflocken bleibt verfügbar.
Admin-Katalog und gespeicherte Planpositionen bleiben als Daten erhalten.
Frühstück und Mittag sind als spätere eigenständige Planungsbereiche in der
Architektur-To-do-Liste aufgenommen.


## Nachgepflegte Rezeptmerkmale

Die anschließende Datenpflege wurde direkt in Supabase angewandt: 20 Rezepte
mit Hauptbeilage, Gerichtsart und Zubereitungsart, 18 mit dominanter Hauptzutat.
Drei unvollständige bzw. widersprüchliche Einträge bleiben unverändert offen.
Allergen- und Ernährungsfreigaben, aktive Arbeitszeiten und Kostenangaben wurden
nicht geraten. Einzelheiten und Prüfnachweise: [Rezeptdatenpflege](recipe-data-review.md).
Die frühere Zählung ohne Planungsmerkmale beschreibt den Stand vor dieser Pflege.

## Einkaufsliste und Wiederverwendung

Die Einkaufsliste lässt sich mit Mengen, Häkchenstatus und Kalenderwoche in die Zwischenablage kopieren. Der Vorratsabgleich zählt nur vergleichbare Mengen und eindeutig zugeordnete Zutaten. Bereits abgelaufene Bestände und unbekannte Packungsinhalte erzeugen keine Deckung. Die Anzeige beschreibt den heutigen Bestand; Haltbarkeit vor Verwendung prüfen. Sie zieht keine Mengen automatisch ab und verändert den Vorrat nicht.

„Vorwoche als Entwurf verwenden“ übernimmt Gerichte und Portionen in die ausgewählte Woche. Reservierte Restportionen, Kochstatus und Einkaufsstatus der Vorwoche werden nicht kopiert. Abbrechen ändert keinen gespeicherten Plan. Erst „Wochenplan bestätigen“ speichert den Entwurf; dabei gelten die aktuellen festen Regeln. Wiederholungen werden nach ausdrücklicher Bestätigung nur für diesen Entwurf erlaubt.

„Warum diese Gerichte?“ steht aufklappbar oben im Vorschlag. Automatische Vorschläge und selbst gewählte bzw. übernommene Pläne werden unterschiedlich erklärt.

## Restportionen über Kalenderwochen hinweg

Vorbereitete Mahlzeiten werden beim erneuten Einplanen im aktiven privaten
Bereich beziehungsweise Haushalt reserviert. Auch eine andere Zielwoche wird
aus diesem Bereich geladen und mit ihrer geladenen Revision gespeichert. Der
private Wochenplan wird bei einer Haushaltsreservierung nicht verwendet.

Vorhandene Gerichte in der Zielwoche werden erst nach Bestätigung ersetzt.
Andere Planplätze bleiben erhalten. Einkaufshäkchen werden anhand des
Zutatenbedarfs des geänderten Plans übernommen.
Abbrechen sowie Lade- oder Planspeicherfehler verändern weder den sichtbaren
Ausgangsplan noch die Reservierungen. Ein erneuter Versuch lädt die Zielwoche
frisch; bei einer verlorenen Serverantwort wird der unklare Speicherstand benannt.
Während der Reservierung sind Navigation und Bereichswechsel gesperrt.

Die Portionenzahl im Vorrat sinkt weiterhin erst beim Markieren als gegessen.
Zutaten vorbereiteter Mahlzeiten erzeugen keinen erneuten Einkaufsbedarf.
Plan und Vorratsdokument werden weiterhin getrennt gespeichert; gemeinsame
Transaktionen sind ein eigener Überarbeitungspunkt.

Regressionstests: `flutter test test/prepared_meal_planning_test.dart`.
Diese Korrektur benötigt keine zusätzliche Datenbankmigration.

## Einheitliche Mengen und Einkaufshäkchen

Einkauf, Vorratsabgleich, Planbewertung und Kochverbrauch verwenden gemeinsame
Mengenfunktionen. Kilogramm und Gramm werden in Gramm, Liter und Milliliter in
Milliliter umgerechnet. Stück-Aliasse wie `Stk.` und `Stueck` werden als `Stück`
geführt. Gleiche Zutaten werden je vergleichbarer Einheit über alle Planplätze
und zusätzliche Einkaufspositionen summiert. Mehrere Zutatenzeilen eines Rezepts
zählen beim Vorratsabgleich als gemeinsamer Bedarf.

Ein Einkaufshäkchen bleibt bei unverändertem Gesamtbedarf bestehen, auch wenn
ein anderes Gericht geändert oder `0,5 kg` durch `500 g` ersetzt wird. Höhere,
niedrigere oder entfernte Bedarfsmengen werden wieder offen. Zusätzliche
Einkaufspositionen werden ebenfalls berücksichtigt. Bereits gelistete Fehlmengen
werden nicht mehrfach hinzugefügt; beim Ergänzen zählt nur der noch fehlende Rest.

Vorhandene Häkchen werden beim Laden ohne Cloud-Schreibzugriff vereinheitlicht.
Häkchen für zusammengefasste Basiseinheiten bleiben maßgeblich. Alte Häkchen für
einzelne ursprüngliche Einheiten werden bei gemischten Einheiten nur übernommen,
wenn alle beteiligten ursprünglichen Positionen abgehakt waren. Ein allein
abgehaktes Kilogramm markiert dadurch keine zusätzlich offenen Gramm als gekauft.

Vorräte mit unbekanntem Packungsinhalt werden nicht in Gramm oder Milliliter
umgedeutet. Gewicht und Volumen bleiben getrennt; eine Dichte wird nicht
angenommen. Der Kochmodus zeigt umgerechnete Verbrauchsmengen zur Bestätigung
und schreibt den Restbestand in derselben Basiseinheit zurück. Eindeutige
Zutaten-IDs haben dabei Vorrang vor abweichenden Produktnamen.

Prüfung: `flutter test test/quantity_consistency_test.dart test/quantity_flow_test.dart`.
Eine zusätzliche Datenbankmigration ist nicht nötig.

## Zutaten ersetzen und mit dem Einkauf tauschen

„Zutat sinnvoll ersetzen“ in der Rezeptansicht und „Zutat ersetzen“ am geplanten
Gericht zeigen eine kleine, regelbasierte Auswahl kulinarisch vergleichbarer
Alternativen, skalierte Mengen, den freien Bestand und Zubereitungshinweise.
Aktuell abgedeckt sind Pastaformen, Brokkoli/Blumenkohl, Zucchini/Aubergine,
Spinat/Mangold, Zwiebel- und Paprikavarianten, Champignons sowie Speiseöle. Ungeeignete
Back- und Rohkostanwendungen werden ausgeschlossen. Ernährungsregeln und
Haushaltsvorgaben gelten auch nach dem Tausch; unbekannte Allergenangaben bleiben
unbekannt. Bei Pasta werden mögliche Eier und Gluten konservativ berücksichtigt.
Zutatenverweise in Kochschritten bleiben erhalten, freie Zutatennamen werden
ersetzt und der Zubereitungshinweis wird am angepassten Rezept gespeichert.
Der Katalog bleibt unverändert. Ein Zutatentausch am geplanten Gericht passt
dessen Einkaufsbedarf an; die Rezeptansicht kann anschließend eingeplant werden.

„Gericht tauschen“ im Wochenplan bietet ausschließlich Rezepte an,
deren vollständige Mengen für die geplanten Portionen durch eingekaufte Zutaten
und gültige Vorräte gedeckt sind. Falls nötig, werden passende Zutatenalternativen
offen angezeigt. Für übrige ungekochte Wochengerichte und Menüs benötigte Mengen
werden vorher reserviert. Abgehakte, noch nicht in den Vorrat übertragene Käufe
zählen genau einmal. Bereits verbrauchte Käufe, abgelaufene Vorräte, mehrdeutige
Zutatennamen und unbekannte Packungsinhalte begründen keine Verfügbarkeit.
Explizite Löffel- und Gewürzmengen zählen nur in derselben Einheit; es wird
weder ein Packungsinhalt noch eine Umrechnung von Löffeln in Milliliter angenommen.

Beim Gerichtetausch wird der vorherige Einkaufsbedarf als `shopping_snapshot`
am Planplatz in den bestehenden JSON-Daten gespeichert. Einkaufsmengen und
Häkchen bleiben dadurch auch bei wiederholtem Tausch und nach einem Neustart
erhalten. Kochen und Reservierungen verwenden die tatsächlichen Zutaten des
Ersatzrezepts. Eine ausdrücklich geänderte Portionszahl oder ein separater
Zutatentausch berechnet den Bedarf wieder aus dem angepassten Rezept.
Vor dem Speichern werden Bestand, Vorgaben und Planplatz erneut geprüft;
Abbrechen oder ein Speicherfehler ändern den bisherigen Plan nicht.

Prüfung: `flutter test test/meal_adaptation_test.dart test/meal_adaptation_flow_test.dart`.
Diese Erweiterung benötigt keine Datenbankmigration.

## Kompakte Wochenansicht

Die Planseite zeigt eine Datumsnavigation mit auswählbaren Wochentagen und
genau eine große Karte für das ausgewählte Gericht. „Jetzt kochen“ ist die
Hauptaktion; „Gericht tauschen“ verwendet den bestehenden Einkauf. Die übrigen
geplanten Tage erscheinen als kompakte Zeilen. Eine Auswahl bringt die große
Gerichtskarte wieder in den sichtbaren Bereich. Der Einkaufszugang steht einmal
fest über der unteren Navigation.

„Gericht anpassen“ öffnet ein Menü mit Portionen, Zutatenersatz, Mitkochen für
morgen und Planung pro Person. Änderungen werden über die bestehenden
Speicherwege gesichert; Speicherfehler bleiben sichtbar. Das Entfernen eines
Gerichts benötigt eine Bestätigung. Das Stiftsymbol neben „Deine Woche“ öffnet
weiterhin den vollständigen Wochenentwurf. Bei einer leeren Woche bleiben
Planerstellung, Vorwochenübernahme, Rezeptideen und Gäste & Menüs erreichbar.

Layout- und Bedienprüfung: `flutter test test/week_overview_test.dart`.
Vorschauen: `flutter test --dart-define=CAPTURE_UX=true test/ux_visual_test.dart`.

## Rezeptdetails und Kochen

Die Rezeptansicht bündelt Zeit, Zutatenzahl und Portionswahl. Favorisieren ist
über das Herz erreichbar; „Jetzt kochen“ und „Einplanen“ stehen jeweils einmal
fest über der Navigation. Bei schmalen Displays oder großer Schrift stehen die
beiden Aktionen untereinander. Notizen, Bewertung und weitere Aktionen bleiben
aufklappbar.

Im Kochmodus steht die aktuelle Anweisung im Vordergrund. Zutatenverweise und
vollständige Zutatennamen ordnen passende, skalierte Gesamtmengen dem Schritt zu.
Die Anzeige verteilt Mengen nicht automatisch auf mehrere Verwendungen derselben
Zutat. Bei unklaren Formulierungen hilft die aufklappbare vollständige Zutatenliste.
Frei geschriebene Mengen im Rezepttext behalten ihre ursprüngliche Bedeutung.

Ein Timer erscheint als Vorschlag bei einer einzelnen Zeitangabe im Schritt;
bei Zeitspannen wird der obere Wert verwendet. Bei mehreren Zeitangaben oder
ohne Zeitangabe wird ein Timer ausdrücklich hinzugefügt. Seine Dauer muss wie
bisher geprüft werden. Laufende und pausierte Timer bleiben beim Schrittwechsel
erhalten. Gestartete Timer stehen zusätzlich fest über den Kochaktionen und
führen beim Antippen zum zugehörigen Schritt; weitere Timer erscheinen auch
kompakt im Schrittinhalt.
„Zurück“ und „Weiter“ bleiben am unteren Rand erreichbar. „Später weiterkochen“
und der weiterhin bestätigungspflichtige Abbruch liegen im Menü „Kochoptionen“.

Der Abschluss zeigt gegessene und aufgehobene Portionen, bei Restportionen den
Lagerort sowie Vorratsmengen vor und nach dem vorgeschlagenen Verbrauch. Die
Vorratsbuchung lässt sich abschalten oder je Zutat korrigieren. Erst „Gekocht
speichern“ verändert Vorräte, Restportionen und Kochhistorie; derselbe Vorgang
wird nicht doppelt gebucht. Änderungen bleiben in den bestehenden privaten und
gemeinsamen Speicherwegen.

Gezielte Prüfungen: `test/cooking_redesign_test.dart`,
`test/cooking_step_context_test.dart`, `test/week_action_card_test.dart` und
`test/quantity_flow_test.dart`. Die Layoutprüfung umfasst 320, 390 und 1280 Pixel,
große Schrift sowie Hell- und Dunkelmodus. Echte mobile Gerätetests bleiben
zusätzlich erforderlich.

Gerenderte Vorschauen mit lokalen Windows-Schriften:
`flutter test --dart-define=CAPTURE_COOKING=true test/cooking_redesign_test.dart`.
Die Bilder liegen anschließend unter `build/ux-review/09*.png`.

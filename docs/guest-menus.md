# Gäste & Menüs

## Einstieg und Mengen

Der Einstieg „Gäste & Menüs“ liegt auf der Startseite und im Wochenplan. Ein Anlass
hat einen Namen, ein Datum, eine Essenszeit sowie Erwachsene und Kinder inklusive
Gastgeber. Vorspeise, Hauptspeise und Nachspeise sind optional. Jeder Gang erhält
eine eigene Portionszahl; halbe Portionen sind möglich. Kinder zählen zunächst
als eine Portion, ohne versteckte Umrechnung.

Namen und Ernährungswünsche lassen sich je Gast einstellen. Die Angaben sind
zunächst unbestätigt; auch „Ohne Einschränkung“ muss ausdrücklich bestätigt
werden. Private Profilregeln gelten zusätzlich für das Gericht des Gastgebers.
Die Rezeptauswahl bevorzugt die passende
Kategorie. „Alle Rezeptkategorien anzeigen“ hebt feste Ernährungsregeln nicht auf.

„Als Entwurf speichern“ übernimmt den Anlass ohne Einkaufsbedarf. Erst „Menü
bestätigen“ prüft alle Gästeangaben und ergänzt die Zutaten im privaten
oder gemeinsamen Wocheneinkauf des aktiven Bereichs. Alle Gänge werden nach ihren Portionen skaliert und gemeinsam in
Basiseinheiten summiert. Vorrat wird einmal gegen den gesamten Rezeptbedarf
gerechnet. Packungsgrößen und der vorhandene Einkaufs-Vorrats-Transfer bleiben
nutzbar. Bestand und Haltbarkeit sind vor der Verwendung zu prüfen.

Ein Menü ergänzt reguläre Abendessen; das ist im Editor sichtbar. Seine
Hauptspeise wird nicht zusätzlich als `PlannedMeal` eingetragen. Eine Menü-ID
trägt genau einmal zum Bedarf bei. Löschen oder Zurücksetzen auf Entwurf entfernt
den Bedarf. Einkaufshäkchen speichern ihren Menüanteil als `menu_quantity` in den
vorhandenen `checked`-JSON-Einträgen. Geänderte Mengen übernehmen keine alten
Häkchen, auch nach einem Neustart, in einer anderen Woche oder beim Offlineabgleich.

Private Menüs liegen unter `menuEvents` in den privaten Kontoeinstellungen.
Mit Konto nutzen sie den bestehenden Versionsvergleich, ohne Anmeldung den
dauerhaften Gerätespeicher. Gemeinsame Menüs liegen getrennt in
`household_menu_events`; die Migration `202612040001_household_menu_events.sql`
ist dafür erforderlich. Der aktive Bereich ist in der Menüübersicht sichtbar.
Offline sind zwischengespeicherte Menüs lesbar. Persönliche Profilregeln werden
nicht automatisch in Haushaltsmenüs übertragen.

Beim Bearbeiten bleibt ein lokaler Entwurf erhalten; gespeicherte Menüs ändern
sich erst nach erfolgreichem Speichern. Bei einem Fehler bleibt der Editor offen.
Lokale Entwürfe sind nach Projekt und Konto getrennt, im eigenen Datenexport
enthalten und werden beim Entfernen lokaler Kontokopien mit gelöscht.

`flutter test test/guest_menus_test.dart` prüft Mengenrechnung, Vorrat, feste
Regeln, Entwürfe, Neustart, Einkaufsabgleich, private Haushaltsgrenzen und
Bildschirme mit 320/390/1280 Pixeln.

## Koch- und Vorbereitungszeitplan

Jedes Menü mit ausgewählten Gängen hat einen Einstieg „Kochzeitplan“. Die
Zeitangaben werden je Rezept-Snapshot für die tatsächlich geplanten Portionen
gepflegt: Vorbereitung, Garen, Ruhen/Abkühlen und Minuten bis zum Servieren nach
Beginn des Essens. Leer bedeutet unbekannt, ausdrücklich 0 bedeutet keine Dauer
für diese Phase. Die Angaben müssen bestätigt sein. Eine Gesamtdauer im alten
Rezeptkatalog ersetzt diese Daten nicht; Zeiten werden nicht mit den Portionen
multipliziert. Nach Rezept- oder Portionsänderungen ist eine neue Prüfung nötig.

Der Ablauf entsteht rückwärts von der jeweiligen Servierzeit. „Am Vortag“ ist
nur nach ausdrücklich hinterlegtem Vorbereitungshinweis möglich und erhält
keine erfundene Uhrzeit. Die Übersicht zeigt den nächsten noch nicht abgehakten
Schritt und die gesamte Reihenfolge. Die skalierten Rezeptanweisungen sind je
Gang aufklappbar.

Die Küchenkapazität startet sichtbar bei einer helfenden Person, einem Kochfeld
und einem unabhängigen Ofenplatz und lässt sich anpassen. Vorbereitung belegt
eine Person. Für Garphasen wird ausdrücklich angegeben, ob Aufmerksamkeit und
ein Kochfeld/Ofenplatz benötigt werden. Überschneidungen werden angezeigt;
der Plan verschiebt keine Arbeit automatisch. Temperatur und Zubehör bleiben
zusätzlich zu prüfen. Vorbereitung am Vortag hat bewusst keine genaue Uhrzeit
und nimmt daher nicht an der minutengenauen Kapazitätsprüfung teil.

Phasen können eigene Timer erhalten; zusätzliche benannte Timer sind möglich.
Pause, Fortsetzen, eine weitere Minute, Zurücksetzen und Entfernen funktionieren
je Timer unabhängig. Endzeiten werden in UTC gespeichert und beim Wiederöffnen
nachgerechnet. Hinweise erscheinen in der geöffneten App; Systemalarme bei
geschlossener App werden in dieser Version nicht zugesagt. Ein abgelaufener
Timer markiert einen Kochschritt nicht automatisch als erledigt.

Zeitangaben liegen im jeweiligen privaten oder gemeinsamen Menü.
Timer und Erledigt-Markierungen bleiben lokal, getrennt nach Projekt, Konto und
Menü und Haushaltsbereich. Der Ablauf-Signaturvergleich verhindert die Übernahme veralteter Timer
nach Menüänderungen. Bei Änderungen am geöffneten Zeitplan wird das Zurücksetzen
vorhandener Timer und Häkchen bestätigt. Ungespeicherte Zeitangaben bleiben bei
einem Fehler als lokaler Entwurf für einen erneuten Versuch erhalten.

Kochfortschritt ist im eigenen Datenexport enthalten und wird bei der lokalen
Bereinigung sowie beim Entfernen des Menüs mit gelöscht. `flutter test test/menu_schedule_test.dart` prüft
Zeitrechnung, Kapazitätsgrenzen, ungültige/fehlende Angaben, mehrere Timer,
Neustart, Kontotrennung, Speicherfehler und schmale Bildschirme.

## Kopieren und persönliche Vorlagen

„Kopieren“ öffnet ein unabhängiges Menü mit neuer ID und neuem Datum als Entwurf.
Gästenamen und Ernährungsangaben werden nur auf Wunsch mitgenommen und müssen
erneut bestätigt werden. Aufgaben werden wieder offen und ohne Zuständigkeit
angelegt. Zeitangaben, Varianten, Portionen und Kostenschätzungen bleiben erhalten.

„Als Vorlage speichern“ legt eine private Vorlage ohne persönliche Gastangaben
an. Auch aus einem Haushaltsmenü entsteht eine persönliche Vorlage. Vorlagen
liegen unter `menuTemplates` und erzeugen selbst keinen Einkaufsbedarf. Erst ein
neu daraus angelegtes und bestätigtes Menü zählt zum Einkauf.

## Alternative Gerichte für einzelne Gäste

„Alternative für Gäste“ unter einem Gang teilt dessen Personen in zwei Gruppen.
Beispiel: fünf Personen erhalten Ragout, eine Person ein veganes Reisgericht.
Beide Portionszahlen werden vor der Übernahme ausdrücklich geprüft. Jeder Gast
muss bei jedem gewählten Gang genau einer Variante angehören. Die Ernährungsregeln
gelten nur für die zugeordneten Gäste. Hinzufügen und Entfernen von Personen
passt Zuordnungen an; manuell gewählte Portionszahlen bleiben prüfbar.

Jede Variante hat eine eigene ID, Rezeptmenge und Zeitplanung. Einkaufsmengen
werden über alle Varianten einmal summiert. Eine Alternative lässt sich wieder
entfernen und ihre Personen der verbleibenden Variante zuordnen.

## Haushalt und Vorbereitungsaufgaben

Im Haushaltsbereich können Verwaltung und Bearbeiter gemeinsame Menüs anlegen,
bestätigen und bearbeiten. Zuschauer lesen Menüs, Zeitangaben und Aufgaben,
dürfen jedoch keinen Menübedarf oder Vorratsbestand ändern. Speichern und
Entfernen erfolgen über rollenprüfende RPCs mit Versionsvergleich. Bei einem
Konflikt muss der aktuelle Stand neu geladen werden; „Aktualisieren“ lädt die
Menüübersicht. Es gibt keine automatische Live-Aktualisierung.

„Im Haushalt teilen“ erstellt nach Zielauswahl und ausdrücklicher Freigabe der
Gästenamen und Ernährungsangaben eine unabhängige Haushaltskopie als Entwurf.
Das private Original bleibt erhalten. Beide Bereiche führen getrennten Einkauf;
Änderungen werden nicht zwischen den Kopien synchronisiert. Wiederholen desselben
Teilens erzeugt keine zweite Kopie und überschreibt keine bearbeitete Kopie.

Unter „Aufgaben“ lassen sich Vorbereitungen erfassen, Haushaltsmitgliedern
zuweisen und ausdrücklich abhaken. Private Aufgaben können ohne Zuständigkeit
geführt werden. Aufgabenstatus und Kostenänderungen setzen Koch-Timer nicht
zurück. Timer bleiben pro Gerät, auch wenn Aufgaben gemeinsam gespeichert sind.

## Tatsächliche Menüreste übernehmen

„Menüreste“ ist für bestätigte Menüs verfügbar. Gewählt werden Gericht/Variante,
tatsächlich übrig gebliebene Menüportionen, spätere Vorratsportionen, Kochdatum,
Lagerdatum und Kühlschrank/Gefrierfach. Die tatsächliche Zubereitung und der Rest
werden vor der Übernahme bestätigt. Es entsteht kein Rest allein aus einer
Menüplanung. Übernommene Mengen dürfen zusammen die geplanten Portionen nicht
übersteigen.

Beispiel: 1,5 Menüportionen auf zwei Vorratsportionen verteilen. Die gespeicherten
Zutaten entsprechen genau den 1,5 ursprünglichen Portionen, unabhängig von der
späteren Einteilung. Fertige Gerichte stehen danach im Vorrat zur erneuten
Einplanung bereit und erzeugen keinen neuen Zutatenkauf. Roher Vorrat wird bei
dieser Übernahme nicht zusätzlich abgezogen. Lagerzustand und Haltbarkeit sind
vor Verwendung eigenständig zu prüfen.

Fertige Gerichte und Übernahmeprotokoll (`shoppingPurchaseLedger`) werden im
gleichen privaten beziehungsweise gemeinsamen Dokument gespeichert. Die stabile
Vorgangs-ID verhindert doppelte Übernahmen nach Wiederholen oder Neustart. Ein
fehlgeschlagener Vorgang bleibt als lokaler Entwurf erhalten; bei unklarer
Cloudspeicherung wird zuerst der Kontostand aktualisiert.

## Kosten pro Person und Budget

„Kosten & Budget“ verwendet eigene Euro-Schätzungen je Rezeptportion und ein
optionales Menübudget. Bestehende Rezeptschätzungen sind vorausgefüllt. Jeder
Wert wird mit den tatsächlich geplanten Portionen seiner Variante multipliziert.
Leer bedeutet unbekannt, 0 bedeutet ausdrücklich kostenfrei. Solange Werte
fehlen, zeigt die App nur die bekannte Teilsumme. Bei vollständigen Angaben
erscheinen Gesamtkosten, Durchschnitt pro Gast inklusive Kinder und die
Budgetabweichung. Vorratsabzug, Packungsgrößen und Händlerpreise werden hier
nicht als automatische Preisinformation ausgegeben.

## Einrichtung und Prüfung

Nach den bestehenden Migrationen zuerst `202612020001_everyday_features.sql`,
danach `202612040001_household_menu_events.sql` anwenden. Private Menüs und
Vorlagen benötigen keine eigene Tabelle. Wenn die neue gemeinsame Tabelle fehlt,
bleibt der übrige Haushalt nutzbar und die App bietet den privaten Bereich an.

- `flutter test test/menu_extensions_test.dart`: Vorlagen/Neustart,
  Variantenmengen, persönliche Regeln, Aufgabenrechte, Kosten, Teilportionen,
  Wiederholungen und private/gemeinsame Einkaufsgrenzen.
- `node tool/test_household_menus.mjs`: isolierte PGlite-Datenbank einschließlich
  alter Migrationen, Mitgliedsrechten, Fremdzugriff, Versionskonflikten,
  Aufgabenmitgliedschaft und logischem Entfernen. Testkonten werden lokal erzeugt;
  die Fixture gehört nicht in eine echte Datenbank.

Frühstück und Mittagessen bleiben zurückgestellt. Nachrichtenversand,
öffentliche Einladungslinks, Zu-/Absagen und automatische Zeitoptimierung sind
nicht Teil dieser Umsetzung.

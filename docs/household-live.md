# Gemeinsamer Live-Abgleich und Rezeptmeldungen

## Automatischer Haushaltsabgleich

Angemeldete Haushaltsmitglieder sehen Änderungen an Plan, Einkauf und Vorrat
automatisch. Supabase Realtime meldet Änderungen; zusätzlich prüft die App alle
15 Sekunden den gespeicherten Stand. Dieser Abgleich fängt verpasste Ereignisse,
eine wiederhergestellte Verbindung und geänderte Mitgliedschaften auf.
Privatdaten werden dabei nicht in den gemeinsamen Haushalt kopiert.

Beim Speichern wird bei einem Versionskonflikt zwischen dem ursprünglich
geladenen Stand, der eigenen Änderung und dem neuen Cloudstand verglichen:

- Änderungen an unterschiedlichen Wochentagen werden zusammengeführt.
- Zwei Änderungen am selben Tag öffnen „Änderungen vergleichen“. Rezept,
  Portionen, Zutaten und Kochschritte beider Vorschläge lassen sich prüfen;
  erst eine ausdrückliche Auswahl wird gespeichert.
- Einkaufshäkchen werden nur für unveränderte vergleichbare Bedarfsmengen
  übernommen. Ändert sich der Bedarf, gilt ein alter Haken nicht als neuer Kauf.
- Separate Vorratschargen, Artikel und unabhängige Einstellungsfelder lassen
  sich zusammenführen. Verschiedene Änderungen an derselben Vorratscharge
  werden als Konflikt angezeigt und nicht addiert oder überschrieben.

Während lokaler Entwürfe, Kochvorgänge oder ausstehender Schreibvorgänge ersetzt
ein Hintergrundereignis nicht den bearbeiteten Plan. Vor dem Speichern greifen
weiterhin Serverrechte und Versionsprüfung. Unklare Speicherantworten nach einem
Timeout werden nicht blind wiederholt.

Bereits begonnene Haushaltsänderungen werden vor dem Netzwerkzugriff lokal in
einer nach Projekt, Konto und Haushalt getrennten Warteschlange gespeichert.
Einzelne Vorgänge bleiben in Reihenfolge erhalten, einschließlich einer direkt
folgenden Rücknahme. Beim erneuten Online-Laden werden sie mit dem aktuellen
Cloudstand verglichen und übertragen. Bei inhaltlichen Konflikten bleibt die
lokale Änderung sichtbar und gespeichert. Ein ausdrücklich bestätigtes
„Cloudstand laden“ verwirft diese lokalen Haushaltsvorgänge; die lokale
Datenbereinigung entfernt sie ebenfalls.

Offline sind weiterhin Einkaufshäkchen bearbeitbar. Neue Plan- und
Vorratsänderungen benötigen eine Verbindung. Offline-Häkchen werden bei der
Wiederverbindung automatisch abgeglichen; entfernte oder mengenmäßig veränderte
Positionen werden nicht ungeprüft übernommen.

## Benachrichtigungen für alle Mitglieder

Die Glocke auf der Startseite und den anderen Ansichten öffnet das gemeinsame
Thema „Haushaltsmeldungen“. Das Postfach selbst gehört der angemeldeten Person:
jedes Mitglied einschließlich der Rolle „Nur ansehen“ erhält eine eigene Meldung
und markiert nur seine eigenen Einträge als gelesen. Ungelesene Einträge sind
an der Glocke markiert, ältere Einträge lassen sich nachladen.

Meldungen entstehen bei:

1. Geänderten Rezepten, Portionen oder Rezept-Snapshots im gemeinsamen Wochenplan.
   Mehrere Tagesänderungen eines Speichervorgangs werden zusammengefasst.
2. Der Bearbeitung eines veröffentlichten Originalrezepts über die
   Rezeptverwaltung, wenn ein Haushalt dieses Rezept heute oder künftig geplant
   hat. Titel, Zutaten, Mengen, Schritte und geprüfte Angaben zählen zur Änderung.
   Der gespeicherte Plan-Snapshot bleibt erhalten. Die Meldung öffnet auf Wunsch
   die aktuelle Katalogfassung; sie ersetzt das geplante Rezept nicht automatisch.

Ein reines Einkaufshäkchen oder ein unverändertes Speichern erzeugt keine
Rezeptmeldung. Eine zurückgerollte Änderung hinterlässt keine Meldung. Auch die
bearbeitende Person erhält den Postfacheintrag; zusätzliche Hinweise auf ihre
eigenen Änderungen werden unterdrückt. Eine Katalogverwaltung außerhalb des
Haushalts wird ohne Offenlegung ihrer Konto-ID angezeigt.

Die Einträge liegen dauerhaft in Supabase und sind auch nach einem Offline-Zeitraum
oder Neustart im Postfach vorhanden. Beim nächsten Öffnen werden sie geladen.
Für neue Meldungen während der Nutzung erscheint ein Hinweis in der App.
Auf Wunsch können unter „Gerätehinweise bei geöffneter App“ Browser- oder
Android-/iOS-Hinweise für dieses Gerät freigegeben werden. Die Betriebssystem-
Freigabe wird erst nach dieser Auswahl angefragt. Ein geschlossener Client hat
keinen Web-Push-/FCM-/APNs-Dienst; dafür werden keine Hintergrund-Pushes versprochen.
Physische Android-/iOS-Tests bleiben ausstehend.

## Aktivierung und Rechte

Nach den bisherigen Migrationen einschließlich Gäste & Menüs
`supabase/migrations/202612050002_household_live_notifications.sql` im
Supabase-SQL-Editor ausführen und die aktuelle App-Version verwenden. Die
Migration legt das Postfach und die serverseitigen Meldungen an und ergänzt
die benötigten Tabellen in einer vorhandenen `supabase_realtime`-Publication.
Der zusätzliche Rezeptdaten-Ausbau `202612050001_quick_swap_catalog.sql` ist
inhaltlich unabhängig davon.

Falls beim Einspielen `42883: function public.export_my_account_data() does not
exist` auftritt, stammt die Datenbank aus einem Stand ohne Kontoexport. Die
korrigierte Fassung dieser Migration erhält einen bestehenden Export oder legt
bei fehlender Funktion einen geschützten persönlichen Export an. Optionale
Kundenprofile, Rezeptwünsche und Stimmen werden nur gelesen, wenn die Tabellen
vorhanden sind. Andere Funktionen zum Zurücksetzen oder Löschen eines Kontos
werden dadurch nicht nachinstalliert.

Nach diesem Fehler den vollständigen Inhalt der aktualisierten Datei erneut im
SQL-Editor ausführen. Die Datei enthält eine gemeinsame Transaktion, sodass der
fehlgeschlagene Lauf keine Teilinstallation hinterlässt. Falls der Editor noch
eine abgebrochene Transaktion meldet, zuerst `rollback;` ausführen.

Benachrichtigungen lassen sich clientseitig nicht selbst erzeugen oder für
andere Personen als gelesen markieren. RLS verlangt sowohl die eigene
Empfänger-ID als auch eine aktuelle Haushaltsmitgliedschaft. Nach dem Austritt
endet der Serverzugriff auf alte Haushaltsmeldungen. Der persönliche Export
enthält nur das eigene, noch zugängliche Postfach. Bei einer Kontolöschung
werden die eigenen Einträge per Fremdschlüssel entfernt.

Der Client abonniert ausschließlich INSERT/UPDATE-Ereignisse und lädt die Daten
über geschützte Lesewege neu. DELETE-Ereignisse werden nicht abonniert, weil dafür
[Supabase keine entsprechende RLS-Prüfung garantieren kann](https://supabase.com/docs/guides/realtime/postgres-changes).
Grundlage der API-Anbindung ist die [offizielle Dart-Realtime-Referenz](https://supabase.com/docs/reference/dart/subscribe).

Ohne die neue Migration funktioniert der bisherige Planer weiter. Das Postfach
zeigt dann den konkreten Migrationsnamen. Die Migration wurde lokal getestet;
das Einspielen und eine Prüfung mit zwei echten Konten im Zielprojekt sind
gesonderte Betriebsschritte.

## Prüfung des Live-Abgleichs

`flutter test test/household_merge_test.dart test/household_live_flow_test.dart test/account_household_test.dart test/offline_page_test.dart`
prüft getrennte Tagesänderungen, Konfliktauswahl, vergleichbare Einkaufsmengen,
Vorratsabgleich, Neustart mit ausstehenden Vorgängen und die Wiederverbindung.
Der Live-Eingang ist für Widgettests austauschbar; die Repositorytests nutzen
weiterhin echte PostgREST-Anfragen mit einem kontrollierten HTTP-Transport.

## Prüfung der Benachrichtigungen

`node tool/test_household_live.mjs` führt die echte Migrationskette mit PGlite
aus und prüft Postfächer für Verwaltung/Mitglied/Zuschauer, beide Meldungsarten,
unveränderte Plan-Snapshots, unverändertes Speichern, Transaktions-Rollback,
Empfängerrechte, Export und den Zugriff nach einem Austritt.
Der Testlauf prüft zusätzlich einen bereits vorhandenen Export, eine entfernte
Exportfunktion und einen älteren Haushaltsstand ohne die optionalen Export-,
Kundenprofil- und Alltagserweiterungen.
Die Widgettests prüfen zusätzlich die Glocke und das Markieren als gelesen.

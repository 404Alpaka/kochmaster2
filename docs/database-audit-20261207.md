# Datenbankprüfung vom 07.12.2026

Im verbundenen Supabase-Projekt wurden 44 erwartete Funktionen mit allen
35 tatsächlich vorhandenen Anwendungsfunktionen im öffentlichen Schema
verglichen. Erweiterungsfunktionen von PostgreSQL sind ausgenommen.
Geprüft wurden Signaturen, Funktionsinhalt ohne Formatierungsunterschiede,
Ausführungsrechte für anonyme und angemeldete Rollen, 19 erwartete Tabellen
einschließlich Spalten und RLS sowie fünf Trigger. Alle Live-Abfragen waren
lesend. Bei dieser Prüfung wurden keine Live-Migrationen ausgeführt und keine
gespeicherten Konten, Haushalte oder Rezepte verändert.

## Fehlende Funktionen in der Live-Datenbank

| Bereich | Fehlende Funktionen | Auswirkung |
| --- | --- | --- |
| Gemeinsame Menüs | `save_household_menu_event`, `remove_household_menu_event` | Gemeinsame Menüs können nicht geladen, gespeichert oder entfernt werden. Die Tabelle `household_menu_events` fehlt ebenfalls. Private lokale Menüs sind davon unabhängig. |
| Rezeptwünsche und Stimmen | `suggest_household_recipe` | Gemeinsame Rezeptvorschläge und Abstimmungen stehen nicht zur Verfügung. Auch `household_recipe_wishes` und `household_recipe_votes` fehlen. |
| Kontoverwaltung | `reset_my_account_data`, `delete_my_account` | Das serverseitige Zurücksetzen persönlicher App-Daten und die Kontolöschung sind nicht verfügbar. Anmeldung und normale Präferenzspeicherung sind davon unabhängig. |
| Push-Benachrichtigungen | `register_household_push`, `claim_household_push`, `finish_household_push`, `enqueue_household_push` | Geräte können nicht für den geplanten Haushalts-Push registriert und Nachrichten nicht über die vorgesehene Datenbankwarteschlange verarbeitet werden. Die Tabellen `household_push_subscriptions`, `household_push_deliveries` und der Trigger `household_push_enqueue` fehlen. Die vorhandenen Benachrichtigungen innerhalb der App sind davon unabhängig. |

Damit fehlen neun Funktionen, fünf Tabellen und ein Trigger. Die acht von der
API aufrufbaren fehlenden Funktionen wurden zusätzlich anonym geprüft:
HTTP 404 mit `PGRST202`. Die fünf fehlenden Tabellen antworteten mit HTTP 404
und `PGRST205`. Die neunte Funktion ist eine interne Triggerfunktion und wurde
über den PostgreSQL-Katalog geprüft.

## Vorhandene Funktionen mit Abweichungen

`save_user_preferences(jsonb,bigint,uuid)` entspricht noch der ursprünglichen
Kontomigration. Authentifizierung und Versionsvergleich sind vorhanden. Es
fehlen jedoch der Aufruf von `validate_everyday_shopping` und das Erhalten von
`recurringShoppingItems`, `recurringWeekLists` und `shoppingPurchaseLedger`,
wenn eine ältere App diese Schlüssel nicht mitsendet. Die normale Speicherung
funktioniert, aber unzulässige Einkaufswerte werden hier nicht geprüft und ein
älterer Client kann diese neueren Einkaufsfelder entfernen.

Dieses Verhalten wurde mit der identischen alten Funktion isoliert in PGlite
nachgestellt: Weggelassene Einkaufsfelder verschwanden; eine negative
Packungsgröße wurde angenommen. Dazu wurden keine echten Nutzerdaten verwendet.

`export_my_account_data_without_household_notices()` ist eine ausdrücklich
vorgesehene Ausweichfunktion aus der Benachrichtigungsmigration. Sie prüft das
Vorhandensein des Kontos und fragt optionale Tabellen nur ab, wenn diese
existieren. Deshalb sind die zwei textuellen Verweise auf die fehlenden
Wunsch-/Stimmtabellen kein zusätzlicher bestätigter Ausfall. Der Export ist
vorhanden; ein vollständiger Export mit einem echten Nutzerkonto wurde in
dieser Prüfung nicht ausgelöst.

## Unauffälliger Live-Stand und Grenzen

33 der 44 erwarteten Funktionen stimmen in Inhalt, Sicherheitsmodus und den
geprüften API-Rechten mit dem Projektstand überein. Dazu gehören Rezeptverwaltung,
private und gemeinsame Wochenpläne, Haushaltsrollen und Einladungen,
Essensprofile, Belegprüfung und Benachrichtigungen innerhalb der App. Die zuletzt
reparierte Einkaufsprüfung ist vorhanden. Der echte Haushaltsspeicher wurde
unmittelbar vor dieser Prüfung in der betroffenen App erfolgreich ausgeführt.

Die bestehenden zwölf API-Prüfungen für Rezeptfelder, Favoritenzahlen,
Kontotabellen und gesperrte anonyme Speicherzugriffe bestanden ebenfalls.
Die vollständige Inventur fand keine zusätzlichen alten Anwendungsfunktionen
und keine weiteren unaufgelösten `public`-Verweise außerhalb der optionalen
Exportzweige.

Eine passende Definition und eine korrekte Zugriffssperre ersetzen keinen
vollständigen Funktionstest mit allen Rollen und Datenkombinationen. Die
Bestandskontrolle umfasst keine Zustellung über externe Push-Dienste,
Edge-Function-Konfiguration oder Scheduler.

## Isolierte Tests des aktuellen Migrationspakets

Zehn SQL-Testsuiten bestanden mit dem vollständigen erwarteten Schema:
Rezeptverwaltung, Kategorien, private Wochenplanversionen, Kundenprofile,
Konten/Haushalte, Planungsressourcen, Einkaufsfunktionen, gemeinsame Menüs,
Benachrichtigungen und Push-Warteschlange.

Die zusätzliche Suite `account_data_management.sql` findet im aktuellen
Migrationspaket eine Regression: Nach dem Löschen des isolierten Testkontos
verweigert der von `202612020001_everyday_features.sql` ersetzte Export den
Aufruf mit der alten Konto-ID nicht mit dem erwarteten `42501`. Der Test meldet
`Deleted user exported data`; dies belegt die fehlende Kontoprüfung, keinen
beobachteten Abfluss fremder Daten. Die Live-Datenbank verwendet aktuell die
oben beschriebene Ausweichfunktion mit vorhandener Kontoprüfung und ist von
diesem konkreten Befund nicht betroffen. Bei einer Nachmigration muss diese
Prüfung erhalten bleiben.

## Gezielte Reparatur

Die fehlenden Bereiche stammen aus den Migrationen vom 25.11., 02.12., 04.12.
und 06.12.2026. Ein vollständiges erneutes Ausführen dieser alten Dateien kann
bereits neuere Speicherfunktionen überschreiben, etwa die Essensprofile.
Eine Reparatur sollte deshalb gezielt die fehlenden Tabellen, Funktionen und
den Push-Trigger ergänzen, den privaten Präferenzspeicher aktualisieren und die
vorhandene Kontoexistenzprüfung im Export bewahren. Diese Prüfung hat noch
keine solche Nachmigration ausgeführt.

Reproduzierbare Werkzeuge:

```powershell
node tool/prepare_database_function_audit.mjs
# Anschließend build/database-function-audit.sql lesend im SQL Editor ausführen.
./tool/check_database_function_endpoints.ps1
./tool/check_supabase_schema.ps1
./tool/check_household_food_features.ps1
```

Die Vorbereitung erzeugt den Soll-Katalog und die isolierten Testergebnisse in
`build/database-audit-expected.json` und `build/database-audit-local-tests.json`.
Die API-Ergebnisse stehen in `build/database-api-audit.json`.

# Gezielte Reparaturen

Diese Dateien sind für bestimmte Altinstallationen vorgesehen. Sie gehören nicht zum automatischen Migrationslauf.

## Zutio am 15.12.2026

`20261215_partial_household_setup.sql` wurde für eine Installation mit manuell eingespielten SQL-Dateien erstellt und bereits ausgeführt. Eine neue Installation verwendet ausschließlich `supabase/migrations`.

Die Reparatur ergänzt die fehlenden Teile aus 202611250001, 202612020001, 202612040001 und 202612060002. Sie behält die neueren Export-, Haushalts- und Validierungsfunktionen. Der Trigger für Push-Nachrichten bereitet Aufträge vor. Die Zustellung setzt zusätzlich einen konfigurierten Push-Dienst voraus.

Lokal geprüft mit den SQL-Tests account_data_management, everyday_features, household_menus, household_push und household_live in einer isolierten Datenbank. Nach dem Abgleich von Objekten, Funktionsdefinitionen und Rezeptbeständen wurden 36 Versionen als angewendet registriert. Die abschließende Migrationsliste und der Dry Run zeigten keine offenen Versionen.

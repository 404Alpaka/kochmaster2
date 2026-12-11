# Bereinigung des Rezeptkatalogs vom 07.12.2026

Status: am 07.12.2026 im verwendeten Supabase-Projekt erfolgreich ausgeführt und
anschließend über SQL, die öffentliche API und das App-Datenmodell geprüft.

Der verbindliche App-Katalog besteht aus `public.recipes`,
`public.recipe_ingredients` und `public.ingredients`. Er enthält 88 veröffentlichte
Rezepte und einen wiederherstellbar gelöschten Testeintrag. Die App verwendet
keine der drei `km_…`-Tabellen.

## Abgleich und Übernahme

Der separate Import vom 19.11.2026 enthält 50 Rezepte, 309 Zutatenzeilen und
150 Kochschritte. Alle 50 Gerichte sind bereits mit gleichem Namen und gleicher
Bildadresse im aktuellen Katalog vorhanden, allerdings unter anderen IDs.
Der vollständige öffentliche Ausgangsstand liegt unter
`supabase/data/legacy_recipe_catalog_20261207.json`.

Die Migration `202612070002_archive_legacy_recipe_catalog.sql` ergänzt fehlende
Beschreibungen in `recipes.description`. Vorhandene Beschreibungen werden
beibehalten. Weitere Zusatzangaben wie Slug, ursprüngliche Kategorie, Tags,
Bilddateiname sowie getrennte Vorbereitungs- und Kochzeiten werden unter
`recipes.source_metadata.legacy_km_20261119` als Importhistorie erhalten.

Diese Historie trägt `review_status: historical_unverified`: Sie ist keine
Freigabe für Ernährungsfilter oder Menüzeiten. Im Altbestand haben beispielsweise
kalte Salate Kochzeiten; beim Tiramisu fehlen 120 Minuten Kühlung. Die aktuellen
geprüften Ernährungsmerkmale, Nährwerte, Gesamtzeiten und aktiven Arbeitszeiten
bleiben unverändert. Die ergänzten Datenbankfelder ändern die App-Oberfläche
nicht und benötigen keinen neuen App-Build.

## Archiv

Die drei Tabellen werden mit `ALTER TABLE … SET SCHEMA` vollständig nach
`recipe_archive` verschoben. Es werden keine Originalzeilen gelöscht. IDs,
Reihenfolgen, Fremdschlüssel und die bisherigen vollständigen Rezepttexte bleiben
erhalten. Die Zuordnung alter und aktueller IDs, Zeitstempel, Zeilenzahlen und
Inhaltsprüfsummen stehen in `recipe_archive.catalog_archive_batches`.

Das Archivschema wird nicht über die Data API freigegeben; Gäste und normale
angemeldete Nutzer erhalten weder Schema- noch Tabellenrechte. Der Zugriff zur
Verwaltung erfolgt im SQL Editor mit Datenbank-Adminrechten. Der aktuelle
Bildspeicher bleibt bestehen: Die 50 vorhandenen Bilder werden weiterhin vom
aktiven Katalog verwendet. `public.recipe_editorial_backups` bleibt ebenfalls
als geschützte Sicherung der letzten redaktionellen Bearbeitung erhalten.

Die Migration bricht bei unvollständigen Tabellen, abweichenden Zeilenzahlen,
uneindeutigen Rezeptzuordnungen sowie abhängigen Funktionen, Views oder fremden
Tabellen ab. Der Umzug prüft die Inhaltsprüfsummen und den unveränderten aktiven
Katalog innerhalb derselben Transaktion. Eine Wiederholung überschreibt keine
späteren Bearbeitungen. Neue Datenbanken ohne alten Import überspringen den Umzug.
Gespeicherte Wochenpläne und Menü-Snapshots werden nicht umgeschrieben.

## Prüfung

```powershell
node tool/test_legacy_recipe_archive.mjs
.\tool\fetch_recipe_audit.ps1
python tool/verify_recipe_enrichment.py
python tool/verify_legacy_recipe_archive.py
dart run tool/audit_recipe_parameters.dart
.\tool\check_legacy_recipe_archive.ps1
```

Der SQL-Test verwendet die echten Schema-Migrationen und den vollständigen
Originalimport. Er prüft identische Originaldaten im Archiv, erhaltene aktuelle
Rezepte und Zutaten, gespeicherte Wochenpläne, bestehende Beschreibungen,
API-Rollen, Fremdschlüssel, Rückabwicklung bei Abhängigkeiten sowie erneute
Ausführung und frische Datenbanken.

Ergebnis im Zielprojekt: 50 Beschreibungen und Importhistorien übernommen;
50 Rezepte, 309 Zutatenzeilen und 150 Schritte vollständig archiviert. Die
Inhaltsprüfsummen vor und nach dem Umzug stimmen überein; beide Fremdschlüssel
bleiben erhalten. Die drei alten Tabellen fehlen im öffentlichen Schema und in
der öffentlichen API. Das Archivschema ist nicht als Data API freigegeben;
`anon` und `authenticated` haben weder Schema-Zugriff noch Leserechte auf die
Archivtabellen. Die 89 geschützten redaktionellen Sicherungen bleiben erhalten.

Der neu geladene App-Katalog enthält unverändert 88 veröffentlichte Rezepte;
alle bisherigen Rezeptfelder und Zutaten stimmen mit der vervollständigten
Fassung überein. Das App-Modell meldet keine blockierenden Rezeptfehler.
Alle fünf Archiv-API-Prüfungen und alle zehn allgemeinen Schema- und
Berechtigungsprüfungen sind erfolgreich.

## Wiederherstellung der Tabellen

Bei Bedarf kann ein Datenbank-Admin die drei Tabellen gezielt zurückverschieben:

```sql
begin;
alter table recipe_archive.km_recipes set schema public;
alter table recipe_archive.km_recipe_ingredients set schema public;
alter table recipe_archive.km_recipe_steps set schema public;
notify pgrst, 'reload schema';
commit;
```

Das stellt keine öffentlichen Leserechte wieder her. Eine erneute Freigabe und
eventuelle Wiederverwendung des Altbestands müssen gesondert geprüft werden.
Die übernommene Importhistorie im aktuellen Katalog bleibt dabei erhalten.

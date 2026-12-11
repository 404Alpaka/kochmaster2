# Einkauf, Vorrat und Haushaltswünsche

Die sechs Erweiterungen sind im Projekt implementiert. Frühstück und Mittagessen
bleiben zurückgestellt. Der Gästemodus ist unter [Gäste & Menüs](guest-menus.md)
beschrieben und in der App umgesetzt.

## Einkaufsliste

„Dein Einkauf“ zeigt die offenen Artikel nach Einkaufsbereich mit hervorgehobenen
Mengen. Erledigte Artikel und bereits vorhandene Zutaten stehen in eigenen,
einklappbaren Abschnitten. Der Fortschritt und der Vorratsabgleich bleiben oben
sichtbar. Lange Artikelnamen und große Schrift werden in der mobilen Ansicht
mehrzeilig dargestellt.

„Artikel hinzufügen“ bleibt über der Navigation erreichbar, auch bei einer leeren
Liste. Nach dem Abhaken erscheint dort zusätzlich „Einkauf abschließen“. Die
anschließende Prüfung behält ihre Bestätigung auch bei geöffneter Tastatur unten
im Bild. Das Abhaken allein übernimmt noch keine Mengen in den Vorrat.

## Vorratsübersicht

„Bald verbrauchen“ zeigt Lebensmittel mit überschrittenem Datum oder einem Datum
innerhalb der nächsten zwei Tage oben an. Bei mehr als drei Artikeln lassen sich
weitere einblenden. Die übrigen Vorräte stehen nach Kühlschrank, Gefrierfach und
Trockenlager getrennt; die Filter schließen gekochte Mahlzeiten ein. Bereits
gespeicherte andere Lagerorte bleiben sichtbar und bearbeitbar.

Ein Tippen auf die hervorgehobene Menge öffnet die schnelle Mengenänderung.
„Verbraucht“ entfernt den Artikel mit einer Rückgängig-Aktion. Änderungen werden
wie bisher im privaten Konto oder im aktiven Haushalt gespeichert. Die feste
Aktion „Artikel hinzufügen“ öffnet die manuelle Erfassung. Daneben bleiben
Bonimporte, Scanmöglichkeiten und das Erfassen gekochter Mahlzeiten erreichbar.

„Was kann ich kochen?“ vergleicht den Vorrat mit den Rezeptmengen für die
gewählten Portionen. Vollständige, fast vollständige und weitere Rezepte stehen
in getrennten Gruppen. Teilvorräte werden als solche angezeigt; beim Rezept
stehen die konkret fehlenden Mengen. Diese können ohne doppelte Einträge zum
Einkauf ergänzt werden. Vollständige Rezepte führen direkt in den Kochmodus.
Der Blick auf ein Rezept oder das Öffnen des Kochmodus verändert den Vorrat
noch nicht.

## Wiederkehrende Einkäufe

Unter Einkauf → „Wiederkehrende Einkäufe“ werden Artikel, Wochenmenge und Einheit
bearbeitet. Einträge können dauerhaft pausiert oder nur für die gewählte Woche
ausgelassen werden. Aktive Artikel werden mit dem Rezeptbedarf zusammengefasst,
bei eindeutig bekanntem Namen über dieselbe Zutaten-ID. Das Öffnen der Liste
fügt nichts erneut hinzu.

Eine begonnene Woche erhält einen eigenen Stand. Änderungen der Standardliste
gelten für die ausgewählte und für noch nicht begonnene Wochen. Andere bereits
begonnene Wochen behalten ihren Stand. Einkaufshäkchen gehören weiterhin zum
privaten oder gemeinsamen Wochenplan. Gäste speichern lokal; angemeldete Konten
nutzen ihr privates Dokument oder ausdrücklich den aktiven Haushalt.

## Packungen und gekaufte Mengen

Die drei Punkte am Einkaufsartikel öffnen Packungsgröße und Einkaufsbereich.
Beispiel: 300 g Bedarf mit 500 g Packungsinhalt ergibt „1 × 500 g“ und 200 g Rest.
Eine leere Größe bedeutet lose Ware. Unbekannte Inhalte einer Dose oder Packung
werden nicht in Gramm umgedeutet; es gibt keine erfundenen Händlerprodukte oder Preise.
Die kopierte Liste verwendet dieselben Packungsmengen wie die Oberfläche.

Abgehakte Artikel lassen sich mit „Einkauf abschließen“ prüfen. Tatsächlich
gekaufte Mengen, Lagerort, Haltbarkeit und Auswahl bleiben editierbar. Erst
„In den Vorrat übernehmen“ schreibt die ausgewählten Mengen. Verschiedene
Haltbarkeitsdaten bleiben getrennte Chargen.

Vorrat und Übernahmeprotokoll stehen im selben Kontodokument und werden mit
Versionsvergleich gespeichert. Neustart, erneutes Öffnen oder Wechsel des
Vorratsabgleichs buchen bestätigte Artikel nicht doppelt. Bei höherem Bedarf
wird eine weitere Übernahme möglich; zuvor hinzugefügter Vorrat wird beim
Fehlmengenabgleich nicht ein zweites Mal abgezogen. Eine fehlgeschlagene
Cloudspeicherung wird über die bestehenden Synchronisierungsaktionen wiederholt.

## Haltbarkeit und Erinnerungen

Das Glockensymbol im Vorrat öffnet die Freigabe für dieses Gerät und diesen
Kontobereich. Ohne Freigabe werden keine Benachrichtigungen angefragt.
Ein Hinweis auf der Startseite führt zu passenden Vorratsrezepten.

Android und iOS planen tägliche Hinweise ab zwei Tagen vor einem eingetragenen
Haltbarkeitsdatum morgens ab 9 Uhr. Die nächsten 30 Tage werden beim Laden,
Fortsetzen oder Ändern der App erneuert. Android darf ungenaue Alarme verzögern.
Abmeldung und lokale Datenbereinigung entfernen die geplanten Vorratshinweise;
Koch-Timer bleiben getrennt. Physische Android-/iOS-Gerätetests stehen aus.

Im Web gibt es Hinweise und freigegebene Browserbenachrichtigungen beim Öffnen
oder Fortsetzen der App, höchstens einmal täglich je Bereich. Eine geschlossene
Web-App sendet ohne Push-Dienst keine zeitgesteuerten Hinweise. Diese Grenze ist
auch in der Freigabe sichtbar. Siehe [Notifications API](https://developer.mozilla.org/en-US/docs/Web/API/Notifications_API).

## Rezept-Linkimport

Rezepte → Importieren → Rezept-Link lädt über die Edge Function `recipe-import`
strukturierte Recipe-Daten aus dem JSON-LD der Quelle. Unterstützt werden Zutaten,
Portionen, Zeiten und verschachtelte Zubereitungsschritte. Die Vorschau bleibt
editierbar; ohne Bestätigung entsteht kein gespeichertes Rezept. Unbekannte Mengen
und fehlende Angaben müssen ergänzt werden. Der Textimport bleibt verfügbar.

Standardmäßig freigegebene Quellen sind Chefkoch, LECKER, Eat This!,
Zucker&Jagdwurst, Kitchen Stories, BBC Good Food und Allrecipes, jeweils mit und
ohne `www`. Ob eine konkrete Seite lesbare Daten liefert, hängt von deren Inhalt
und Zugriffsschutz ab. Weitere vertrauenswürdige Hosts können serverseitig über
`RECIPE_IMPORT_HOSTS` als explizite, kommaseparierte Liste konfiguriert werden.

Nur HTTPS zu freigegebenen Hosts ist erlaubt, auch nach Weiterleitungen.
Anfragegröße, Antwortgröße, Laufzeit und Weiterleitungen sind begrenzt. Es werden
keine Anmeldedaten oder Cookies an Rezeptseiten weitergereicht. Der Importer
besitzt keinen Datenbank-Schlüssel mit erhöhten Rechten. Er ist auch für Gäste
erreichbar. Siehe [Schema.org Recipe](https://schema.org/Recipe).

## Rezeptwünsche im Haushalt

Im Wochenplan und in der Haushaltsverwaltung öffnet „Rezeptwünsche im Haushalt“
die Wünsche für die ausgewählte Kalenderwoche. Mitglieder schlagen veröffentlichte
Kataloggerichte vor und geben je Gericht maximal eine eigene Stimme ab.
Zuschauer dürfen eigene Wünsche und Stimmen abgeben, ändern aber keinen Plan
und keinen Vorrat. Nur Autor oder Verwaltung dürfen einen Wunsch entfernen.

„Einplanen“ führt für bearbeitende Mitglieder durch die vorhandene Tageswahl
und Regelprüfung. Persönliche Rezepte werden nicht über diese Liste veröffentlicht.
Wünsche anderer Haushalte sind durch RLS abgeschirmt. Der Datenexport enthält
nur die eigenen Beiträge und Stimmen; Kontolöschung entfernt diese durch die
bestehenden Fremdschlüssel mit Löschweitergabe.

## Aktivierung in Supabase

1. Nach den bisherigen Migrationen
   `supabase/migrations/202612020001_everyday_features.sql` anwenden. Sie erweitert
   die erlaubten gemeinsamen Einkaufsdaten, erhält neue Felder für ältere Clients
   und legt Wünsche und Stimmen mit RLS an.
2. Die Edge Function aus `supabase/functions/recipe-import` bereitstellen:

   ```powershell
   supabase functions deploy recipe-import --project-ref DEINE_PROJEKTREFERENZ
   ```

   Voraussetzung sind eine installierte Supabase-CLI und die Anmeldung mit
   `supabase login`. Details: [Supabase: Deploy to Production](https://supabase.com/docs/guides/functions/deploy).

   `supabase/config.toml` setzt für diese öffentliche Lesefunktion
   `verify_jwt = false`. Die Function ruft ausschließlich freigegebene öffentliche
   Rezeptseiten ab. Migration und Function wurden im Arbeitslauf nicht im
   persönlichen Supabase-Projekt veröffentlicht; es ist keine Supabase-CLI oder
   entsprechende Admin-Verbindung im Arbeitsbereich eingerichtet.
3. Flutter neu starten beziehungsweise den neuen Web-Build bereitstellen.

## Prüfungen

- `flutter test test/everyday_features_test.dart`: Wochenlisten, Auslassen,
  Neustart, Packungen, einmalige Vorratsübernahme, Erinnerungsdaten,
  Importvorschau und Zuschauerstimmen.
- `node tool/test_recipe_import.mjs`: Parser und vollständiger HTTP-Handler mit
  simulierten Quellseiten, Weiterleitungen, Größenlimits und Aufrufbegrenzung.
- `node tool/test_everyday_schema.mjs`: isolierte PGlite-Datenbank, bestehende
  Haushaltsregeln, Versionskonflikte, ältere Clients, eindeutige Stimmen,
  Rechte und privater Export. Benötigt die vorhandene Umgebung unter
  `build/sql-validation`.

Die Tests verändern keine Produktionsdaten. Ein echter Import nach Bereitstellung
und die Überprüfung nativer Benachrichtigungen auf Geräten bleiben Betriebsschritte.

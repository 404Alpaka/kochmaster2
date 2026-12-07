# Persönliche Essensprofile und gemeinsame Abendessen

Unter **Essenspräferenzen → Personen & Essensprofile** legt jede mitessende
Person ihre Abneigungen, Lieblingszutaten und festen Ernährungsregeln fest.
Kinder und Personen ohne Konto erhalten ein zusätzliches Profil. Bei vier
eingestellten Portionen lassen sich fehlende Profile mit einem Knopf anlegen;
ihre Namen und festen Regeln müssen anschließend ausdrücklich ergänzt werden.
Private Sterne, Notizen und Favoriten werden nicht automatisch geteilt.

Im verbundenen Haushalt sind die Personenprofile ausdrücklich gemeinsame Daten.
Mitglieder mit Bearbeitungsrechten können die Profile pflegen. Personen mit der
Rolle „Nur ansehen“ dürfen über einen eigenen, geschützten Speicherweg ihr
eigenes Profil bearbeiten. Sie können weder andere Profile noch gemeinsame
Planungsregeln oder Einkaufsdaten ändern. Dieser Speicherweg verwendet die
aktuelle Haushaltsrevision und prüft Mitgliedschaft und Konto-ID auf dem Server.

## Rücksichtnahme und Anwesenheit

Unter **Rücksichtnahme & Mitessende pro Tag** gibt es drei Modi:

| Modus | Vorschlag |
| --- | --- |
| Ein Gericht für alle | Ein gemeinsames Gericht ohne die angegebenen ungeliebten Zutaten. |
| Gemeinsam mit Anpassungen | Ein Grundgericht mit geprüften Anpassungen für einzelne Portionen; Standard. |
| Zwei Gerichte erlauben | Wenn kein gemeinsames Gericht passt, bis zu zwei verschiedene Gerichte mit eindeutiger Personenzuordnung. |

Die sieben Wochentage lassen sich einzeln belegen. Eine ausdrücklich leere
Auswahl erzeugt keinen Vorschlag für diesen Tag. Bei einer geänderten
Tagesauswahl entspricht die Portionenzahl der Zahl der Mitessenden. Ohne
Tagesänderung bleibt die allgemeine Portionenzahl erhalten und wird bei mehr
mitessenden Profilen entsprechend erhöht. So reduzieren einzelne bereits
hinterlegte Profile nicht versehentlich die bisher eingestellte Kochmenge.

Abneigungen sind eine Geschmacksangabe. Lieblingszutaten geben einen begrenzten
Bonus. Bestätigte feste Ausschlüsse und Ernährungsweisen bleiben verbindlich.
Ein unbekanntes aktives Personenprofil erhält keine automatische Freigabe.
Gemeinsame feste Planregeln gelten weiterhin für alle Portionen.

## Geprüfte Rezeptanpassungen

Zum Start sind 13 konkrete Regeln für neun Rezepte hinterlegt: Thunfischsalat,
Hähnchen-Wrap, Rinder-Tacos, Couscous-Feta-Salat, Couscous-Gemüse-Salat,
griechischer Bauernsalat, Protein-Salat, Rote-Bete-Salat und Cheeseburger.
Die Regeln erlauben gezieltes Weglassen, separates Belegen oder einen fest
beschriebenen Ersatz. Beim Cheeseburger werden beispielsweise sowohl die
Tomatenscheiben als auch der Ketchup berücksichtigt.

Jede Regel enthält eine vollständige alternative Zutatenliste und Anleitung
sowie eine Prüfsignatur über Zutaten, Mengen, Basisportionen, Zeiten und Schritte.
Nach einer Änderung dieser Grundlage ist die Regel automatisch unbrauchbar.
Für Zutaten ohne passende Regel wird nichts eigenmächtig entfernt. Eine
Tomatensuppe wird somit nicht zu einer vermeintlich tomatenfreien Suppe.

Feste Ausschlüsse müssen schon für das Ausgangsrezept und danach auch für die
Variante erfüllt sein. Das Weglassen von Walnüssen aus Geschmacksgründen erzeugt
keine neue Allergiefreigabe. Bei veränderter Zusammensetzung werden vorhandene
Nährwerte verworfen. Unbekannte Preisänderungen werden nicht als bekannte Kosten
ausgegeben. Zwei verschiedene Gerichte berücksichtigen die summierte Kochzeit.

Personengruppen, Varianten und Kochanweisungen bleiben im gespeicherten Rezept
des Tages erhalten. Die Einkaufsliste summiert die tatsächlich benötigten
Mengen, etwa Tomaten für drei statt vier Portionen. Mengen und Gruppenangaben
skalieren bei zusätzlichen Kochportionen mit. Die 30-Tage-Pause bezieht sich auf
die ursprünglichen Gerichte, damit Varianten sie nicht umgehen.

## Abendessen / Abendbrot

Alle 88 veröffentlichten Rezepte erhalten explizite Mahlzeiten in `meal_types`.
82 sind als Abendessen geeignet. Süße Pancakes mit Beeren, Porridge, Müsli,
Brownies, Tiramisu und Apple Crumble bleiben außerhalb des Abendplans.
Herzhafte Gemüsepfannkuchen, Eiergerichte und belegtes Brot dürfen ausdrücklich
auch Abendessen sein. Neue und bearbeitete Rezepte bieten dafür eine eigene
Mahlzeitenauswahl; Kategorien allein ersetzen diese Angabe nicht.

Alte Rezeptkopien ohne neues Feld werden anhand ihrer vorhandenen Kategorien
und eindeutig süßen Namen vorsichtig eingeordnet. Bestehende gespeicherte Pläne
werden nicht automatisch geändert. Ein ungeeignetes gespeichertes Abendgericht
bekommt einen Hinweis mit einer Aktion zum Austauschen. Nachspeisen bleiben in
einem ausdrücklich gewählten Nachspeisen-Gang der Menüplanung verfügbar.

Der zusätzliche Knopf „Einkaufsliste öffnen“ unter dem Wochenplan entfällt.
Die Einkaufsliste ist weiterhin über die Navigationsleiste erreichbar.

## Datenbank, Quellen und Prüfung

- `202612070003_household_food_preferences.sql`: Rezeptfelder, validierte
  gemeinsame Einstellungen, Schutz vor dem Verlust neuer Felder durch ältere
  Clients, eigener Profilspeicherweg und Admin-Speicherung der Mahlzeiten.
- `202612070004_curated_meal_types_and_adaptations.sql`: geprüfte Zuordnung aller
  88 Rezepte und 13 an die Rezeptfassung gebundene Anpassungen.
- `supabase/data/household_recipe_features_20261207.json`: vollständige Zuordnung,
  Regeltexte und die jeweilige geprüfte Grundlage.
- `tool/prepare_household_recipe_features.py`: erzeugt Zuordnung und Datenmigration.

Die Datenmigration ändert keine bestehenden Rezeptzutaten, Zeiten, Bilder oder
gespeicherten Wochenpläne. Vor der Übernahme werden die Rezeptfassungen
verglichen; ein veränderter Ausgangsstand bricht den gesamten Datenimport ab.
Bereits gepflegte Mahlzeiten werden bei Wiederholung nicht überschrieben.

```powershell
python -X utf8 tool/prepare_household_recipe_features.py
node tool/test_household_food_preferences.mjs
flutter test
flutter analyze --no-pub
flutter build web --no-wasm-dry-run --no-web-resources-cdn
```

Die Tests decken unter anderem die Aufteilung 3+1, aktualisierte Einkaufsmengen,
skalierte Kochschritte, Speichern und Wiederherstellen, feste Ausschlüsse,
unpassende oder veraltete Anpassungsregeln, zwei Gerichte, Tagesanwesenheit,
süße und herzhafte Pancakes, kleine Bildschirme, eigenen Profilzugriff und
Haushaltskonflikte ab. Bestehende Haushalts- und Einkaufsprüfungen laufen ebenfalls
durch den erweiterten Speicherweg.

Am 07.12.2026 wurden beide Migrationen im verbundenen Supabase-Projekt
übernommen. Der anschließende öffentliche Abruf bestätigt 88 explizite
Mahlzeitenzuordnungen, 82 Abendessen und alle 13 Anpassungsregeln. Zutaten,
Rezeptanleitungen und übrige bisherige Rezeptinformationen stimmen für alle
88 Rezepte weiterhin exakt mit dem zuvor geprüften Bestand überein.
Die neuen Rezeptfelder sind erreichbar; anonyme Profil- und Planspeicherzugriffe
bleiben gesperrt.

Abschlussprüfung: 434 Flutter-Tests erfolgreich, drei bestehende Tests
übersprungen; Datenbanktests erfolgreich; Web-Build erfolgreich. Die Analyse
meldet keine Fehler oder Warnungen und vier bereits bestehende Hinweise in
Kochassistent und Testhelfer. Für die neuen Ansichten die App neu starten.

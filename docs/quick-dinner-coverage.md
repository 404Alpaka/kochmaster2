# Vier Wochen Auswahl: 32 schnelle Abendessen

Der Rezeptpack `quick-dinners-20261210` ergänzt 32 eigenständig formulierte
vegane und vegetarische Hauptgerichte mit 12 bis 15 Minuten Gesamtzeit. Die
Zutatenprüfung bezieht sich auf die konkret beschriebene Rezeptur und die sechs
App-Gruppen Milch, Eier, Erdnüsse, Schalenfrüchte, Gluten und Soja. Sie ist keine
Prüfung tatsächlicher Handelsprodukte oder möglicher Spuren.

Verarbeitete Getreideprodukte und Hülsenfruchtmehle werden ausdrücklich als
glutenfrei gekennzeichnet verlangt. Grundlage sind die Hinweise der
[Deutschen Zöliakie-Gesellschaft](https://www.dzg-online.de/start-ein-glutenfreies-leben).
Zutaten und unbeabsichtigte Spuren werden entsprechend der
[LAVES-Erklärung zur Allergenkennzeichnung](https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html)
getrennt behandelt. Der Produkthinweis steht in jedem Rezept.

Die kurzen Zeiten setzen die angegebenen Fertigprodukte voraus: fertig gegarten
Reis, Quinoa, Kartoffeln und Hülsenfrüchte, Instant-Polenta sowie Nudeln mit der
festgelegten kurzen Garzeit. Das Kochen dieser Zutaten aus Rohware ist nicht
eingerechnet. Zwei Pufferrezepte benötigen zwei große Pfannen; ein Gericht
benötigt eine Mikrowelle mit 800 Watt. Zeit und Kostenklasse sind redaktionelle
Schätzungen ohne Kochversuch bzw. aktuelle Preisprüfung. Nährwerte werden aus
gerundeten Zutatenwerten geschätzt und bleiben als Schätzung markiert.

Der Pack enthält Pfannengerichte, Suppen, Salate, Bowls, Nudeln, Polenta,
Pfannkuchen, Tacos und Reisblattrollen. Eigene Rezeptbilder sind noch nicht
hinterlegt; die App zeigt den vorgesehenen Platzhalter.

## Daten und Import

- `supabase/data/quick_dinners_20261210.json`: Rezepte und Zutatenidentitäten.
- `supabase/data/quick_dinner_nutrition_basis_20261210.json`: Nährwertbasis.
- `tool/build_quick_dinner_expansion.py`: reproduzierbare Erstellung.
- `supabase/migrations/202612100001_quick_dinner_coverage.sql`: additiver Import.

Der Import legt neue Rezepte und erforderliche Zutaten innerhalb einer
Transaktion an. Bestehende Namen, Rezeptdaten und Funktionen bleiben erhalten.
Wiederholung überspringt vorhandene stabile IDs; spätere Bearbeitungen,
Zurücknahmen und Papierkorbeinträge werden nicht überschrieben.
Namens- oder Zutatenkonflikte brechen den gesamten Import ab.

## Prüfungen

`node tool/test_quick_dinner_expansion.mjs` prüft die exakten Daten in einer
isolierten PostgreSQL-Testumgebung, unveränderte Bestandsrezepte und Funktionen,
Wiederholung, Erhalt späterer Bearbeitungen und vollständiges Rollback.

Der echte Dart-Planer wurde mit drei Ernährungsweisen, fünf Kochzeitstufen und
allen 64 Kombinationen der sechs Ausschlüsse ausgewertet. Gleichnamige
Rezeptvarianten zählen einmal. Alle 960 Kombinationen besitzen mindestens
32 unterschiedliche Abendessen. Alle 18 simulierten Vier-Wochen-Pläne füllen
28 Tage ohne wiederholte IDs oder Namen und halten die Vorgaben ein.

Der frisch gelesene öffentliche Katalog umfasst nach dem Live-Import
240 Rezepte, davon 214 Abendessen. Der Vergleich mit den geprüften Daten
bestätigt alle 32 neuen Einträge samt Zutatenmengen und den unveränderten
Bestand von 208 Rezepten. Nachweis: `build/quick-dinners-live-verification.json`.

Zusätzliche persönliche Abneigungen, ausgeblendete Rezepte, bestehender
Kochverlauf oder frei eingegebene Ausschlüsse sind keine allgemeine
Verfügbarkeitsgarantie. Budget und Live-Produktpreise wurden nicht geprüft.

Für eine erneute Live-Prüfung zunächst `tool/fetch_recipe_audit.ps1` ausführen,
dann `python tool/verify_quick_dinner_expansion.py`. Der ursprüngliche
Vorher-Schnappschuss und die geprüfte Planer-Auswertung müssen dafür vorliegen.
Den Generator nicht vor einem solchen Vergleich erneut ausführen, da er einen
neuen Vorher-Schnappschuss erstellt.

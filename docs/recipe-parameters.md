# Rezeptparameter und Funktionsabdeckung

Aktuelle Ergänzung vom 11.12.2026: Die [Einzelprüfung von 20 schnellen
Abendessen](quick-recipe-restriction-review.md) bestätigt nur belegte Angaben.
Unklare Fertigprodukte und unvollständige Allergenprofile bleiben ungeprüft.

Die anschließende [Rezeptpflege](recipe-enrichment.md) ergänzt die hier
festgestellten Lücken und bindet die bereits vorhandenen Nährwertspalten in die
App ein. Die folgenden Live-Zahlen dokumentieren den Ausgangsstand vor der Pflege.

Prüfung vom 07.12.2026: Rezeptmodell, öffentlicher und administrativer
Datenbankzugriff, beide Rezepteditoren, Import, gespeicherte Wochenpläne,
Offline-Kopien, Planung, Einkauf, Vorrat, Kochmodus und Gäste & Menüs.
Der öffentliche Supabase-Katalog wurde ausschließlich gelesen.

## Welche Funktion welche Daten verwendet

| Funktion | Rezeptdaten | Verhalten bei fehlenden Angaben |
|---|---|---|
| Rezeptdetails | Name, Gesamtzeit, Basisportionen, Zutaten und Schritte | Strukturelle Fehler werden in der Rezeptprüfung angezeigt. |
| Portionsberechnung, Einkauf, Vorratsverbrauch und Menübedarf | Stabile Zutaten-ID, Name, positive Menge, Einheit und Basisportionen | Ohne vergleichbare Einheit ist kein automatischer Vorratsabgleich möglich. |
| Suche und Kategoriefilter | Name, Zutatennamen und Kategorien | Kategorien werden nicht aus Ernährungsfreigaben abgeleitet. |
| Wochenplanung nach Gesamtzeit | Gesamtzeit in Minuten | Fehlende oder ungültige Grunddaten sperren automatische Vorschläge. |
| Limit aktiver Arbeitszeit | `active_minutes` | Unbekannte aktive Zeit schließt das Rezept bei einem aktiven Zeitlimit aus. |
| Abwechslung im Wochenplan | `primary_side`, `dish_type`, optional `main_ingredient` | Beilagen- und Gerichtsartwechsel sind nur teilweise prüfbar. `none` bedeutet ausdrücklich keine Hauptbeilage. |
| Gelernte Geschmackspräferenzen | `flavors`, `dish_type`, `main_ingredient` | Ohne gemeinsame Merkmale gibt es keinen daraus gelernten Geschmacksbonus. Direkte Bewertungen bleiben nutzbar. |
| Ernährungsweise und feste Ausschlüsse | `verified_diets`, `verified_allergens` | Ungeprüfte Daten bleiben unbekannt. Entsprechende automatische Vorschläge werden ausgeschlossen. Kategorien gelten nicht als Prüfung. |
| Budgetgewichtung | `cost_class` oder persönliche Kostenschätzung je Portion | Ohne beides neutrale Bewertung. Eine Kostenklasse liefert keinen Europreis. |
| Zutatenersatz | Zutaten-ID, Name, Menge, Einheit, Kategorien und vorhandene Prüfungen | Nur die vorhandenen begrenzten Austauschgruppen werden angeboten. |
| Kochschritte mit angepassten Mengen | Zutatenverknüpfungen (`step_key` und Verweise im Schritttext) | Zutatenkontext kann bei alten Rezepten anhand vollständiger Namen erkannt werden. Frei geschriebene Mengen werden nicht automatisch umgerechnet. |
| Timer-Vorschläge | Eine eindeutige Zeitspanne im jeweiligen Schritttext | Mehrere oder fehlende Zeitspannen ergeben keinen automatischen Vorschlag; manuelle Timer bleiben möglich. |
| Vorschläge für Menügänge | Kategorien für Vorspeise, Hauptspeise oder Dessert | Fehlende Einordnung begrenzt die Vorschläge. |
| Rezeptfoto | Optionale Bildadresse | Platzhalter; Planung und Einkauf funktionieren weiterhin. |
| Beliebte Rezepte | Aktuelle aggregierte Favoritenzahl | Keine erfundenen Zahlen. Der Wert wird berechnet und gehört nicht zu redaktionell einzutragenden Rezeptdaten. |

`preparation_method` wird erfasst, aus der Datenbank geladen und in Snapshots
erhalten. Die aktuelle Wochenplanung verwendet es noch nicht als eigenes
Auswahlkriterium. Eine fehlende dominante Hauptzutat ist beispielsweise bei
gleichwertigen Gemüsekomponenten zulässig; ein leeres Geschmacksprofil ist
ebenfalls kein struktureller Fehler.

Die Ernährungsprüfung unterstützt derzeit Vegetarisch und Vegan. Die sechs
angebotenen Allergenausschlüsse sind Milch, Eier, Erdnüsse, Schalenfrüchte,
Gluten und Soja. Das ist keine vollständige Allergenkennzeichnung.

## Zusätzliche Daten außerhalb des Rezepts

Der Menü-Kochzeitplan benötigt pro Gang und gewählter Portionenzahl ausdrücklich
bestätigte Vorbereitungs-, Gar- und Ruhezeiten, den Abstand zur Servierzeit,
Kochfeld/Ofenbedarf, nötige Aufmerksamkeit und gegebenenfalls einen Hinweis zur
Vorbereitung am Vortag. Diese Angaben gehören zum konkreten Menü. Ein
Rezeptwechsel oder eine andere Portionszahl macht eine erneute Prüfung nötig.
Gesamtzeit und aktive Arbeitszeit werden nicht in solche Phasen umgedeutet.
Personen, Kochfelder und Ofenplätze sind Eigenschaften der Küche des Anlasses.

Packungsgrößen und Einkaufsbereiche gehören zur Einkaufsverwaltung, Haltbarkeit
und Lagerort zum Vorrat. Bons, Ausgaben, Budget, Favoriten, Bewertungen,
Abneigungen und Haushaltsregeln sind Nutzer- beziehungsweise Haushaltsdaten.
Sie müssen nicht in jedes Katalogrezept kopiert werden.

Nährwerte, zeitgestempelte Händlerpreise, eine vollständige Allergenkennzeichnung
und verifizierte ernährungsmedizinische Angaben sind keine Funktionen des
gegenwärtigen Rezeptmodells. Eine Erweiterung dafür benötigt eigene Datenquellen
und ein erweitertes Schema.

## Live-Befund: 89 veröffentlichte Rezepte

| Merkmal | Rezepte mit Angabe |
|---|---:|
| Strukturell gültige Grunddaten und Zutatenverweise | 89 / 89 |
| Kategorien | 89 / 89 |
| Für den Vorratsabgleich vergleichbare Zutatenmengen | 89 / 89 |
| Hauptbeilage und Gerichtsart | 36 / 89 |
| Dominante Hauptzutat | 34 / 89 |
| Zubereitungsart | 36 / 89 |
| Aktive Arbeitszeit | 0 / 89 |
| Kostenklasse | 0 / 89 |
| Geprüfte Allergenangaben | 19 / 89 |
| Geprüfte Ernährungsangaben | 19 / 89 |
| Geschmacksmerkmale | 9 / 89 |
| Mindestens ein Schritt mit Zutatenverknüpfung | 19 / 89 |
| Mindestens ein eindeutiger Timer-Vorschlag | 57 / 89 |
| Bildadresse | 54 / 89 |

Eine bestandene Strukturprüfung bestätigt keine kulinarische Vollständigkeit.
Beispielsweise benötigt „Hähnchen mit Nudeln“ weiterhin eine fachliche Prüfung,
weil die hinterlegten Zutaten kein Hähnchen enthalten. „Thunfischsalat“ verwendet
die unspezifische Zutat „Fisch“. Der ungewöhnlich benannte Eintrag
„jannic wirs gefeuert“ hat nur eine sehr knappe Anleitung. Solche Inhalte werden
nicht automatisch ergänzt oder als geprüft gekennzeichnet.

Priorität für die Datenpflege: aktive Zeiten ergänzen, fehlende Beilagen und
Gerichtsarten einordnen, Ernährungs- und Allergenangaben nach Prüfung bestätigen
und nachvollziehbare Kostenklassen erfassen. Zutatenmengen in Schritten sollten
über „Zutat einfügen“ im Katalogeditor verknüpft werden.

## Korrekturen aus dieser Prüfung

- Persönliche Rezepte können dieselben sieben Planungsmerkmale wie der
  Katalogeditor erfassen. Vorhandene Merkmale, Bildadressen und Zutatenverweise
  bleiben beim erneuten Speichern erhalten.
- Persönliche Rezepte erhalten durch diese Felder keine redaktionellen
  Ernährungs- oder Allergenfreigaben. Auch importierte Rezepte bleiben ungeprüft.
- Beide Editoren prüfen aktive Arbeitszeit gegen die Gesamtzeit.
  Ungültige Zeiten, fehlende Zutaten-IDs und mehrdeutige Zutatenverweise werden
  von der Strukturprüfung erkannt.
- Die Rezeptverwaltung und die Prüfung aktueller Editoreingaben zeigen fehlende
  Angaben mit den Auswirkungen auf Planung, Budget und Vorratsabgleich an.
  Unvollständige Zusatzmerkmale sperren nicht das Speichern eines ansonsten
  gültigen Rezepts.
- „Naturtofu“ wird als Tofu erkannt. „Nudeln ohne Ei“ lösen keine widersprüchliche
  Vegan-Meldung mehr aus; zusätzlich enthaltene Eier werden weiter erkannt.

Es wurde keine Produktionsdatenbank geändert. Die Korrekturen benötigen keine
neue Migration; sie verwenden die bereits vorhandenen Rezeptfelder.

## Prüfung wiederholen

```powershell
.\tool\fetch_recipe_audit.ps1
dart run tool/audit_recipe_parameters.dart
flutter test test/recipe_parameter_coverage_test.dart test/recipe_quality_test.dart
```

Der Abruf verwendet nur den öffentlichen App-Key und lädt seitenweise.
Quelldaten und der Bericht je Rezept stehen anschließend unter
`build/recipe-audit-source.json` und `build/recipe-parameter-audit.json`.
Beide Dateien sind lokale Prüfartefakte und werden nicht eingecheckt.

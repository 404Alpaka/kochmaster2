# Überarbeitung der App

Der [sechsteilige Funktionsausbau vom 06.12.2026](next-functions.md) ergänzt
Bonbudget, Wochenvorlagen, vorbereiteten Web-Push, Offline-Bearbeitung,
Rezeptprüfung und native Anmeldelinks. Öffentliche Adresse, Server-Aktivierung
und physische Geräteprüfungen stehen noch aus; die erforderlichen Schritte sind
im verlinkten Dokument gesammelt.

Priorisierung aus der Analyse vom 25.11.2026:

1. Datenverwaltung: lokale Bereinigung, persönliche Cloud-Daten und Kontolöschung
   trennen; persönliche Daten einschließlich aller privaten Wochenpläne als Datei
   exportieren. Umsetzung und Aktivierung: [Datenverwaltung](data-management.md).
2. Restportionen und Haushaltsplanung: beim Reservieren für andere Kalenderwochen
   den aktiven privaten oder gemeinsamen Planspeicher verwenden. Im Code
   umgesetzt; Details und Tests: [Restportionenplanung](weekly-planner.md#restportionen-über-kalenderwochen-hinweg).
3. Mengenberechnung und Einkaufshäkchen vereinheitlichen. Im Code umgesetzt;
   Details und Tests: [Einheitliche Mengen](weekly-planner.md#einheitliche-mengen-und-einkaufshäkchen).
4. Offline-Nutzung und dauerhafte mobile Speicherung ausbauen. Im Code umgesetzt;
   Umfang, Abgleich und Web-Build: [Offline-Nutzung](offline.md).
5. Rezeptqualität und Veröffentlichungsprüfung verbessern. Der Ausbau vom
   05.12.2026 ergänzt 16 schnelle Tauschgerichte und drei gezielte Prüfungen
   bestehender Rezepte; Daten, Grenzen und Aktivierung: [Tauschgerichte](quick-swap-catalog.md).
   Eine allgemeine redaktionelle Veröffentlichungsprüfung bleibt ein eigener Schritt.
6. Synchronisierung und zusammengehörige Haushaltsänderungen absichern. Im Code
   umgesetzt: automatischer Haushaltsabgleich, Zusammenführen unabhängiger
   Änderungen, Vergleich bei Tageskonflikten und Rezeptmeldungen für alle
   Mitglieder. Umfang, Tests und Aktivierung: [Haushaltsabgleich](household-live.md).
7. Alltagstauglichen Einkauf mit Kategorien, Packungsgrößen und bestätigter
   Übernahme gekaufter Mengen in den Vorrat ausbauen. Im Code umgesetzt;
   die Überarbeitung vom 06.12.2026 ergänzt Mengenanzeigen, getrennte offene und
   erledigte Artikel sowie feste Einkaufsaktionen. Details: [Einkaufsliste](everyday-features.md#einkaufsliste).
   Die Vorratsseite ergänzt „Bald verbrauchen“, Lagerorte einschließlich Gefrierfach,
   schnelle Mengenänderung, Verbrauch mit Rückgängig und Rezepte mit genauen
   Fehlmengen. Details: [Vorratsübersicht](everyday-features.md#vorratsübersicht).
8. Planung, Vorrat, Einkauf und Kochmodus technisch entflechten. Erster Schritt:
   Der Kochmodus besitzt seinen eigenen Sitzungszustand in
   `lib/features/meal_planning/presentation/cooking_session.dart`; Planung,
   Vorrat und Einkauf werden schrittweise weiter entkoppelt.
9. **Wiederkehrende wöchentliche Einkäufe:** eine bearbeitbare Standardliste für
   Lebensmittel und Haushaltsartikel, die unabhängig vom Rezeptplan jede Woche
   gebraucht werden, beispielsweise sechs Bananen, ein Liter Milch oder Brot.
   Name, Menge und Einheit je Eintrag speichern; Einträge pausieren oder für eine
   einzelne Woche auslassen können. Die aktive Liste einmal je Kalenderwoche in
   den Einkauf übernehmen, ohne beim erneuten Öffnen Duplikate zu erzeugen.
   Mengen mit gleichem Rezeptbedarf zusammenführen und den Einkaufsstatus je
   Woche getrennt führen. Private und gemeinsame Haushaltslisten unterscheiden.

Weitere Produktthemen: echter Webseiten-Rezeptimport, eigene Mahlzeitenbereiche
für Frühstück und Mittagessen sowie situationsabhängige Aktionen auf der Startseite.

## Beauftragter Ausbau vom 02.12.2026

Die Punkte für wiederkehrende Einkäufe, gekaufte Mengen im Vorrat, Erinnerungen,
Rezept-Linkimport, Packungsgrößen und Haushaltswünsche sind im Projekt umgesetzt.
Aktivierung und Prüfungen: [Alltagserweiterungen](everyday-features.md).
Frühstück und Mittagessen sind ausdrücklich zurückgestellt.
Als nächster eigener Modus folgt [Gäste & Menüs](guest-menus.md): Anlass und Gäste
erfassen, mehrere Gänge auswählen und den gesamten Menübedarf einmalig einkaufen.

## Vorrat und Einkauf ab 14.12.2026

| Punkt | Funktion | Priorität | Stand |
| --- | --- | --- | --- |
| 3 | Haltbarkeitsverwaltung | Sehr hoch | Kalenderansicht im Vorrat |
| 4 | Automatische Verbrauchsbuchung erweitern | Hoch | Entnahme nach Datum und Rückgängig-Funktion |
| 5 | Einkaufsassistent | Hoch | Nachkauf anhand bestätigter Einkaufswochen und nutzbarer Vorräte |
| 6 | Persönliche KI-Rezeptempfehlungen | Hoch | Lokales Lernmodell für Zutaten und Kategorien |
| 7 | Preisvergleich zwischen Supermärkten | Hoch | Aktuelle Angebote von REWE und EDEKA je Artikel, kein vollständiger Normalpreisvergleich |

Über das Kalendersymbol im Vorrat lassen sich Artikel nach Datum gruppiert ansehen und einzelne Daten ergänzen, ändern oder entfernen. Die Schnellwahl übernimmt die vom Nutzer gewählte Anzahl an Kalendertagen. Die App schätzt keine Haltbarkeit aus dem Produktnamen. Für heute und die nächsten drei Tage gibt es einen direkten Einstieg in die Resteverwertung. Die Benachrichtigungseinstellungen bleiben über die Glocke erreichbar.

Beim Kochabschluss berücksichtigt Zutio zuerst die Packungen mit dem frühesten noch gültigen Datum. Bei gleichem Datum gilt die Reihenfolge im Vorrat. Undatierte Packungen folgen zuletzt. Die Verbrauchsmengen sind vor dem Speichern anpassbar. Die Aktion „Verbrauch rückgängig“ stellt nur die Vorratsmengen wieder her, sofern sich der Bestand und der Planungsbereich seitdem nicht geändert haben. Kochverlauf und aufgehobene Portionen bleiben erhalten.

### Nachkauf, Empfehlungen und Angebote

Der Einkaufsassistent berücksichtigt Käufe in mindestens drei verschiedenen Wochen. Für Bons schlägt die App bei eindeutig erkanntem Kaufdatum die zugehörige Woche vor. Die angezeigte Einkaufswoche kann auch ohne Budgetbuchung korrigiert werden. Frühere Buchungen bleiben unverändert. Einträge ohne Zutaten-ID werden über das Zutatenwörterbuch abgeglichen. Nicht mehr gültige Einträge zählen nicht mit. Unbekannte Mengen bei gültigem Bestand verhindern einen Nachkauf-Tipp für diesen Artikel.

Die persönlichen Rezeptideen kombinieren Vorrat und Fälligkeit mit einem lokalen logistischen Modell. Es lernt aus Zutaten und Kategorien favorisierter oder bewerteter Gerichte. Ändert sich das Feedback, berechnet die App die Gewichte beim nächsten Aufbau der Empfehlungen neu. Schlechte Bewertungen können verwandte Gerichte zurückstufen. Rezepte mit ein oder zwei Sternen bleiben selbst ausgeblendet. Die bisherigen Ernährungsregeln, Ausschlüsse und Haushaltsvorgaben gelten weiterhin.

Beim Vergleich für frische Tomaten akzeptiert Zutio bekannte Sorten und passende Zusätze zu Herkunft und Verpackung. Unbekannte Zusätze können dazu führen, dass ein Angebot ausgelassen wird. Die Berechnung verwendet verfügbare Angebotspreise für die nötige Anzahl ganzer Packungen.

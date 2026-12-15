# Zutio: Bediencheck vom 15. Dezember 2026

Ausgangsstand: `13c9825` plus die Änderungen für Einkaufsassistent, persönliche Rezeptideen und Angebotsvergleich. Getestet wurde eine isolierte Web-Demo mit erfundenem Vorrat, Wochenplan, Bewertungen und zwei Filialen.

| Reproduktion | Vorher | Änderung |
| --- | --- | --- |
| Start → Aktuelle Angebote → Angebote vergleichen | Der direkte Einstieg zeigte keinen Vergleich. | Der Vergleich ist direkt auf der Angebotsseite und auch aus der Einkaufsliste erreichbar. |
| Einkauf → „Vorrat berücksichtigen“ ausschalten → App neu laden | Der Schalter sprang wieder an; die Einkaufsmengen änderten sich. | Die Einstellung bleibt gespeichert und wird beim Laden wiederhergestellt. |
| Start → Aktuelle Angebote mit der Browser-Barrierefreiheitsstruktur prüfen | Die Karte wurde als Gruppe statt als Schaltfläche angekündigt. | Sie hat jetzt eine eindeutige Schaltflächenrolle, den Namen „Aktuelle Angebote“ und eine auslösbare Aktion. |
| Web-App öffnen, externe Schriftanfragen blockieren | Menütexte und einzelne Aktionen blieben leer, obwohl die Symbole zu sehen waren. | Die Oberfläche nutzt die mitgelieferte Schrift Hanken Grotesk. Im Wiederholungstest waren die Texte sichtbar. |
| Start → Persönliche Rezeptideen mit der Browser-Barrierefreiheitsstruktur prüfen | Das X hatte keine eindeutige Bezeichnung. | Die Schaltfläche heißt „Schließen“. |
| Einkauf → Angebote vergleichen → einen Artikel aufklappen | In der deutschen Ansicht standen das Ablaufdatum und der Zurück-Hinweis auf Englisch. | Die Ansicht verwendet deutsche Datumsangaben und „Zurück“. |

Außerdem korrigiert: „1 Zutat teilweise vorrätig“ wird im Singular angezeigt.

## Manuelle Prüfschritte

1. **Start → Aktuelle Angebote → Angebote vergleichen.** Zwei Filialen auswählen. Bei einer Zutatenmenge von 600 g ergeben zwei 500-g-Packungen à 1,49 € insgesamt 2,98 €. Eine 1.000-g-Packung à 2,49 € kostet 2,49 €. Fehlende Preise dürfen nicht wie 0 € wirken.
2. **Einkauf → Vorrat berücksichtigen.** Bei 150 g Bedarf und 100 g im Vorrat werden mit Schalter 50 g angezeigt, ohne Schalter 150 g. Einstellung nach einem Neustart kontrollieren.
3. **Einkauf → Einkaufsassistent.** Nach bestätigten Käufen in mindestens drei verschiedenen Wochen einen Nachkauf öffnen. „Abbrechen“ darf den Artikel nicht hinzufügen.
4. **Start → Persönliche Rezeptideen.** Nach einem Favoriten oder einer guten Bewertung den Grund prüfen und mit „Schließen“ zur Startseite zurückkehren.
5. **Plan → Jetzt kochen → Zurück zum Wochenplan.** Vor dem Start darf nichts als gekocht gespeichert oder vom Vorrat abgezogen werden.

Keine Produktivdaten verändert. Die native iPhone-App, eine echte Anmeldung und Livepreise über zwei Filialen sind nicht Teil dieses Tests.

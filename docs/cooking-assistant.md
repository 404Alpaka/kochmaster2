# Koch-Assistent

Das Chat-Symbol in der Kopfzeile der Startseite öffnet den Assistenten. Es
überdeckt keine Rezeptkarten. Er arbeitet mit einem eigenen lokalen Algorithmus. Für diese
Funktion werden keine externen KI-Dienste, Schlüssel oder neue Serverfunktionen
benötigt. Nachrichten werden nicht an einen KI-Anbieter übertragen.

## Gespräch und Rezeptauswahl

Der leere Gesprächsbereich bietet vier auswählbare Einstiege für Zutaten,
Vorrat, kurze Kochzeit und Kochen ohne Milch. Die Beispiele verwenden dieselbe
Gesprächslogik wie eine eigene Nachricht. Das Eingabefeld steht fest am unteren
Rand und bleibt bei geöffneter Tastatur erreichbar. Der Sendeknopf ist bei leerer
Nachricht deaktiviert. Verlauf, Filter und Rezeptfokus bleiben wie bisher lokal
gespeichert.

„Kartoffeln“ findet passende Katalogrezepte. „Keine Milch mehr“ ergänzt einen
fehlenden Artikel, während Kartoffeln als Wunsch erhalten bleiben. „Vegetarisch“,
„für 4 Personen“ und „höchstens 25 Minuten“ grenzen die Auswahl weiter ein.
„Milch habe ich doch wieder“ hebt die fehlende Milch auf. „Lieber Reis“ wechselt
die Hauptzutat und behält andere Wünsche bei. Sichtbare Filter lassen sich löschen.

Ein Zutatenwörterbuch mit eindeutiger Korrektur kleiner Tippfehler erkennt etwa
„Karoffeln“. Wortgrenzen verhindern, dass Reis als Ei oder Kokosmilch als Milch
behandelt wird. Komplexe oder unbekannte Aussagen lösen eine Rückfrage aus.
Die Eingabe von Allergien ändert keine gespeicherten Regeln; diese werden im
Profil gepflegt und gelten zusätzlich zu den Gesprächswünschen.

Treffer erfüllen alle gewünschten Zutaten und enthalten keine im Gespräch
ausgeschlossenen Zutaten. Danach zählen auf Wunsch vorhandene Vorräte,
persönliche Favoriten und Kochzeit. Abgelaufene Vorräte werden vor dem Abgleich
entfernt. „Aus meinem Vorrat“ priorisiert vorhandene Mengen, verspricht aber
keine vollständige Vorratsdeckung. Die Portionen gehen in die Rezeptansicht über.

## Neue Ideen und Varianten

Neue Ideen stammen aus festen Kochvorlagen mit Zutatenmengen und Schritten:
Kartoffel-, Nudel- und Reispfannen sowie Kartoffelsuppe und Ofenkartoffeln.
Weitere Vorlagen und Austauschregeln können gezielt ergänzt werden.
Der Algorithmus erfindet keine beliebigen Gerichte außerhalb dieser Vorlagen.

Eine Milch-Variante ist für Suppen und Püree mit Wasser möglich. Für andere
Milchgerichte wird Haferdrink nur verwendet, wenn er ausdrücklich genannt wurde
oder im nicht abgelaufenen Vorrat steht. Fehlt eine passende Austauschregel,
fragt der Assistent nach einer anderen Auswahl. Er ersetzt Zutaten nicht
pauschal und übernimmt keine geprüften Allergenangaben auf veränderte Rezepte.

„Entwurf prüfen“ öffnet den vorhandenen Rezepteditor. Erst die bestätigte
Speicherung legt ein persönliches Rezept an. Der Katalog und vorhandene
Wochenpläne werden durch das Gespräch nicht verändert. Bei festen Ausschlüssen
werden unkontrollierte Entwürfe unterdrückt und nur nach den bestehenden Regeln
geeignete Katalogrezepte angeboten. Eine begrenzte pflanzliche Vorlage erhält
ebenfalls keine redaktionelle Freigabe beim Speichern.

## Verlauf und Datenschutz

Die letzten zwölf Gesprächsschritte und ihre Wünsche bleiben auf diesem Gerät
gespeichert, getrennt nach Supabase-Projekt, Benutzer und privatem/Haushaltsbereich.
Der Verlauf wird nicht mit anderen Haushaltsmitgliedern geteilt. Veränderte
Verfügbarkeit im Gespräch verändert den tatsächlichen Vorrat nicht.

„Neues Gespräch“ entfernt den lokalen Verlauf des aktuellen Bereichs nach
Bestätigung. Die Datenverwaltung entfernt bei lokaler Bereinigung die Chats
dieses Kontos und ergänzt eigene lokale Chats im Datenexport. Nach einem
Kontowechsel wird ein noch geöffneter Chat geschlossen.

## Prüfungen

`flutter test test/cooking_assistant_test.dart` prüft Gesprächsfolgen, Tippfehler,
Negation, Portionen, Zeit, Ernährung, Vorlage und Varianten, Zutatenreferenzen,
feste Ausschlüsse, Verlauf, die Position des Symbols auf 320/390/1280 Pixeln
sowie die Bedienung bei geöffneter Bildschirmtastatur.

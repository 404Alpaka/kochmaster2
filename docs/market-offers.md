# Marktangebote im Einkauf

Im Bereich **Einkauf** wechseln Nutzer zwischen **Einkaufsliste** und
**Angebote**. Unter **Märkte wählen** lassen sich bis zu sechs konkrete Filialen
merken. Die Suche nimmt PLZ, Ort oder Marktname an. Ohne eingerichtete Quelle
bleiben die offiziellen Marktsuchen und das Merken einer Filiale über ihren
offiziellen Link erreichbar. Es werden keine Beispielpreise als Liveangebote
angezeigt.

Angebote lassen sich nach Markt, Kategorie, Suchtext, passender Zutat und
App-Bedingung filtern. Der Originalprospekt und die Quelle bleiben erreichbar.
Preis, Packungsinhalt, Grundpreis, Markt und Gültigkeit werden getrennt geführt;
Bonusguthaben senkt den angezeigten Kaufpreis nicht.

## Produktauswahl und Mengen

Zuordnungen sind Vorschläge mit enger Produktidentität. Tomatensuppe und Ketchup
gelten nicht als frische Tomaten, Haferdrink nicht als Kuhmilch. Unbekannte
Packungsinhalte, lose Ware zum Gewichtspreis, Variantenbereiche und Mehrfachpackungen werden nicht automatisch
umgerechnet. Es wird keine Allergeneignung aus dem Produktnamen abgeleitet.
Vor der Übernahme bestätigt der Nutzer Produktvariante und Packungsinhalt;
App-Angebote weisen dabei auf die Bedingung hin.

Eine Auswahl übernimmt die Packungsgröße in den vorhandenen Einkaufsablauf.
600 g Bedarf und 500 g je Packung ergeben zwei Packungen und 400 g Rest. Der
Preis zählt ganze Packungen. Die Bestandsübernahme erfolgt weiterhin erst im
vorhandenen Ablauf **Einkauf abschließen**. Gekaufte Positionen lassen sich nicht
nachträglich über die Angebotsauswahl ändern.

Preise werden nur für ausdrücklich gewählte Produkte summiert. Eine Anzeige wie
„1 von 2 Artikeln mit Angebotspreis“ macht die Abdeckung sichtbar. Das ist kein
vollständiger Warenkorbvergleich. Fehlende Preise werden nicht geschätzt.
Veraltete Daten (älter als 48 Stunden), abgelaufene Angebote, entfernte Märkte
und inzwischen geänderte Produktpreise werden nicht weiter berechnet.

Marktfavoriten, geladene Angebote und Produktauswahlen liegen je Konto/Gast auf
diesem Gerät; die Produktauswahl ist zusätzlich je Haushalt und Kalenderwoche
getrennt. Die Packungsgrößen nutzen die bereits vorhandene Synchronisierung.
Beim Löschen lokaler Kontokopien wird auch der Angebotszustand entfernt.
Marktfavoriten und Produktauswahlen sind im Datenexport enthalten.
Geräteübergreifende Marktfavoriten sind ein weiterer Ausbauschritt.

## Wochenplan nach REWE-Angeboten

Beim Erstellen oder Ändern der Essenspräferenzen lässt sich **Nach
REWE-Angeboten planen** einschalten. Eine konkrete REWE-Filiale und der
Einkaufstag werden gewählt. App-Angebote sind für die automatische Bewertung
standardmäßig ausgeschaltet und benötigen eine ausdrückliche Auswahl. Die
Angebotsübersicht im Einkauf besitzt zusätzlich den Einstieg **Wochenplan nach
REWE-Angeboten**. Das Ergebnis ist ein Entwurf, der vor dem Speichern geprüft
und übernommen wird.

Feste Ausschlüsse, geprüfte Ernährungsregeln, Kochzeit, Abneigungen und die
Wiederholungspause gelten weiterhin. Unter den geeigneten Rezepten bevorzugt
der Planer Zutaten mit passenden REWE-Angeboten. Salz, Pfeffer, Wasser und Öl
allein geben keinen Angebotsbonus. Verwendbare Vorräte werden mengenmäßig und
in der Reihenfolge der Kochtage einmalig abgezogen. Packungen können zwischen
mehreren Gerichten geteilt werden; ein kleinerer Einzelpreis pro Packung wird
gegen den tatsächlichen Kaufbedarf gerechnet.

Der Vorschlag zeigt passende REWE-Produkte pro Gericht und eine gemeinsame
Aufstellung von Packungen, Restmengen und bekannten Einkaufskosten. Diese
Aufstellung berücksichtigt die tatsächlichen Einkaufsmengen des Entwurfs und
wird nach Änderungen neu berechnet. Fehlende Preise bleiben offen. Es gibt
keine Zusage, dass der gesamte Plan das günstigste mögliche Ergebnis oder das
vollständige Wochenbudget erreicht. Bonusguthaben wird nicht als Preisnachlass
abgezogen und persönliche Coupons werden nicht aktiviert.

Es zählen ausschließlich frische Daten der gewählten Filiale, die am
Einkaufstag gültig sind. Zutaten für Gerichte vor diesem Einkaufstag werden
nicht mit späteren Einkäufen bepreist. Fehlende oder abgelaufene Angebote führen
zu einem normal geplanten Vorschlag mit einem sichtbaren Hinweis. Die normale
Wochenplanung bleibt bei ausgeschalteter Option unverändert. Die Einstellungen
werden lokal je Konto gespeichert und beim lokalen Datenexport bzw. Löschen
berücksichtigt.

## Server einrichten

Die Flutter-App ruft ausschließlich die Supabase Edge Function `market-offers`
auf. Händler- oder Anbieter-Schlüssel gehören nicht in die Flutter-Konfiguration.

1. Die Migration `supabase/migrations/202612080001_market_offer_cache.sql` in der
   vorgesehenen Supabase-Datenbank anwenden. Die Cache-Tabelle ist per RLS und
   Berechtigungen ausschließlich dem Server zugänglich.
2. Die Funktion mit `supabase functions deploy market-offers` bereitstellen.
   `supabase/config.toml` enthält den öffentlichen Lese-Endpunkt. Er begrenzt
   Eingaben, fremde Zieladressen und Anfragen je IP im laufenden Serverprozess.
3. Die gewünschten Quellen über Supabase Secrets konfigurieren. Für die
   lokale CLI kann eine ignorierte Datei `.env.market-offers` verwendet werden:

   ```dotenv
   APISH_KEY=...
   APIFY_TOKEN=...
   EDEKA_TASK_ID=...
   ```

   Danach `supabase secrets set --env-file .env.market-offers` ausführen.
   Ein REWE-Schlüssel und eine EDEKA-Quelle können unabhängig aktiviert werden.

### REWE

[API.SH](https://api.sh/docs/rewe-offers) liefert `/rewe/v1/markets` und
`/rewe/v1/offers`. Der Adapter liest alle Folgeseiten, prüft die zurückgelieferte
Markt-ID und dedupliziert identische Angebote aus mehreren Kategorien. Unbekannte
Gültigkeitsdaten werden nicht als aktuelle Preise übernommen. Ein Abbruch der
Seitennavigation oder unlesbare Datensätze kennzeichnen die Übersicht als
möglicherweise unvollständig. Ein API-Key ist erforderlich; ohne Key antwortet
die Funktion mit dem verständlichen Zustand `not_configured`.

### EDEKA

Vorbereitet ist das dokumentierte Datenformat des
[EDEKA-Actors auf Apify](https://apify.com/blackfalcondata/edeka-de-scraper).
Eine **eigene Actor-Task** auf die gewünschten Filial-URLs beschränken, `query`
auf `*`, `maxResults` auf `0` und `incrementalMode` auf `false` setzen. Das liefert
einen vollständigen Datenstand des gewählten Abrufs statt ausschließlich
geänderter Zeilen. Die Task zunächst erfolgreich ausführen und ihre ID als
`EDEKA_TASK_ID` hinterlegen. Ein eventuell gewünschter regelmäßiger Abruf wird
beim Anbieter für diese Task eingerichtet. Der App-Server liest ausschließlich
den Datensatz des letzten erfolgreichen Laufs und startet keine kostenpflichtigen
Actor-Läufe durch Nutzeraktionen.

Alternativ ist ein fester Datensatz über `EDEKA_DATASET_ID` möglich. Dieser muss
nach einem neuen Export ersetzt werden; eine Task-ID hat Vorrang. Benötigt wird
zusätzlich `APIFY_TOKEN`. Die Suche umfasst nur Märkte in diesem Datensatz.
Die sechsstellige `marketShortId` (einschließlich führender Nullen) ist der
Marktschlüssel; `marketId` und GLN sind keine Ersatzwerte. `scrapedAt`,
`validFrom`, `validTo`, `isAppOffer`, `offerUrl` und der Markt werden ausgewertet.
Die Vollständigkeit des Prospekts bleibt ausdrücklich unbestätigt.

Die Datenquellen wurden anhand ihrer Dokumentation implementiert. Am 08.12.2026
wurden REWE-Marktsuche und alle gelieferten Folgeseiten für die Testfiliale
1940281 in Köln mit einem API.SH-Zugang erfolgreich abgerufen: 193 eingelesene
Angebote für 07.–13.12.2026. Die Quelle wurde dabei weiterhin als möglicherweise
unvollständig gekennzeichnet. Die Testfiliale ist keine gespeicherte Nutzerwahl.
Der begrenzte Verbindungstest ist mit `node tool/check_market_offers_live.mjs
50667 --offers` wiederholbar; er liest den Schlüssel aus `.env.market-offers`,
gibt ihn nicht aus und führt höchstens acht API-Aufrufe aus.

Vor dem Produktivbetrieb sind die REWE-Daten gegen den Originalprospekt der
gewählten Filiale abzugleichen. Der EDEKA-Liveabruf ist mangels Anbieterzugang
noch nicht geprüft. Die Oberfläche bietet bis zur serverseitigen Freischaltung
eine klare Verfügbarkeitsanzeige und Links zu den Originalquellen.

## Aktualisierung und Prüfungen

Am 08.12.2026 wurden der Angebotscache und die Funktion `market-offers` im
App-Projekt bereitgestellt und der vorhandene API.SH-Schlüssel serverseitig
hinterlegt. Der Statusendpunkt wurde mit HTTP 200 und aktivierter REWE-Quelle
geprüft. Dabei wurden keine erneuten Angebote oder Produkte beim Anbieter
abgerufen. EDEKA besitzt weiterhin keinen eingerichteten Anbieterzugang.
Der zusätzliche Normalpreiskatalog und sein noch fehlender Reef-Schlüssel sind
in [rewe-catalog.md](rewe-catalog.md) beschrieben.

Die Funktion hält Suchergebnisse sieben Tage und Angebote bis zu 24 Stunden im
gemeinsamen Datenbankcache. Endet der Angebotszeitraum früher, endet auch die
Wiederverwendung am Tageswechsel in Deutschland. Ein leerer oder bereits
abgelaufener Angebotsstand wird höchstens eine Stunde wiederverwendet.
Datenbanksperren bündeln gleichzeitige Abrufe auch über mehrere Serverprozesse.
Nach sieben Tagen werden alte Einträge bei weiteren Schreibzugriffen entfernt.
Der Client lädt beim Öffnen der Angebotsansicht nach sechs Stunden den
gespeicherten Serverstand neu und bietet zusätzlich **Aktualisieren**. Das löst
innerhalb der Cachefrist keinen erneuten Anbieterabruf aus. Ohne Verbindung
bleibt der geladene Stand sichtbar; Preisberechnungen verwenden nur frische,
gültige Daten. Weitere Einzelheiten: [gemeinsamer Anbietercache](rewe-catalog.md#gemeinsamer-anbietercache).

Die Tests liegen in `test/market_offers_test.dart`,
`test/market_offers_flow_test.dart` und `tool/test_market_offers.mjs`. Sie prüfen
Packungskosten, Einheiten, Ablaufzeiten, Marktgrenzen, App-Preise, Cache,
Kontotrennung, Preisänderungen, Einrichtungszustand und den Einkaufsablauf bei
320, 390 und 1280 px einschließlich vergrößerter Schrift.
Die Angebotsplanung wird zusätzlich durch `test/rewe_planning_test.dart` und
`test/rewe_planning_flow_test.dart` geprüft: Angebotsbevorzugung, feste Regeln,
gemeinsame Packungen, Restmengen, Vorratsverbrauch, Gültigkeit am Einkaufstag,
App-Bedingungen, offene Preise und der vollständige Weg zum Wochenvorschlag.

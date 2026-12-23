# REWE-Katalog und Preisplanung

Kunden wählen unter **Einkauf → Märkte, Preise & Angebote → REWE-Produktkatalog & Normalpreise** ihre Filiale
per PLZ oder Ort und anschließend Abhol- oder Lieferservice. Die Filiale ist
nicht fest im Code hinterlegt. Vorhandene Kataloge werden geteilt und sind auch
für Gäste lesbar. Ein angemeldeter Kunde kann für seine Filiale einen Import
anfordern; er benötigt dafür keinen Anbieter-Schlüssel. Ein neuer Import ist
ein Hintergrundauftrag und blockiert die normale Wochenplanung nicht.

Unter **Rezeptzutat zuordnen** stehen die Zutaten der geladenen Rezepte zur
Auswahl. Suchrelevanz allein gibt keine Produktzuordnung frei. Kunden prüfen
Produktart, Packungsinhalt und Zutaten und bestätigen passende Zuordnungen für
ihr Konto auf diesem Gerät. Bei einer Änderung an Produktidentität, Packung,
Zutaten, Allergenen oder Ernährungsangaben verliert diese Freigabe ihre Wirkung.
Der lokale Datenexport und das Löschen lokaler Kontokopien umfassen die Auswahl.
Global geprüfte Zuordnungen lassen sich durch den Betreiber importieren.

## Preisberechnung

In den Essenspräferenzen wird zusätzlich **Normalpreise und Angebote aus dem
Produktkatalog** eingeschaltet. Die ausgewählte Filiale und der Service sind
verbindliche Grenzen. Preise aus einer anderen Filiale oder einem anderen
Service bleiben als Referenz sichtbar, gelangen aber nicht in die Berechnung.
Onlineshop- und gedruckte Prospektpreise werden in diesem Modus nicht vermischt.

Für ein bestätigtes Produkt wird ein Angebot nur innerhalb seines belegten
Zeitraums und bei erfüllter App-Auswahl verwendet. Andernfalls gilt der getrennt
gespeicherte Normalpreis. Ohne Normalpreis und belegten Angebotszeitraum bleibt
der Preis offen. Aktionspreise benötigen eine höchstens 48 Stunden alte Beobachtung. Ältere Normalpreise sind je nach Warengruppe befristete Schätzungen, siehe [Normalpreise](normalpreise.md). Das Datum der ursprünglichen Beobachtung bleibt auch bei erneutem
Veröffentlichen erhalten. Künftige Einkaufspreise sind ausdrücklich Schätzungen.

Der Planer berücksichtigt gemeinsame Packungen, Portionen und einmalig
zugeteilte, am Kochtag verwendbare Vorräte. Auch verschiedene Zutatenkennungen,
die für dasselbe Produkt bestätigt wurden, können sich eine Packung teilen.
Unbekannte Preise werden nicht als kostenlose Zutaten bewertet. Warenwert,
bekanntes Pfand, Preisabdeckung, Normalpreisersparnis und offene Beträge werden
getrennt angezeigt. Ein vollständiger Budgetvergleich benötigt Preise für alle
Zutaten und bekannte Pfandbeträge. Die Vorschlagssuche ist eine Heuristik und
garantiert kein mathematisch günstigstes Menü. Feste Rezeptregeln gelten weiter.
Eigene Rezeptkostenschätzungen bleiben gespeichert; sie werden nicht mit
Produktpreisen überschrieben. Bei verwendbaren Katalogpreisen hat die konkrete
Packungsberechnung Vorrang. Ein bestätigter Wochenplan wird durch neue Preise
nicht selbständig in andere Gerichte geändert.

## Datenquellen

* API.SH: `search` und `product`, mit vorhandenem `APISH_KEY`. Der dokumentierte
  Produktabruf erlaubt keine Auswahl der Preisfiliale. `price_market` und
  `price_service` werden deshalb geprüft. Fremde Preise sind Referenzen.
* ReefAPI: optional `REEF_KEY`. `search`, `category` und `product` erhalten
  ausdrücklich die gewählte `market_id` und `service`. Eine abweichend bediente
  Filiale wird ebenfalls ausgeschlossen. Dieser Adapter ist anhand der
  Dokumentation und isolierter Antworttests umgesetzt; ein Reef-Livezugang ist
  in diesem Projekt noch nicht eingerichtet.

Quellen: [API.SH Suche](https://api.sh/docs/rewe-search),
[API.SH Produkt](https://api.sh/docs/rewe-product),
[ReefAPI Parameter](https://reefapi.com/docs/rewe).
Es werden öffentliche Produktdaten gelesen, keine Bestellungen ausgeführt und
keine Kundenzugangsdaten oder privaten App-Zertifikate verwendet.

## Gemeinsamer Anbietercache

Seit 09.12.2026 speichert `market_provider_cache` erfolgreiche Anbieterantworten
dauerhaft serverseitig. Alle Kunden und Importaufträge verwenden diesen
gemeinsamen Stand. Wiederholte Anfragen und Serverneustarts lösen innerhalb der
jeweiligen Frist keine erneuten Anbieteraufrufe aus:

| Daten | Wiederverwendung |
| --- | --- |
| Produktsuche, Kategorien und Marktsuche | sieben Tage |
| Produktdetails mit Preisen | 24 Stunden |
| Wochenangebote | bis 24 Stunden, spätestens bis Angebotsende in Deutschland |
| Nicht gefundenes Produkt | eine Stunde |

Die dauerhaften Produkt- und Zutatenzuordnungen sowie die Preishistorie bleiben
darüber hinaus erhalten. Die Fristen betreffen den erneuten Abruf. Ursprüngliche
Beobachtungszeiten werden nicht auf das Datum eines Cachetreffers umgeschrieben;
bei Aktionen gelten weiterhin die Frist von 48 Stunden und der belegte Angebotszeitraum.
Abgelaufene oder fehlgeschlagene Abrufe werden nicht als frische Preise verkauft.

Der Schlüssel enthält Anbieter, Endpunkt und normalisierte Abfrageparameter.
Bei filialbezogenen Endpunkten gehören Markt und Service dazu. API.SH-Abfragen,
die selbst keine Filialauswahl unterstützen, können national gemeinsam genutzt
werden; der tatsächlich gelieferte Preismarkt bleibt erhalten und wird weiterhin
gegen die gewählte Filiale geprüft. Es findet keine Übertragung fremder Preise
auf eine Kundenfiliale statt. Schlüssel und Zugangsdaten gelangen nicht in den
Cache. RLS und Berechtigungen beschränken den Zugriff auf den Server.

Ein zeitlich begrenzter Datenbank-Lease erlaubt pro Anfrage nur einen
gleichzeitigen Anbieterabruf. Andere Server warten auf dessen Ergebnis. Fehler
geben die Sperre frei; ein überholter Abruf darf einen neueren Stand nicht
überschreiben. Bei einem Ausfall des gemeinsamen Caches werden keine zusätzlichen
kostenpflichtigen Abrufe als Ausweichweg gestartet. Importzähler zählen nur
tatsächliche Anbieteraufrufe. Viele Cachetreffer werden in begrenzten Abschnitten
verarbeitet, damit der Worker seinen Fortschritt weiterhin speichern kann.

Die Migration `202612090001_market_provider_cache.sql` ist zusätzlich zu den
Katalogmigrationen erforderlich. Sie wurde am 09.12.2026 angewendet und die drei
betroffenen Funktionen wurden aktualisiert. Sperren, Ablauf, Speichern, negative
Treffer und Zugriffsrechte wurden in einer zurückgerollten Datenbanktransaktion
geprüft. `node --test tool/test_provider_cache.mjs tool/test_rewe_catalog.mjs
tool/test_market_offers.mjs` prüft Wiederverwendung nach Neustarts, gleichzeitige
Anfragen, Zeitgrenzen, Marktabgrenzung und Importfortsetzungen ohne neue
Anbieteraufrufe. Dabei werden keine kostenpflichtigen Liveabfragen ausgeführt.

Das Betreiberwerkzeug nutzt bei vorhandenem Supabase-Serverzugang ebenfalls den
gemeinsamen Cache. Andernfalls bleiben Antworten mit ihren Ablaufzeiten im
lokalen Checkpoint erhalten; dessen Antwortcache ist auf acht MB begrenzt.

## Serveraktivierung

Vorbereitet ist außerdem `tool/deploy_rewe_catalog.ps1`. Ohne Parameter prüft
es nur lokale Voraussetzungen und liest die Projektkennung aus der öffentlichen
App-Konfiguration. Es führt dabei keine Netzwerkaufrufe aus und gibt keine
Schlüssel aus. Für ein anderes Projekt `-ProjectRef` angeben.

```powershell
npx supabase login
# REEF_KEY lokal in .env.market-offers ergänzen.
./tool/deploy_rewe_catalog.ps1
./tool/deploy_rewe_catalog.ps1 -Deploy
```

`-Deploy` prüft den angemeldeten Projektzugriff, setzt ausschließlich die
Katalog-Secrets und stellt genau die beiden Katalogfunktionen über die
serverseitige CLI-Bündelung bereit. Docker wird dafür nicht benötigt. Es führt
keinen allgemeinen Datenbank-Push aus. Die exakte Migration wird separat einmal
angewendet; danach folgt die erzeugte private Datei
`build/rewe-catalog-activation/activate.sql` im SQL Editor. Diese enthält den
Worker-Schlüssel für Vault und darf nicht weitergegeben oder eingecheckt werden.
Die nachfolgenden Schritte beschreiben denselben Ablauf für manuelle Einrichtung.

Mit `-Deploy -StageOnly` lässt sich die Infrastruktur ohne Reef-Schlüssel
bereitstellen. Neue Importe bleiben dabei deaktiviert; die erzeugte
Vault-/Cron-Datei setzt auch die beiden Zeitpläne über `cron.alter_job` auf
inaktiv. `-IncludeOffers` stellt zusätzlich die bestehende Funktion
`market-offers` bereit. Nach Ergänzen von `REEF_KEY` wird ohne `-StageOnly`
bereitgestellt und die erzeugte Aktivierungsdatei erneut angewendet. Der Helfer
bestätigt die bereits angeforderten Änderungen gegenüber der aktuellen CLI mit
`--yes` und übergibt Secrets ausschließlich über eine temporäre Datei.

1. `supabase/migrations/202612080002_rewe_catalog.sql` und anschließend
   `supabase/migrations/202612090001_market_provider_cache.sql` nach den bestehenden
   Migrationen anwenden. Produkte, Preisverlauf, Zuordnungen, veröffentlichte
   Stände und Importaufträge haben RLS und sind nur für `service_role` schreibbar.
2. `supabase functions deploy rewe-catalog` und
   `supabase functions deploy rewe-catalog-worker` ausführen.
3. Einmalig als Betreiber Secrets hinterlegen: `APISH_KEY`, für beliebige
   filialgenaue Onlinepreise zusätzlich `REEF_KEY`, einen zufälligen langen
   `REWE_CATALOG_WORKER_SECRET` und `REWE_CATALOG_IMPORT_ENABLED=true`.
   Schlüssel bleiben ausschließlich auf dem Server bzw. in ignorierten lokalen
   Umgebungsdateien. Kunden hinterlegen keine Schlüssel.
4. Im Supabase Vault die Werte `rewe_catalog_project_url` (Projekt-URL ohne
   abschließenden Schrägstrich) und `rewe_catalog_worker_secret` anlegen. Letzterer
   muss dem Edge-Function-Secret entsprechen. Dann einmal
   `tool/setup_rewe_catalog_cron.sql` im SQL Editor ausführen. Der Worker wird
   jede Minute angestoßen; alte Kataloge werden nachts zur Aktualisierung
   vorgemerkt. Ohne diese Einrichtung bleiben neue Aufträge wartend.

Die Startgrenzen betragen höchstens zwei neue Filialaufträge je Konto und zehn
insgesamt je 24 Stunden, einen aktiven Auftrag pro Filiale/Service und höchstens
1.000 Anbieteranfragen je Auftrag. Gemeinsame Filialen erzeugen keinen Auftrag
pro Kunde. Der Worker bearbeitet höchstens acht Anfragen pro Aufruf und prüft
zwischen Anfragen eine Laufzeitgrenze. Nach drei fehlgeschlagenen Versuchen wird
der Auftrag als unterbrochen angezeigt. Der vorherige veröffentlichte Stand
bleibt erhalten. Erste erfolgreiche Produkte eines neuen Markts werden bereits
während des Imports als Teilstand lesbar. Preise alterer vollständiger Stände
werden bei einer Aktualisierung erst nach erfolgreichem Abschluss ersetzt.

Der automatische Startimport berücksichtigt für jede vorhandene Datenbankzutat
die ersten vier Kandidaten der ersten Suchseite. Er ist ausdrücklich ein
Teilbestand, kein Vollständigkeitsnachweis für das Filialsortiment. Der
abfragbare Umfang und das Tageslimit sollten an Anbieterbudget und Betrieb
angepasst werden. Ganze Kategorien können über das Betreiberwerkzeug folgen.

## Betreiberwerkzeug / größere Kataloge

`node tool/sync_rewe_catalog.mjs --market MARKT_ID` zeigt ohne Netzwerkaufrufe
den Importplan und die Abrufgrenzen. `--run` führt einen begrenzten Abschnitt aus;
derselbe Aufruf setzt den gespeicherten Fortschritt fort. Beispiele:

```powershell
node tool/sync_rewe_catalog.mjs --market 3200008 --provider reef --service pickup --run --max-requests 40
node tool/sync_rewe_catalog.mjs --market 3200008 --provider reef --all-categories --fresh --run --max-requests 40
node tool/sync_rewe_catalog.mjs --market 3200008 --provider reef --refresh-prices --run --max-requests 40
```

Die Beispiel-ID ist keine voreingestellte Kundenfiliale. `--categories slug,...`
grenzt einen Kategorienimport ein; `--all-categories` fragt die Hauptkategorien
der gewählten Filiale ab und folgt ihren Produktseiten. Dubletten werden anhand
der Produktnummer zusammengeführt. Begrenzte oder von der Quelle gekappte
Ergebnisse bleiben als unvollständig markiert. `--max-products` (höchstens
10.000) und `--max-total-requests` begrenzen den gesamten Auftrag. Der Default
liegt bei 2.000 Produkten und 6.000 Anfragen, **nicht** bei einem unbegrenzten
Scrapinglauf. Automatische Kundenvorgänge verwenden die engeren Workergrenzen.

Zwischenstände liegen unter `build/rewe-catalog/` und enthalten keine Schlüssel.
Die `.review.json` enthält vorgeschlagene Zuordnungen und deren Fingerabdruck.
Geprüfte Einträge können auf `approved` gesetzt und mit `--reviews DATEI`
eingelesen werden. `--publish` veröffentlicht den Stand mit `SUPABASE_URL` und
`SUPABASE_SERVICE_ROLE_KEY` atomar in der Datenbank. Preisbeobachtungen werden
angehängt; bestehende Historie wird nicht überschrieben. Ein fehlgeschlagener
Import oder eine fehlgeschlagene Veröffentlichung ersetzt keinen bestehenden
Stand. Die Erneuerung mittels `--refresh-prices` beginnt einen neuen Preisabruf
für bekannte Produkte; zum Fortsetzen anschließend dieses Flag weglassen.

## Prüfung und verbleibende Aktivierung

`node --test tool/test_rewe_catalog.mjs` prüft Importgrenzen, Fortsetzung,
Seitennavigation, Dubletten, beide Transportadapter, Quellenzeit, Marktabgrenzung,
Zuordnungsfreigabe und getrennte Lese-/Importrechte. Die Flutter-Tests
`rewe_catalog_test.dart` und `rewe_catalog_flow_test.dart` prüfen Preiswechsel,
Allergenregeln, Packungen, Vorrat, Preisabdeckung und die Bedienung bei 320/1280 px.

Am 08.12.2026 wurden nach der lokalen Supabase-Anmeldung die beiden gezielten
Migrationen atomar im App-Projekt angewendet und `market-offers`, `rewe-catalog`
sowie `rewe-catalog-worker` bereitgestellt. Der vorhandene API.SH-Schlüssel ist
serverseitig konfiguriert. Angebotsstatus und Katalog-Leseendpunkt antworteten
mit HTTP 200; der Worker wies Anfragen ohne sein Geheimnis mit HTTP 401 ab.
RLS, fehlende direkte Browserrechte und die serverseitigen Zugriffsrechte wurden
auf der Datenbank geprüft. Veröffentlichung, Preisverlaufs-Deduplizierung und
Auftragsübernahme wurden zusätzlich in einer vollständig zurückgerollten
Transaktion geprüft; es blieben keine Testprodukte, Teststände oder Testaufträge.

Vault und die beiden Zeitpläne sind angelegt. Da `REEF_KEY` weiterhin fehlt,
stehen `REWE_CATALOG_IMPORT_ENABLED` und die Zeitpläne auf deaktiviert. Es wurde
kein Produktimport beim Anbieter gestartet. Nach Hinterlegen dieses einen
Betreiberschlüssels müssen Importfreigabe und Zeitpläne eingeschaltet werden.
Der Reef-Liveabgleich und die erste tatsächliche Katalogbefüllung sind noch offen.

## Automatischer Import in den Bonkatalog

Nach der Produktmigration führt `supabase/migrations/202612140002_rewe_retail_import.sql` einen Erstimport aus. Die letzte Abfrage zählt Quellprodukte, Entwürfe und freigegebene REWE-Einträge. Bei null Quellprodukten stehen nur passende Bonkürzel aus dem Wörterbuch und manuell gepflegte Einträge zur Verfügung. Ein Marktimport unter „Einkauf“ liefert weitere Produkte.

Jeder neue oder aktualisierte REWE-Marktkatalog stößt den Abgleich für die betroffenen Namen an. Nur Zuordnungen mit aktuellem Fingerabdruck zählen. Eine eindeutige Freigabe hat Vorrang vor offenen Vorschlägen. Widersprechen sich die Zutaten für denselben Namen, entfällt der Eintrag. Uneinheitliche Mengen oder Barcodes bleiben leer. Bestehende Einträge werden weder überschrieben noch automatisch zurückgezogen. Änderungen der Quelle müssen daher bei bereits erfassten Produkten manuell geprüft werden.

Rezeptadmins prüfen unter **Profil → Produktkatalog verwalten → Nur Entwürfe** die Zutat, die Schreibweise auf dem Bon und die Packungsgröße vor der Freigabe. Bei einer Warnung im Datenbankprotokoll kann der Betreiber nach Fehlerbehebung mit `select public.import_rewe_retail();` fehlende Produkte nachziehen. Diese Funktion ist für App-Benutzer gesperrt.

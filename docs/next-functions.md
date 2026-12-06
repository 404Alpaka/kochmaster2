# Funktionsausbau vom 06.12.2026

## 1. Bon und Wochenbudget

Beim echten Bonimport wird ein editierbarer Betrag aus allen erkannten Artikelpreisen
vorgeschlagen. Der Betrag enthält auch Artikel, die nicht in den Vorrat übernommen
werden. Rabatte, Pfand und nicht erkannte Artikel müssen im Betrag geprüft werden.
Die gewählte Kalenderwoche und der bestätigte Betrag werden zusammen mit dem Bon-
Fingerabdruck gespeichert. Erneutes Importieren bucht den Betrag nicht doppelt.
Zusätzlich erfasste Ausgaben bleiben getrennt. Budget und Wochenrückblick zeigen
die bestätigten Bons mit an. Gemeinsame Beträge bleiben im aktiven Haushalt.

Vor Verwendung gemeinsamer Bonbeträge die Migration
`supabase/migrations/202612060001_receipt_budget.sql` anwenden. Sie erhält die
Versions- und Rollenprüfung und schützt neue Felder vor älteren Clients.

## 2. Wochenvorlagen

Plan → Lesezeichensymbol → „Aktuelle Woche speichern“ speichert eine benannte,
persönliche Vorlage. Beim Verwenden wird die Portionszahl gewählt und ein Entwurf
geöffnet. Erst „Wochenplan übernehmen“ ersetzt die gewählte Woche. Die aktuellen
Rezeptdaten und Ernährungsregeln gelten weiterhin. Einkaufshäkchen,
Einkaufssnapshots und reservierte Restportionen werden nicht kopiert. Nicht mehr
verfügbare Rezepte werden mit einem Hinweis ausgelassen.

## 3. Web-Push

Der Code für Browserabonnement, Service Worker, Meldungsarten, lokale Ruhezeiten,
Empfängerrechte, Versandwarteschlange und Wiederholungen liegt vor. Der Versand
erfolgt serverseitig und benötigt keine geöffnete App. Native FCM-/APNs-Apps sind
kein Versandziel dieser Web-Push-Implementierung. Die bisherigen Gerätehinweise
bleiben verfügbar. Browserabonnements werden beim Abmelden oder Kontowechsel
widerrufen; Geräte mit abgelaufenem Endpoint werden deaktiviert.

**Aktivierung steht aus:** Es gibt derzeit keine öffentliche App-Adresse und
keinen eingerichteten Supabase-Verwaltungszugang in dieser Arbeitsumgebung.
Die Oberfläche kennzeichnet den Versand deshalb als vorbereitet und schaltet
die Aktivierung erst mit `HOUSEHOLD_PUSH_ENABLED=true` frei.

1. `node tool/setup_web_push.mjs` erzeugt einmalig VAPID-Schlüssel. Private Werte
   liegen ausschließlich in der ignorierten Datei
   `config/web-push.secrets.local.json`. Der öffentliche Schlüssel steht in
   `web/push_config.js`. Schlüssel nicht bei jedem Build neu erzeugen.
2. `supabase/migrations/202612060002_household_push.sql` anwenden.
3. Die Edge Function `household-push` mit folgenden Supabase Secrets bereitstellen:
   `WEB_PUSH_PUBLIC_KEY`, `WEB_PUSH_PRIVATE_KEY`, `WEB_PUSH_CONTACT` (öffentliche
   HTTPS-Kontaktadresse oder gültige mailto-Adresse), `PUSH_WORKER_SECRET`.
   Den privaten Schlüssel niemals in Dart-Build-Defines oder Web-Dateien eintragen.
4. In Supabase Vault `mise_push_worker_url` auf die Function-URL und
   `mise_push_worker_token` auf denselben Worker-Secret setzen. Anschließend
   `supabase/push-schedule.sql` anwenden. Ein Cronlauf versendet fällige Meldungen.
5. Über die öffentliche HTTPS-Adresse veröffentlichen und mit
   `--dart-define=HOUSEHOLD_PUSH_ENABLED=true` bauen. Nutzer aktivieren Push im
   Haushaltsmeldungs-Postfach unter „Push bei geschlossener App“.

Die Warteschlange berücksichtigt aktuelle Mitgliedschaften und gelesene Meldungen
erneut vor dem Versand. Temporäre Fehler werden mit wachsendem Abstand wiederholt;
404/410 deaktivieren den Endpoint. Mehrere Worker verwenden zeitlich begrenzte,
eindeutige Sperrtokens. Push-Zustellung kann durch Browser, Betriebssystem oder
fehlende Verbindung verzögert werden; das Postfach bleibt die dauerhafte Quelle.

Quellen: [Browserabonnements](https://developer.mozilla.org/en-US/docs/Web/API/PushManager/subscribe),
[Web-Push-Protokollbibliothek](https://github.com/web-push-libs/web-push),
[Supabase Cron](https://supabase.com/docs/guides/functions/schedule-functions).

## 4. Offline-Bearbeitung

In bereits geladenen Konto- oder Haushaltsständen lassen sich Vorratsartikel
erfassen, Mengen ändern, Artikel verbrauchen und normale Wochenplan-Gerichte
bearbeiten. Änderungen werden nach Projekt, Konto und Haushalt getrennt auf dem
Gerät gespeichert und über Neustarts erhalten. Beim erneuten Laden des Cloudstands
werden unabhängige Änderungen zusammengeführt. Bei konkurrierenden Angaben oder
Wochentagen erfolgt eine ausdrückliche Auswahl; „Später“ erhält lokale Änderungen.
Die aktuellen Haushaltsrechte und Planungsregeln werden vor dem Hochladen geprüft.

Reservierte gekochte Mahlzeiten, Kochabschluss und komplexe Vorratsbuchungen
benötigen weiterhin eine Verbindung. Nicht zuvor geladene Wochen werden nicht
erfunden. Leserechte bleiben Leserechte. Lokales Löschen entfernt auch offene
Offline-Änderungen; Abmelden wechselt nicht deren Konto-Zuordnung.

## 5. Rezeptprüfung

Die Rezeptverwaltung zeigt Prüfhinweise pro Rezept. Im Editor startet
„Rezeptprüfung starten“ die Prüfung der aktuellen Eingaben. Fehlende oder ungültige
Mengen, leere Zubereitung und kaputte Zutatenverweise sind strukturelle Fehler.
Solche Rezepte werden nicht automatisch eingeplant. Doppelte Zutaten, sehr knappe
Anleitungen und mögliche Widersprüche zwischen Rezeptname, Zutaten oder
Ernährungsangabe werden als Hinweise gekennzeichnet. Die Prüfung ersetzt keine
redaktionelle Prüfung und vergibt keine Allergenfreigaben.

## 6. Mobile Anmeldelinks

Android und iOS registrieren `mise://auth-callback/`. Links werden sowohl beim
Kaltstart als auch in der geöffneten App über eine eigene Plattformbrücke an
Supabase PKCE übergeben. Fremde Ziele werden verworfen. Ein Code wird pro
App-Sitzung nur einmal eingelöst. Fehler enthalten keine Tokens oder vollständigen
Links. Passwort-Recovery nutzt den bestehenden geschützten Verifier-Speicher.

In Supabase Authentication → URL Configuration muss
`mise://auth-callback/` als erlaubte Redirect-URL ergänzt werden. Ohne diese
Servereinstellung kann Supabase die Rückleitung nicht freigeben. Sobald eine
öffentliche Web-Adresse existiert, wird sie dort zusätzlich eingetragen und per
`--dart-define=PUBLIC_APP_URL=...` für Web-Builds konfiguriert. Native Links benötigen
für das eigene Schema keine öffentliche Web-Domain. Verifizierte HTTPS-App-/Universal-
Links sind ein späterer Schritt mit einer eigenen Domain.

Quellen: [Supabase Redirect-URLs](https://supabase.com/docs/guides/auth/redirect-urls),
[Flutter-Linkbehandlung](https://docs.flutter.dev/ui/navigation/deep-linking).

Android SDK, Apple/Xcode und angeschlossene Testgeräte stehen hier nicht zur
Verfügung. Native Builds und physische Geräteprüfungen bleiben deshalb ausstehend.

# Einzelprüfung schneller Abendessen vom 11.12.2026

Der öffentliche Katalog enthält 55 Abendessen mit **weniger als 15 Minuten**.
Vor dieser Prüfung besitzen fünf davon bestätigte Allergen- und Ernährungsdaten;
50 weitere Einträge aus dem Pack `zutio-100-20261210` haben beide Felder `NULL`.
Bei **höchstens 15 Minuten** sind es 88 Gerichte mit 38 bestätigten Profilen.
Die unterschiedlichen Zeitgrenzen dürfen nicht miteinander verwechselt werden.

Die ersten 20 Gerichte wurden anhand der vollständigen Zutatenliste und Anleitung
einzeln geprüft. Die Entscheidungen samt Rezeptstand stehen in
`supabase/data/quick_restriction_review_20261211.json`. Die Migration
`202612110001_review_quick_recipe_restrictions.sql` ergänzt ausschließlich
begründete Freigaben und die Prüfnotiz; Mengen und Anleitungen bleiben erhalten.

## Ergebnis

- Zwei Allergenprofile sind für die sechs App-Gruppen vollständig: jeweils
  `Milch` bei der Belugalinsen-Schale mit Bergkäse und beim
  Paprika-Rauchforellen-Salat mit Naturjoghurt.
- 16 Ernährungsprofile lassen sich anhand der benannten Zutaten bestätigen.
  Fleisch und Fisch führen zu einer **bestätigten leeren Liste**, keiner
  vegetarischen oder veganen Freigabe. Parmesan wird wegen des tierischen Labs
  ebenfalls nicht als vegetarisch freigegeben.
- 18 Allergenprofile und vier Ernährungsprofile bleiben `NULL`. Bekannte Treffer
  allein bestätigen keine vollständige Allergenprüfung. Unklare Brühen,
  Sojasaucen, Soba, Fertignudeln, Brot, Tom-Yum-Paste oder Labangaben bleiben
  ausdrücklich offen. Die Detailbegründung ist je Rezept gespeichert.

Bei zusammengesetzten Zutaten sind enthaltene Allergene ebenfalls zu beachten;
Grundlage ist die [LAVES-Erklärung zur Allergenkennzeichnung](https://www.laves.niedersachsen.de/startseite/lebensmittel/kennzeichnung/allergenkennzeichnung-129841.html).
Die Einordnung von Parmesan berücksichtigt die
[Herstellung mit tierischem Lab](https://parmigianotour.parma.it/de/how-parmigiano-is-made/).
Die Prüfung betrifft die beschriebene Rezeptur und die sechs App-Gruppen. Sie
bestätigt keine realen Handelsprodukte oder Spurenfreiheit und ersetzt keine
vollständige Allergenkennzeichnung. Beispielsweise liegt Fisch außerhalb der
angebotenen sechs Ausschlüsse.

## Schutz vor unbeabsichtigten Änderungen

Die Migration vergleicht Namen, Zeit, Portionen, Schritte und jede Zutat samt
Menge, Einheit und Verknüpfung mit dem geprüften Stand. Geänderte Rezepte oder
zwischenzeitlich gesetzte andere Freigaben brechen die ganze Transaktion ab.
Wiederholung ist ohne erneute Änderungen möglich. Ungeprüfte Felder werden nicht
in leere Listen umgewandelt; die Filterregeln bleiben unverändert.

`node tool/test_quick_restriction_review.mjs` prüft die exakten Entscheidungen,
unveränderte übrige Rezepte und Mengen, Wiederholung sowie vollständiges Rollback
bei einem späten Zutatenkonflikt oder einer neueren Freigabe.

Weitere Rezepte oder Funktionen sind nicht Bestandteil dieser Prüfung.

## Kontrolle im Zielprojekt

Die Migration wurde am 11.12.2026 im Zielprojekt ausgeführt. Die Ergebnistabelle
bestätigt 20 Einzelprüfungen, zwei vollständige Allergenprofile und 16
Ernährungsprofile. Eine anschließende Abfrage der öffentlichen App-Schnittstelle
bestätigt alle Entscheidungen, unveränderte Zutaten und Anleitungen sowie alle
320 übrigen Rezepte. `tool/verify_quick_restriction_review.py` vergleicht dafür
den vollständigen Katalog mit dem lokalen Stand vor der Prüfung.

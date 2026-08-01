## 1. Vorarbeit — die Annahme absichern, bevor darauf gebaut wird

- [x] 1.1 Riegel-Test in
      [category_description_riegel_test.dart](../../../test/features/category_description_riegel_test.dart)
      — **zwei** Pfade abgedeckt: Anlegen (`description` bleibt leer, obwohl Name
      und Unterkategorie getippt wurden) **und** Bearbeiten (Prototyp einer
      Default-Kategorie bleibt die Konstante). Beide grün. Ein Kommentar hätte das
      nicht geleistet — er wäre stillschweigend unwahr geworden.
- [x] 1.2 Gegenprüfung abgeschlossen: **alle** `categories`-WHERE-Klauseln filtern
      über `id`, `user_id`, `sort_order` oder `description` — **keine** über `name`
      oder `subcategories`. Die drei `name`-Fundstellen im Code (Markdown-Export,
      Classifier-Logging) arbeiten Dart-seitig auf bereits entschlüsselten
      Domain-Objekten. **D2 (zufälliges Nonce) ist damit belegt**, nicht angenommen.

## 2. Interface — das Seeding über die E2EE-Grenze heben

- [x] 2.1 `seedDefaultCategories` bekommt `defaults` — **abweichend vom Design als
      OPTIONALER Parameter neben `language`**, nicht als Ersatz dafür. Grund: eine
      Pflicht-Signatur hätte ~40 Testaufrufe angebrochen, ohne irgendetwas sicherer
      zu machen. Der Decorator füllt `defaults` **immer**, also entstehen unter ihm
      nie unverschlüsselte Namen; das undekorierte Repo behält sein Verhalten.
      Neuer Typedef `DefaultCategorySeed` (der Katalog ist ein Record, kein
      `Category` — beim Seeden gibt es noch keine id/user_id/sort_order).
- [x] 2.2 `PowerSyncJournalRepository` umgestellt; Seed-once-Prüfung,
      `writeTransaction` und Prototyp-Refresh über `sort_order` **unverändert**.
      Der Refresh vergleicht weiterhin Klartext-`description` und trifft wie bisher.
- [x] 2.3 In-Memory-Repo umgestellt (gleiche Semantik)
- [x] 2.4 Bootstrap-Aufrufer bleibt **unverändert** — folgt aus 2.1: der Decorator
      bildet und chiffriert den Katalog, nicht der Aufrufer. Die persistierte
      Seed-Sprache wird weiterhin durchgereicht.
- [x] 2.5 Bestehende Seeding-Tests unverändert grün

## 3. Decorator — `name` und `subcategories` verschlüsseln

- [x] 3.1 `saveCategory`: Name und Unterkategorien chiffrieren, `description`,
      `colorValue`, `sortOrder` unangetastet durchreichen
- [x] 3.2 `getCategories`: entschlüsseln
- [x] 3.3 `seedDefaultCategories`: die übergebene Liste vor dem Weiterreichen
      chiffrieren — **ohne** die `description` anzufassen, sonst bricht der
      Refresh-Vergleich aus 2.2
- [x] 3.4 Tolerantes Entschlüsseln nach D4: kein Präfix → Rohwert; Präfix, aber
      Entschlüsseln schlägt fehl → **ebenfalls Rohwert statt Werfen**. Ein Nutzer
      kann „enc:v1:…" als Namen eintippen; das darf die Kategorie-Liste nicht
      unbenutzbar machen
- [x] 3.5 Kommentar-Block am Kategorie-Abschnitt des Decorators: was verschlüsselt
      wird, was nicht, und **warum `description` bewusst draußen bleibt**

## 4. Migration

- [x] 4.1 `migrateCategoriesToCiphertext` am Decorator: liest die Kategorien roh, überführt jede
      ohne `enc:v1:`-Präfix in Chiffrat, lässt bereits migrierte unberührt
- [x] 4.2 Zeile für Zeile statt Alles-oder-nichts — ein Abbruch hinterlässt einen
      gemischten Bestand, den das tolerante Lesen aus 3.4 trägt; der nächste Lauf
      macht weiter
- [x] 4.3 **Nicht aufgerufen.** Die Methode wird von AP-4 zusammen mit der
      Inhalts-Migration ausgeführt (D5) — hier nur bereitstellen und testen
- [x] 4.4 Offene AP-4-Frage aus dem Design in `Implementierung_Phase2` notieren:
      steht beim Seeding im Bootstrap schon ein freigeschalteter DEK bereit? Wenn
      nein, muss AP-4 das Seeding hinter das Entsperren legen oder danach migrieren

## 5. Tests

- [x] 5.1 Bestehenden Test „Kategorien bleiben Klartext (durchgereicht)"
      **umkehren** — er ist ab jetzt die falsche Erwartung
- [x] 5.2 At rest: gespeicherter Name enthält den Klartext nicht und trägt
      `enc:v1:`; Unterkategorien ebenso; **`description` bleibt lesbar**
- [x] 5.3 Round-trip: Schreiben → Lesen liefert identische Werte
- [x] 5.4 Zwei Kategorien mit **demselben** Namen ergeben **verschiedene**
      Chiffrate (belegt das zufällige Nonce aus D2) und lesen sich beide korrekt
- [x] 5.5 Seeding schreibt Chiffrat; Erst-Seed/zweiter Lauf/Refresh weiterhin korrekt
- [x] 5.6 Alt-Klartext wird toleriert gelesen (Bestand ohne Präfix)
- [x] 5.7 Kategorie-Name, der wörtlich mit `enc:v1:` beginnt, macht die Liste nicht
      kaputt (Rückfall auf Rohwert)
- [x] 5.8 Migration: Bestand → alles Chiffrat, Klartext-Werte unverändert;
      zweiter Lauf ist No-op, nichts doppelt verschlüsselt

## 6. Doku & Gate

- [x] 6.1 Feldliste in [AP3-Backend-Plan § 1](../../../docs/phase2/AP3-Backend-Plan.md)
      nachziehen — **die besitzende Stelle** (seit `.89`): `name` und
      `subcategories` verschlüsselt, `description`/`color_value`/`sort_order` Klartext
- [x] 6.2 **S-2 im [Sicherheits-Register](../../../docs/konzept/Sicherheits-Register.md)
      schließen** (analog S-0: was war, warum, in welchem Build behoben) und die
      bleibende Grenze „Struktur-Metadaten sichtbar" als eigenen Punkt aufnehmen —
      sie verschwindet nicht mit diesem Change
- [x] 6.3 `docs/STATUS.md`: AP-4 ist nur noch **einfach** blockiert (Infra), der
      S-2-Blocker fällt weg
- [x] 6.4 Kommentar an `Category.description` im Domain-Modell: bewusst Klartext,
      weil Konstante oder leer — mit Verweis auf den Riegel-Test aus 1.1

## 7. Abschluss & Verifikation

- [x] 7.1 `flutter analyze` — ohne Befund
- [x] 7.2 `flutter test` — **410 grün** (+10), **5 Gesamtläufe hintereinander**
      ohne Fehlschlag (die `.89`-Lehre angewandt: einen Flake erkennt man nicht am
      Einzellauf)
- [x] 7.3 Gegenprobe Deutsch byte-identisch — **nachgewiesen**: der
      Nicht-Kommentar-Diff über `lib/pipeline/`, `lib/data/classifier|cleanup|transcription/`
      und `lib/core/lang/` enthält nur die Secure-Storage-Umstellung aus `.89`.
      In `category.dart` ist die einzige Code-Änderung der Typedef
      `DefaultCategorySeed` — ein **Alias auf denselben strukturellen Typ**; die
      Prototyp-Texte sind unverändert. Der Classifier liest `Category` weiterhin
      entschlüsselt aus dem Repo.
- [x] 7.4 `kBuildTag` auf **`2026-07-28.90`**, Release-Build gebaut (268,6 MB).
      Nur der aktuelle Tag steht im Quelltext — beim Schreiben wäre mir beinahe
      eine `.89`-Historie hineingerutscht, also genau die Doppelquelle, die `.89`
      abgeschafft hat; korrigiert.
- [ ] 7.5 ⏸️ **NUR AM GERÄT** — ein Durchlauf mit eigener Kategorie: anlegen,
      umbenennen, Unterkategorie hinzufügen, App neu starten; Klassifikation
      unverändert
- [x] 7.6 `docs/STATUS.md` + `docs/phase2/Verlauf_Phase2.md` fortgeschrieben
      (Verlauf besitzt die Build-Historie — `.90` steht dort, nicht im Quelltext)
- [ ] 7.7 ⏸️ **NACH DER ABNAHME** — `/opsx:sync`, dann archivieren

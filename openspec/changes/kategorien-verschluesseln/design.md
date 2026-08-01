## Context

Der `EncryptedJournalRepository`-Decorator (AP-2) verschlüsselt Notiz-Inhalte und
reicht Kategorien bewusst durch. Der Grund steht so in Doku und Code: Kollision mit
dem `seedDefaultCategories`-SQL. Der Blick in den Code präzisiert das — und
verschiebt die Lösung.

**Die Kollision, genau benannt.** `seedDefaultCategories` macht zweierlei per SQL
**unterhalb** des Decorators:

```sql
-- (1) Prototyp-Refresh für Bestands-Installationen
UPDATE categories SET description = ?, updated_at = ?
 WHERE user_id = ? AND sort_order = ? AND description != ?
--                                       ^^^^^^^^^^^^^^^ Wertvergleich in SQL

-- (2) Erst-Seeding
INSERT OR REPLACE INTO categories (id, user_id, name, color_value, description, …)
```

(1) vergleicht `description` gegen den Klartext aus dem Default-Katalog. Wäre
`description` chiffriert (zufälliges Nonce), wäre `description != ?` **immer** wahr
— der Refresh liefe bei jedem Start und schriebe Klartext in die Spalte, am
Decorator vorbei. (2) erzeugt die Namen unterhalb der Grenze; der Decorator
bekommt sie nie zu sehen.

**Was das Feld wirklich enthält.** `description` ist der Embedding-Prototyp:

- Default-Kategorien: einkompilierte Konstante aus `defaultCategoriesFor(language)`.
- Selbst angelegte Kategorien: **leer** — `settings_screen.dart` setzt
  `description: ''`, die UI bietet kein Eingabefeld. Der Prototyp entsteht dann aus
  `name` + `subcategories` (`prototypeTextFor`).

`description` trägt also **keine** Nutzerinformation. Sie zu verschlüsseln schützt
nichts — derselbe String steht im herunterladbaren App-Binary — und ist zugleich
die einzige Ursache der Kollision. Umgekehrt werden `name` und `subcategories`,
die echten Nutzerdaten, in **keinem** `WHERE` verglichen (geprüft: alle
`categories`-Statements filtern über `id`, `user_id` oder `sort_order`).

Damit ist die Aufgabe klein: das Richtige verschlüsseln, statt die Kollision zu
umgehen.

## Goals / Non-Goals

**Goals:**

- `name` und `subcategories` verlassen das Gerät nur als Chiffrat.
- `description` bleibt begründet Klartext — und ein Test hält die Begründung wahr.
- Das Seeding hält die E2EE-Grenze ein, ohne seine Eigenschaften (einmalig,
  idempotent, atomar, Prototyp-Refresh) zu verlieren.
- Gate S-2 fällt, AP-4 verliert seinen zweiten Blocker.

**Non-Goals:**

- **Kein Scharfschalten.** Wie AP-2 landet dieser Change am Decorator, der
  **noch nicht verdrahtet** ist. Wirksam wird er mit AP-4 (s. Migrationsplan).
- Keine deterministische Verschlüsselung, kein Verstecken von Struktur-Metadaten
  (Anzahl Kategorien, Farbe, Reihenfolge) — Begründung in D2 bzw. im Proposal.
- Keine Änderung an Klassifikation oder Pipeline; Deutsch bleibt byte-identisch.

## Decisions

### D1 — `name` + `subcategories` verschlüsseln, `description` nicht

*Alternative a: alle drei verschlüsseln.* Verworfen — `description` schützt nichts
(Compile-Zeit-Konstante oder leer) und ist genau das Feld, das den Refresh in SQL
trägt. Man erkaufte sich den Umbau des Refresh-Pfads für null Sicherheitsgewinn.

*Alternative b: alles im Klartext lassen (Status quo).* Verworfen — das ist S-2,
und es widerspricht dem Produktversprechen an der sichtbarsten Stelle.

**Preis, den diese Entscheidung hat:** Sie hängt an der Tatsache, dass Nutzer keine
Beschreibung schreiben können. Das ist heute wahr, aber nicht naturgegeben. Deshalb
ist der Riegel ein **Test**, kein Kommentar: entsteht je ein Pfad, über den
Nutzertext in `description` gelangt, fällt er um und zwingt zur Neubewertung.

### D2 — Zufälliges Nonce, keine deterministische Chiffrierung

Der vorhandene `ContentCipher` (secretbox, Nonce pro Blob) wird unverändert
benutzt.

*Alternative: deterministische Chiffrierung*, damit man in SQL weiter auf Namen
vergleichen könnte. Verworfen aus zwei Gründen: Es vergleicht **niemand** auf
Namen (geprüft), der Nutzen wäre also null — und deterministische Chiffrierung
verrät Gleichheit, hier also „diese beiden Nutzer haben eine gleichnamige
Kategorie". Man zahlte einen echten Preis für einen nicht vorhandenen Bedarf.

### D3 — Das Seeding bekommt seine Defaults übergeben

`seedDefaultCategories(userId, {language})` erzeugt den Katalog heute selbst.
Künftig bekommt es die zu schreibenden Kategorien als Parameter; der Aufrufer
(Bootstrap) ruft `defaultCategoriesFor(seedLanguage)` auf. Der Decorator
chiffriert dann Name und Unterkategorien der übergebenen Liste — die
`description` lässt er stehen, weshalb der Refresh-Vergleich unverändert trifft.

*Alternative a: der Decorator baut das Seeding oberhalb der Grenze nach*
(`getCategories` + `saveCategory` in einer Schleife). Verworfen — er müsste
Seed-once, Atomarität und den `sort_order`-Refresh nachbilden. Zwei Implementierungen
derselben heiklen Regel sind genau die Doppelquelle, die `.89` abgeschafft hat.

*Alternative b: dem Repo einen Cipher geben.* Verworfen — das durchlöchert die
Schichtung: `data/`-Implementierungen wüssten von Krypto, und die E2EE-Grenze wäre
nicht mehr an einer Stelle prüfbar.

Nebenwirkung, die für sich schon richtig ist: das Repo kennt den Default-Katalog
danach nicht mehr — Persistenz ohne Domänenwissen.

### D4 — Tolerantes Entschlüsseln mit Rückfall auf den Rohwert

Gelesen wird wie bei den Inhaltsfeldern: `enc:v1:`-Präfix → entschlüsseln, sonst
Rohwert (Alt-Klartext). **Neu ist der Fehlerfall.** Bei Transkripten ist ein
Klartext, der zufällig mit `enc:v1:` beginnt, praktisch ausgeschlossen. Ein
**Kategorie-Name ist eine kurze, frei tippbare Zeichenkette** — jemand *kann*
„enc:v1:test" eingeben, und heute würde das Entschlüsseln daran scheitern.

Deshalb: schlägt das Entschlüsseln fehl, wird der Rohwert zurückgegeben statt zu
werfen. Ein unlesbarer Name darf die Kategorie-Liste nicht unbenutzbar machen.

### D5 — Migration läuft mit AP-4, nicht davor

Der Decorator ist nicht verdrahtet; ohne freigeschalteten DEK gibt es nichts zu
verschlüsseln. Dieser Change liefert deshalb die **Migrationsfähigkeit** (eine
Methode am Decorator, die Klartext-Kategorien in Chiffrat überführt) und ihre
Tests — ausgeführt wird sie von AP-4 gemeinsam mit der ohnehin geplanten
Bestands-Migration der Inhaltsfelder.

*Alternative: eigene Migration jetzt.* Verworfen — sie liefe ins Leere und
erzeugte einen zweiten Migrationszeitpunkt, den AP-4 wieder einsammeln müsste.

**Atomarität:** Zeile für Zeile, kein Alles-oder-nichts. Bricht die Migration ab,
liegt ein gemischter Bestand vor — den das tolerante Lesen aus D4 trägt. Ein
erneuter Lauf macht dort weiter, wo er aufhörte (Idempotenz über das Präfix).

## Risks / Trade-offs

- **Seed-once bricht, App seedet nie wieder** → Der gefährlichste Pfad: schlägt
  das Seeding nach der Signaturänderung fehl, greift beim nächsten Start
  „schon Kategorien da". Mitigation: die Prüfung auf vorhandene Zeilen und die
  Transaktion bleiben **unverändert**; die Signaturänderung berührt nur die
  Herkunft der Liste. Tests für Erst-Seed, zweiten Lauf und Refresh.
- **Nutzer tippt einen Namen mit `enc:v1:`-Präfix** → D4 (Rückfall auf Rohwert)
  plus Test. Ohne das wäre eine einzige Eingabe genug, um die Kategorie-Liste
  zu zerschießen.
- **Doppelte Verschlüsselung bei erneuter Migration** → Präfix-Prüfung vor dem
  Schreiben; Test „zweiter Lauf ist No-op".
- **`description` wird später doch Nutzerdaten** → Der Riegel-Test aus D1 schlägt
  fehl, sobald ein Schreibpfad entsteht. Der Eintrag bleibt zusätzlich im
  Sicherheits-Register sichtbar, statt als erledigt zu verschwinden.
- **Signaturänderung streut** → drei Implementierungen (PowerSync, In-Memory,
  Decorator) plus Aufrufer. Der Analyzer findet sie vollständig; kein dynamischer
  Aufruf im Spiel.
- **Struktur-Metadaten bleiben sichtbar** → bewusst (Non-Goal). Der Server sieht
  weiterhin, *wie viele* Kategorien und Unterkategorien es gibt, samt Farbe und
  Reihenfolge. Wer das ändern will, baut das Datenmodell um; das gehört nicht in
  diesen Change, sollte aber im Register benannt bleiben.

## Migration Plan

1. **Interface + Implementierungen**: Signatur von `seedDefaultCategories`,
   Anpassung in PowerSync-Repo, In-Memory-Repo und Aufrufer.
2. **Decorator**: Kategorie-Pfad von „durchreichen" auf ver-/entschlüsseln
   umstellen (`saveCategory`, `getCategories`, `seedDefaultCategories`),
   tolerantes Entschlüsseln nach D4.
3. **Migrationsmethode** am Decorator + Tests (idempotent, gemischter Bestand).
4. **Riegel-Test** für `description`.
5. **Doku**: Feldliste in AP3-Backend-Plan § 1, S-2 im Register schließen,
   STATUS-Blocker entfernen.
6. **Scharfschalten**: nicht hier — AP-4 verdrahtet den Decorator und ruft die
   Migration gemeinsam mit der Inhalts-Migration auf.

**Rollback:** Bis AP-4 ist der Change **wirkungslos für Nutzerdaten** (der
Decorator ist nicht im Einsatz) — er ist damit gefahrlos revidierbar. Nach AP-4
wäre ein Rückbau eine Datenmigration; deshalb muss er vorher liegen.

**Verifikation:** `flutter analyze` sauber · Host-Suite grün, inklusive der
umgekehrten Kategorie-Tests · Deutsch byte-identisch (Klassifikation liest
`Category` weiterhin entschlüsselt) · at-rest-Prüfung über das In-Memory-Repo
**unterhalb** des Decorators.

## Open Questions

1. **Reihenfolge beim allerersten Start (AP-4-Frage).** Geseedet wird im Bootstrap
   — steht zu diesem Zeitpunkt schon ein freigeschalteter DEK bereit? Wenn nicht,
   muss AP-4 entweder das Seeding hinter das Entsperren legen oder vor dem
   Entsperren mit dem Klartext-Repo seeden und danach migrieren. Gehört zu AP-4,
   ist aber hier zu notieren, damit es dort nicht überrascht.
2. **Sollen Struktur-Metadaten (Anzahl/Farbe/Reihenfolge) langfristig verborgen
   werden?** Heute Non-Goal. Falls ja, ist das ein Datenmodell-Umbau und ein
   eigener Register-Eintrag.

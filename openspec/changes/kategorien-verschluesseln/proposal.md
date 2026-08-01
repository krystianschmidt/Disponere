## Why

Gate **S-2** aus dem [Sicherheits-Register](../../../docs/konzept/Sicherheits-Register.md)
muss fallen, **bevor** AP-4 `connect()` scharf schaltet. Heute lässt der
`EncryptedJournalRepository`-Decorator Kategorien bewusst im Klartext durch —
Notiz-Inhalte sind Chiffrat, die Überschrift darüber nicht:

```
Server sieht Chiffrat:  enc:v1:…  enc:v1:…  enc:v1:…
Server sieht Klartext:  "Therapie"  "Scheidung"  "Krebsvorsorge"
                        ↑ der Inhalt ist geschützt — die Kategorie verrät ihn trotzdem
```

Die fünf Default-Kategorien sind harmlos. **Selbst benannte** Kategorien sind
genau die aussagekräftigen — bei einem Tagebuch oft aussagekräftiger als der Text
darunter. Das Produktversprechen lautet „Daten verlassen das Gerät ausschließlich
als Chiffrat"; mit Klartext-Kategorienamen stimmt es nicht.

**Warum jetzt:** Nach dem Sync-Flip liegen die Namen auf dem Server. Die Umstellung
kostet dann zusätzlich eine **Server-Migration** statt nur einer lokalen.

**Warum die bisherige Begründung nicht trägt.** Doku und Code begründen den
Klartext damit, dass Verschlüsselung „mit dem `seedDefaultCategories`-SQL
kollidiert". Der Blick in den Code zeigt etwas Genaueres — und dass die Kollision
das **falsche Feld** betrifft:

| Feld | Herkunft | Nutzerdaten? | Im SQL verglichen? |
|---|---|---|---|
| `name` | Default **oder** Nutzer-Eingabe | **ja** — das Leck | nein |
| `subcategories` | Nutzer-Eingabe | **ja** | nein |
| `description` | `defaultCategoriesFor(language)`, sonst `''` | **nein** | **ja** (`WHERE description != ?`) |
| `color_value`, `sort_order` | UI-Metadaten | nein | ja (`sort_order`) |

`description` ist der Classifier-Prototyp: entweder eine **Compile-Zeit-Konstante**
aus dem Default-Katalog oder — bei selbst angelegten Kategorien — **leer**
(`settings_screen.dart` setzt `description: ''`; die UI bietet kein Feld dafür).
Sie zu verschlüsseln schützt **nichts**: derselbe String steht im App-Binary, das
der Server-Betreiber herunterladen kann. Und genau sie ist das Feld, an dem der
Prototyp-Refresh in SQL vergleicht.

Verschlüsselt man `name` + `subcategories` und lässt `description` im Klartext,
**verschwindet die Kollision** — statt umgangen zu werden.

## What Changes

- **`categories.name` und `categories.subcategories` werden verschlüsselt** —
  im selben `enc:v1:`-Schema und über denselben Decorator wie Notiz-Inhalte.
- **`description` bleibt bewusst Klartext**, mit begründendem Kommentar am Feld
  und einem **Riegel**: sollte die App je ein Beschreibungs-Feld für Nutzer
  bekommen, wird `description` zu Nutzerdaten und diese Entscheidung ungültig.
  Der Riegel ist ein Test, kein Kommentar.
- **`seedDefaultCategories` wird über die E2EE-Grenze gehoben.** Heute erzeugt die
  Methode die Default-Namen selbst und schreibt sie per SQL — unter dem Decorator,
  der sie deshalb nie zu sehen bekommt. Sie bekommt die zu schreibenden Kategorien
  künftig übergeben, sodass der Decorator die Namen vorher chiffrieren kann.
  Die Seed-once-Regel und der Prototyp-Refresh über `sort_order` bleiben unberührt.
- **Bestands-Migration**: vorhandene Klartext-Namen werden einmalig zu Chiffrat.
  Tolerantes Lesen (`enc:v1:`-Präfix) trägt gemischte Bestände während des
  Übergangs — wie bei den Inhaltsfeldern.
- **Register-Eintrag S-2 wird geschlossen**, AP-4 verliert diesen Blocker.
- **BREAKING (intern):** `JournalRepository.seedDefaultCategories` ändert seine
  Signatur. Kein Nutzer-Effekt, aber alle drei Implementierungen und die Aufrufer
  ziehen nach.

**Non-Goals:**

- **Keine deterministische Verschlüsselung.** Kein SQL vergleicht `name`, also
  ist zufälliges Nonce pro Blob möglich — deterministische Chiffrierung würde
  Gleichheit verraten, ohne dass wir etwas davon hätten.
- **Kein Verstecken von Struktur-Metadaten.** Dass ein Nutzer *n* Kategorien mit
  *m* Unterkategorien hat, samt Farbe und Reihenfolge, bleibt sichtbar. Das zu
  verbergen hieße das Datenmodell umzubauen; hier geht es um den Inhalt.
- **Kein AP-4.** Dieser Change schaltet keinen Sync scharf, er räumt nur die
  Vorbedingung weg.
- **Keine Änderung an Klassifikation oder Pipeline.** Der Classifier bekommt
  seine `Category` wie bisher aus dem Repo — also entschlüsselt. Deutsch bleibt
  byte-identisch.

## Capabilities

### New Capabilities

- `kategorie-vertraulichkeit`: Welche Felder einer Kategorie das Gerät nur als
  Chiffrat verlassen, welche bewusst im Klartext bleiben und warum, wie
  Default-Seeding und Bestands-Migration die Grenze einhalten.

### Modified Capabilities

Keine. `geraete-datensicherheit` beschreibt den Schutz **auf dem Gerät**; hier
geht es um die Grenze **zum Server**. Der Register-Eintrag S-2 wird durch diesen
Change geschlossen, aber die Anforderung „Ausnahmen sind dokumentiert und
befristet" bleibt unverändert gültig.

## Impact

**Code:** `lib/data/repository/encrypted_journal_repository.dart` (Kategorie-Pfad
statt Durchreichen), `lib/domain/services/journal_repository.dart` (Signatur),
`lib/data/repository/powersync_journal_repository.dart` +
`test/support/in_memory_repository.dart` (beide Implementierungen), Aufrufer des
Seedings (Bootstrap), `lib/domain/models/category.dart` (Feld-Kommentar + Riegel).

**Tests:** `test/repository/encrypted_repository_test.dart` — der bestehende Test
„Kategorien bleiben Klartext (durchgereicht)" **kehrt sich um**; neu:
Round-trip, at-rest-Chiffrat, `description` bleibt lesbar, Seeding schreibt
Chiffrat, tolerantes Lesen von Alt-Klartext, Migration idempotent.

**Doku:** [AP3-Backend-Plan § 1](../../../docs/phase2/AP3-Backend-Plan.md) (die
Feldliste — sie **besitzt** diese Aussage seit `.89`),
[Sicherheits-Register](../../../docs/konzept/Sicherheits-Register.md) (S-2
schließen), [STATUS](../../../docs/STATUS.md) (AP-4-Blocker fällt weg).

**Risiko:** mittel. Der Seed-Pfad ist die einzige Stelle, an der Kategorien unter
dem Decorator durch entstehen — geht dort etwas schief, sieht der nächste Start
„schon Kategorien da" und seedet nie wieder. Die Migration muss idempotent und
atomar sein; Details in `design.md`.

# kategorie-vertraulichkeit

## Purpose

Welche Felder einer Kategorie das Gerät nur als Chiffrat verlassen, welche bewusst
im Klartext bleiben und warum — sowie wie Default-Seeding und Bestands-Migration
diese Grenze einhalten.

Kategorien sind der Sonderfall an der E2EE-Grenze: Notiz-Inhalte sind eindeutig
Nutzerdaten, Kategorien sehen zunächst nach Struktur aus. Ein **selbst benannter**
Bereich („Therapie", „Scheidung") ist aber oft aussagekräftiger als der Text
darunter — Inhalt schützen und die Überschrift preisgeben wäre ein Widerspruch zum
Kernversprechen.

Die vollständige Feldliste „was der Server sieht" besitzt
`docs/phase2/AP3-Backend-Plan.md § 1`; hier steht das Verhalten, das sie erzwingt.

## Requirements

### Requirement: Kategorie-Namen verlassen das Gerät nur als Chiffrat

`categories.name` und `categories.subcategories` sind Nutzerdaten und MUST
verschlüsselt persistiert werden — im selben Schema (`enc:v1:`) und über dieselbe
E2EE-Grenze wie Notiz-Inhalte. Ein Server oder ein Datenbank-Backup MUST diese
Werte nicht im Klartext sehen können. Die Domain-Modelle bleiben unverändert
Klartext; die Verschlüsselung ist ausschließlich Sache der Persistenz-Grenze.

#### Scenario: Gespeicherter Kategorie-Name ist at rest Chiffrat

- **WHEN** eine Kategorie mit dem Namen „Therapie" über die E2EE-Grenze gespeichert
  und die darunterliegende Persistenz **ohne** Entschlüsselung gelesen wird
- **THEN** enthält das gespeicherte Feld nicht die Zeichenfolge „Therapie"
- **AND** der Wert trägt das Schema-Präfix `enc:v1:`

#### Scenario: Unterkategorien sind ebenfalls geschützt

- **WHEN** eine Kategorie mit den Unterkategorien „Hauptjob" und „Nebenjob"
  gespeichert und die Persistenz ohne Entschlüsselung gelesen wird
- **THEN** enthält kein gespeicherter Wert diese Zeichenfolgen im Klartext

#### Scenario: Lesen liefert wieder Klartext

- **WHEN** eine zuvor über die E2EE-Grenze gespeicherte Kategorie wieder gelesen wird
- **THEN** stimmen Name und Unterkategorien mit den ursprünglich geschriebenen Werten überein

#### Scenario: Gleiche Namen erzeugen unterschiedliches Chiffrat

- **WHEN** zwei Kategorien mit demselben Namen gespeichert werden
- **THEN** unterscheiden sich ihre gespeicherten Chiffrate
- **AND** beide liefern beim Lesen denselben Klartext zurück

#### Scenario: Ein Name, der wie Chiffrat aussieht, macht die Liste nicht unbenutzbar

- **WHEN** ein Kategorie-Name gespeichert ist, der wörtlich mit `enc:v1:` beginnt,
  aber kein gültiges Chiffrat ist
- **THEN** liefert das Lesen den Rohwert zurück, ohne zu scheitern
- **AND** die übrigen Kategorien bleiben lesbar

### Requirement: Der Classifier-Prototyp bleibt bewusst Klartext

`categories.description` speist den Embedding-Prototyp und trägt **keine**
Nutzerinformation: sie stammt aus dem einkompilierten Default-Katalog oder ist bei
selbst angelegten Kategorien leer. Sie SHALL deshalb unverschlüsselt bleiben —
verschlüsseln würde nichts schützen (derselbe String steht im App-Binary) und würde
den Prototyp-Refresh brechen, der in SQL auf diesem Feld vergleicht.

#### Scenario: Beschreibung bleibt lesbar

- **WHEN** eine Default-Kategorie über die E2EE-Grenze gespeichert und die
  Persistenz ohne Entschlüsselung gelesen wird
- **THEN** ist die Beschreibung im Klartext lesbar und trägt kein `enc:v1:`-Präfix

#### Scenario: Riegel gegen eine stille Umwidmung des Feldes

- **WHEN** geprüft wird, wie eine vom Nutzer angelegte Kategorie entsteht
- **THEN** ist ihre Beschreibung leer
- **AND** ein Test schlägt fehl, sobald ein Pfad entsteht, über den Nutzertext in
  die Beschreibung gelangt — denn dann wäre sie Nutzerdaten und diese Anforderung
  ungültig

### Requirement: Das Seeding der Default-Kategorien hält die E2EE-Grenze ein

Das Anlegen der Default-Kategorien MUST so erfolgen, dass die Namen die
Verschlüsselungs-Grenze passieren. Es MUST NOT unterhalb dieser Grenze Namen
erzeugen, die der Verschlüsselung entgehen. Die bestehenden Eigenschaften bleiben
erhalten: einmaliges Seeden, Idempotenz, atomares Schreiben und der
Prototyp-Refresh bestehender Kategorien über ihre `sort_order`.

#### Scenario: Geseedete Namen liegen als Chiffrat vor

- **WHEN** die Default-Kategorien über die E2EE-Grenze geseedet und die Persistenz
  ohne Entschlüsselung gelesen wird
- **THEN** ist kein Default-Name im Klartext auffindbar

#### Scenario: Seeden bleibt einmalig und idempotent

- **WHEN** das Seeding zweimal hintereinander für denselben Nutzer läuft
- **THEN** entstehen keine doppelten Kategorien
- **AND** ein zuvor geänderter Kategorie-Name bleibt unverändert erhalten

#### Scenario: Prototyp-Refresh wirkt weiterhin

- **WHEN** eine Bestands-Installation mit veralteten Beschreibungen startet und das
  Seeding läuft
- **THEN** werden die Beschreibungen auf den aktuellen Katalog-Stand gezogen
- **AND** Namen, Farben und Unterkategorien bleiben unangetastet

### Requirement: Bestehende Klartext-Kategorien werden migriert

Kategorien, die vor der Umstellung im Klartext gespeichert wurden, MUST weiterhin
lesbar sein und MUST einmalig in Chiffrat überführt werden. Die Migration MUST
idempotent sein und darf bei einem Abbruch keinen halb migrierten Bestand
hinterlassen, der Daten verliert.

#### Scenario: Alt-Klartext wird toleriert gelesen

- **WHEN** eine Kategorie ohne `enc:v1:`-Präfix in der Persistenz liegt und über
  die E2EE-Grenze gelesen wird
- **THEN** wird ihr Name unverändert als Klartext zurückgegeben, ohne Fehler

#### Scenario: Migration überführt Bestand in Chiffrat

- **WHEN** die Migration auf einem Bestand aus Klartext-Kategorien läuft
- **THEN** tragen danach alle Namen und Unterkategorien das `enc:v1:`-Präfix
- **AND** die gelesenen Klartext-Werte sind dieselben wie vor der Migration

#### Scenario: Zweiter Migrationslauf ist ein No-op

- **WHEN** die Migration ein zweites Mal läuft
- **THEN** bleiben die gespeicherten Werte unverändert
- **AND** kein Wert wird doppelt verschlüsselt

#### Scenario: Eine teilmigrierte Zeile wird nicht doppelt verschlüsselt

- **WHEN** eine Kategorie vorliegt, deren Name bereits Chiffrat ist, deren
  Unterkategorien aber noch Klartext sind (Abbruch mitten in der Migration)
- **THEN** verschlüsselt der nächste Lauf nur die noch offenen Felder
- **AND** der gelesene Name bleibt der ursprüngliche Klartext

### Requirement: Die Feldgrenze ist dokumentiert und geprüft

Welche Kategorie-Felder Chiffrat sind und welche bewusst Klartext bleiben, MUST an
der dafür besitzenden Dokumentationsstelle stehen, und der zugehörige Eintrag im
Sicherheits-Register MUST den erreichten Stand widerspiegeln.

#### Scenario: Die Feldliste ist nachgeführt

- **WHEN** die besitzende Doku-Stelle für „was der Server sieht" gelesen wird
- **THEN** führt sie `categories.name` und `categories.subcategories` als
  verschlüsselt und `description`, `color_value`, `sort_order` als Klartext

#### Scenario: Die verbleibende Grenze ist benannt

- **WHEN** das Sicherheits-Register gelesen wird
- **THEN** ist als eigener Eintrag festgehalten, dass Struktur-Metadaten der
  Kategorien (Anzahl, Farbe, Reihenfolge) weiterhin sichtbar sind — sie
  verschwinden nicht mit dem Schließen des Namens-Gates

# Persistenzintegrität Specification

## Purpose

Diese Capability definiert, wann schreibende Nutzeraktionen und verpflichtende
Bootstrap-Schritte als erfolgreich gelten und wie Persistenzfehler sichtbar und
wiederholbar bleiben.

## Requirements

### Requirement: Nutzeraktionen bestätigen nur persistierten Erfolg

Speichern, Speichern-und-Bearbeiten, Verwerfen und das Löschen eines einzelnen
Eintrags MUST das `Result` des Repository-Writes auswerten. Die App MUST
Navigation, Job-Clear und sichtbare Erfolgszustände bis zu einem `Ok` unterlassen
und MUST einen `Err` lokalisiert und retrybar anzeigen.

#### Scenario: Bestätigen eines fertigen Eintrags scheitert

- **WHEN** der Write von `ready` nach `done` ein `Err` liefert
- **THEN** bleibt der Eintrag im persistenten Zustand `ready`
- **AND** die Ergebnisansicht und die zugehörige Job-Karte bleiben erhalten
- **AND** die App zeigt eine lokalisierte Fehlermeldung und erlaubt einen erneuten Versuch

#### Scenario: Speichern-und-Bearbeiten wird erfolgreich bestätigt

- **WHEN** der Write von `ready` nach `done` ein `Ok` liefert
- **THEN** entfernt die App die Job-Karte
- **AND** öffnet erst danach die Bearbeitungsansicht des persistierten Eintrags

#### Scenario: Verwerfen oder Löschen scheitert

- **WHEN** `deleteRecording` für den Ergebnis- oder Detail-Screen ein `Err` liefert
- **THEN** bleibt der aktuelle Screen geöffnet
- **AND** die App entfernt weder die Job-Karte noch behauptet sie eine Löschung
- **AND** die Aktion kann nach einer lokalisierten Fehlermeldung wiederholt werden

### Requirement: Verpflichtende Bootstrap-Writes blockieren bei Fehler

Die App MUST Identitätsmigration und Default-Kategorie-Seeding in der definierten
Reihenfolge ausführen und jedes `Result` prüfen. Ein `Err` MUST den Bootstrap vor
Modellprüfung, Download und App-Navigation in einen retrybaren Fehlerzustand
versetzen.

#### Scenario: Identitätsmigration scheitert

- **WHEN** `migrateLocalUserId` ein `Err` liefert
- **THEN** führt die App kein Kategorie-Seeding und keine nachfolgenden Bootstrap-Schritte aus
- **AND** zeigt sie den Einrichtungsfehler mit einer Retry-Aktion

#### Scenario: Kategorie-Seeding scheitert

- **WHEN** die Identitätsmigration erfolgreich war und `seedDefaultCategories` ein `Err` liefert
- **THEN** beginnt die App weder Modellprüfung noch Navigation
- **AND** zeigt sie den Einrichtungsfehler mit einer Retry-Aktion

#### Scenario: Bootstrap wird nach einem Teilfehler wiederholt

- **WHEN** Nutzer nach einem Migrations- oder Seeding-Fehler Retry wählen
- **THEN** führt die App die idempotenten Schritte erneut in derselben Reihenfolge aus
- **AND** erzeugt weder doppelte Kategorien noch eine zweite Nutzeridentität

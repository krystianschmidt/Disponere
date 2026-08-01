## ADDED Requirements

### Requirement: Queue-Start setzt einen durablen Recovery-Anker voraus

Ein frischer Audio- oder Textjob MUST seinen Recording-Anker erfolgreich
persistieren, bevor er als `queued` gilt oder eine Pipeline-Stufe startet. Ein
fehlgeschlagener Anchor-Write MUST sichtbar und retrybar bleiben und darf keine
scheinbar durable Job-Karte erzeugen.

#### Scenario: Anchor-Write ist erfolgreich

- **WHEN** ein neuer Job eingereiht wird und `saveRecording` ein `Ok` liefert
- **THEN** erscheint der Job mit derselben Recording-ID als `queued`
- **AND** darf die Pipeline ihn starten
- **AND** kann der Recovery-Service ihn nach einem Neustart finden

#### Scenario: Anchor-Write scheitert

- **WHEN** `saveRecording` für den neuen Recovery-Anker ein `Err` liefert
- **THEN** startet die Pipeline den Job nicht
- **AND** zeigt der Processing-Screen einen expliziten Retry-Fehler statt einer durablen Job-Karte
- **AND** bleibt eine Audio-WAV nur bis Retry oder Verlassen im Besitz des Processing-Screens

#### Scenario: Transkription scheitert nach durablem Anker

- **WHEN** die Transkription für einen Audiojob mit vorhandenem Recovery-Anker ein `Err` liefert
- **THEN** bleibt der Job fatal fehlgeschlagen und retrybar sichtbar
- **AND** bleiben Anker, Recording-ID und WAV bis zu einem erfolgreichen Retry oder expliziten Job-Abbruch erhalten
- **AND** verwendet ein Retry dieselbe Recording-ID und dieselbe WAV statt einen zweiten Eintrag anzulegen

### Requirement: Statement-Ereignisse bezeichnen persistierte Daten

Die Pipeline MUST `PipelineStatementReady` nur für Statements veröffentlichen,
die gemeinsam mit dem finalen Recording erfolgreich persistiert wurden. Bei
einem fehlgeschlagenen Paket-Commit MUST sie keine Statement-Ready-Ereignisse aus
diesem Versuch veröffentlichen.

#### Scenario: Atomarer Paket-Commit scheitert

- **WHEN** das Persistieren des verarbeiteten Recording-/Statement-Pakets ein `Err` liefert
- **THEN** emittiert die Pipeline weder `PipelineStatementReady` noch `PipelineDone` für diesen Versuch
- **AND** markiert der Active Job den Persistenzfehler als fatal und retrybar

#### Scenario: Atomarer Paket-Commit gelingt

- **WHEN** Recording und vollständige Statement-Liste in einer Transaktion persistiert wurden
- **THEN** veröffentlicht die Pipeline die persistierten Statements in ihrer Segmentreihenfolge
- **AND** emittiert danach genau ein `PipelineDone`

## MODIFIED Requirements

### Requirement: Completion is persistent and explicit

The pipeline SHALL atomically replace the statements of a processed entry and
persist that entry as `ready` before it emits `PipelineDone`. It SHALL retain the
entry as `ready` until the user confirms it, and SHALL expose journal entries
only after they reach `done`.

#### Scenario: The app closes before confirmation

- **WHEN** processing completed but the user has not confirmed the result
- **THEN** restarting the app recovers the entry as ready for review
- **AND** the entry is not silently shown as an accepted journal entry

#### Scenario: Final package persistence fails

- **WHEN** replacing statements or persisting the final `ready` recording fails
- **THEN** the whole final package write is rolled back
- **AND** the durable raw-transcript anchor and any previously consistent statement set remain recoverable
- **AND** the pipeline does not emit `PipelineDone`

#### Scenario: Resume replaces an interrupted statement set

- **WHEN** recovery reprocesses an interrupted entry successfully
- **THEN** old statements are replaced by the new complete set in the same transaction as the `ready` recording
- **AND** no mixture of old and new statements becomes observable

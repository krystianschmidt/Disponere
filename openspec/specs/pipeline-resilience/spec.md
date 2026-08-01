# Pipeline Resilience Specification

## Purpose

Diese Capability definiert Datenhaltbarkeit und Teilfehlerverhalten der
Aufnahme-Pipeline.

## Requirements

### Requirement: Raw transcript is durable first

The pipeline MUST persist the raw transcript before cleanup, classification or
summarization begins.

#### Scenario: A downstream stage fails

- **WHEN** cleanup, classification or summarization fails after transcription
- **THEN** the raw transcript remains recoverable
- **AND** the failure is reported for the affected stage without deleting the entry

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

### Requirement: Job-Retry ist single-flight und statusgerecht

Der Active-Job-Controller MUST einen Retry pro Job-ID vor asynchronem I/O
reservieren und MUST während dieser Reservierung weitere Retry-Aufrufe für
denselben Job idempotent behandeln. Nach dem Laden des persistenten Recordings
MUST er den Folgepfad aus dessen Verarbeitungsstatus ableiten. Ein Retry MUST
einen zwischenzeitlich entfernten Job entfernt lassen und darf niemals mehr als
einen aktiven Pipeline-Lauf für dieselbe Job-ID erzeugen.

#### Scenario: Parallele Retry-Aufrufe treffen denselben Fehlerjob

- **WHEN** zwei oder mehr Retry-Aufrufe für dieselbe Job-ID überlappen, während der persistente Zustand geladen wird
- **THEN** reserviert genau ein Aufruf den Job und führt höchstens einen `getRecording`-Read für diesen Retry aus
- **AND** wird der Job höchstens einmal als `queued` beziehungsweise `running` veröffentlicht
- **AND** verändern die übrigen Aufrufe weder die Reservierung noch den sichtbaren Fehlerzustand

#### Scenario: Retry-Read scheitert

- **WHEN** der reservierende Retry das persistente Recording nicht laden kann
- **THEN** bleibt genau eine sichtbare und erneut retrybare Fehlerkarte erhalten
- **AND** startet keine Pipeline-Stufe
- **AND** bleiben der durable Anker und sein bisheriger Inhalt unverändert

#### Scenario: Job wird während des Retry-Reads entfernt

- **WHEN** Cancel, Clear oder Alles-löschen den Job entfernt, während sein Retry-Read noch offen ist
- **THEN** darf der spätere Abschluss des Reads den Job nicht wieder in die Queue einsetzen
- **AND** darf daraus keine Pipeline-Subscription entstehen

#### Scenario: Transkription wird aus vorhandenem Anker wiederholt

- **WHEN** ein Retry ein Recording mit `status='transcribing'` und vorhandener WAV lädt
- **THEN** startet genau ein STT-Lauf mit derselben Recording-ID, demselben `createdAt` und derselben WAV
- **AND** bleibt der bestehende WAV-Lifecycle bis Rohtranskript-Erfolg oder explizitem Abbruch unverändert

#### Scenario: Nachgelagerte Verarbeitung wird aus Rohtranskript fortgesetzt

- **WHEN** ein Retry ein unfertiges Recording mit durablem Rohtranskript lädt, das noch nicht `ready` ist
- **THEN** startet genau ein Resume-Lauf der nachgelagerten Pipeline-Stufen mit derselben Recording-ID
- **AND** wird keine Transkription wiederholt

#### Scenario: Eingeschränkter Job behält seine Beschränkung beim Retry

- **WHEN** ein auf eine Kategorie oder Unterkategorie beschränkter Job nach einem STT- oder Paketfehler erneut gestartet wird
- **THEN** verwendet der neue STT- beziehungsweise Resume-Lauf dieselbe Kategorie- und Unterkategorie-Beschränkung
- **AND** klassifiziert der Retry nicht unbeabsichtigt gegen alle Kategorien

#### Scenario: Fertiges Ergebnis konnte vorübergehend nicht geladen werden

- **WHEN** ein Job nur wegen eines transienten `getRecording`-Fehlers beim Öffnen seines `ready`-Ergebnisses auf `error` wechselte
- **AND** ein Retry dasselbe Recording anschließend mit `status='ready'` lädt
- **THEN** kehrt der Job ohne `queued`- oder `running`-Pipeline-Zustand nach `done` zurück
- **AND** öffnet der Processing-Screen das Ergebnis nach genau einem erfolgreichen erneuten Read
- **AND** laufen weder Transkription, Cleanup, Klassifikation, Zusammenfassung noch `completeProcessing`
- **AND** bleiben Recording, Statements und Aufgaben unverändert und es entstehen keine doppelten Aufgaben

## ADDED Requirements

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

## ADDED Requirements

### Requirement: Temporäre Markdown-Exporte werden vollständig bereinigt

Die App MUST Klartext-Markdown für das System-Share-Sheet ausschließlich in
einem app-eigenen temporären Exportverzeichnis und unter einem kollisionsfreien
internen Namen erzeugen. Sie MUST die app-eigene Datei nach Erfolg, Abbruch oder
Fehler des Share-Aufrufs löschen und MUST Reste eines Prozessabbruchs beim
nächsten Bootstrap best-effort bereinigen.

#### Scenario: Share-Sheet wird abgeschlossen

- **WHEN** das Share-Sheet nach einer Markdown-Freigabe zurückkehrt
- **THEN** existiert die von der App erzeugte temporäre Markdown-Datei nicht mehr
- **AND** darf nur die bewusst gewählte Ziel-App eine eigene Klartextkopie behalten

#### Scenario: Share-Sheet wird abgebrochen oder wirft einen Fehler

- **WHEN** der Share-Aufruf ohne erfolgreiche Übergabe zurückkehrt oder eine Exception auslöst
- **THEN** löscht die App ihre temporäre Markdown-Datei im `finally`-Pfad
- **AND** reicht einen fachlich sichtbaren Fehler weiterhin an den aufrufenden Screen zurück

#### Scenario: Prozess endet vor der Bereinigung

- **WHEN** nach einem Prozessabbruch eine Exportdatei im app-eigenen Tempverzeichnis verbleibt
- **THEN** entfernt der nächste Bootstrap diese Datei best-effort vor Nutzerinteraktion
- **AND** fasst der Cleanup keine Dateien außerhalb des dedizierten Exportverzeichnisses an

#### Scenario: Zwei Exporte besitzen denselben Anzeigenamen

- **WHEN** zwei Exporte denselben gewünschten Dateinamen verwenden
- **THEN** erhalten sie unterschiedliche interne Pfade
- **AND** kann kein Anzeigename einen Pfad außerhalb des Exportverzeichnisses auswählen

### Requirement: Jede unverschlüsselte WAV besitzt genau einen Lifecycle-Verantwortlichen

Von der Dateianlage bis zum verschlüsselten Rohtranskript MUST zu jedem Zeitpunkt
genau eine Komponente die unverschlüsselte WAV besitzen. Eine Besitzübergabe MUST
explizit erfolgen; jeder Abbau ohne Übergabe MUST Streams und Handles schließen
und die noch eigene WAV über einen idempotenten Cleanup löschen.

#### Scenario: Aufnahme wird explizit abgebrochen

- **WHEN** Nutzer System-Zurück, Abbrechen oder einen Sprachwechsel bestätigen
- **THEN** wartet die App den gemeinsamen Recording-Teardown ab
- **AND** bleiben weder offener Recorder/Stream noch eine unübergebene WAV zurück

#### Scenario: Recording-Screen wird ungeplant abgebaut

- **WHEN** der Recording-Screen ohne abgeschlossene Besitzübergabe disposed wird
- **THEN** entkoppelt der Fallback weitere Schreibzugriffe und schließt das Dateihandle
- **AND** löscht er die noch vom Screen besessene WAV

#### Scenario: Fertige WAV wird an die Verarbeitung übergeben

- **WHEN** der Recording-Screen eine finalisierte WAV an den Processing-Screen übergibt
- **THEN** löscht der anschließende Abbau des Recording-Screens diese Datei nicht
- **AND** übernimmt der Active Job den Besitz erst nach erfolgreichem Recovery-Anker

#### Scenario: Anchor-Retry wird verlassen

- **WHEN** ein Anchor-Write scheitert und Nutzer den sichtbaren Retry-Zustand verlassen
- **THEN** löscht der Processing-Screen die noch nicht an einen Active Job übergebene WAV
- **AND** verbleibt kein Job ohne persistenten Recovery-Anker

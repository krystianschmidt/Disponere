## Why

Der mit `haerte-kritische-datenpfade` eingeführte Job-Retry unterscheidet derzeit
nicht zwischen einem fehlgeschlagenen Pipeline-Lauf und einem transienten
Lesefehler beim Öffnen eines bereits `ready` persistierten Ergebnisses. Zudem
können zwei schnelle Retry-Aufrufe denselben Fehlerjob parallel neu starten
([`lib/core/di/active_job_provider.dart`](../../../lib/core/di/active_job_provider.dart),
`retry`; [`lib/features/capture/processing_screen.dart`](../../../lib/features/capture/processing_screen.dart),
`_retryJob`). Beides verletzt die Queue- und Datenhaltbarkeitsinvarianten: Ein
fertiger Eintrag kann unnötig neu verarbeitet werden, während konkurrierende
Retries zwei Pipeline-Läufe unter derselben Job-ID erzeugen können.

## What Changes

- Retry wird pro Job controllerseitig serialisiert: Nur ein Aufruf darf einen
  Fehlerjob reservieren, persistenten Zustand laden und erneut einreihen.
- Der Retry-Pfad unterscheidet den persistenten Recording-Status: Nur
  `transcribing` beziehungsweise ein unfertiger Rohtranskript-Anker startet die
  passende Pipeline erneut; `ready` kehrt ohne Reprocessing in den fertigen
  Ergebniszustand zurück.
- Ein erneut gestarteter STT- oder Resume-Lauf behält die beim ursprünglichen
  Job gewählte Kategorie- und Unterkategorie-Beschränkung unverändert bei.
- Der Processing-Screen bildet den controllerseitigen Retry-Zustand ab und
  verhindert parallele Nutzeraktionen, ohne eine zweite fachliche Wahrheit über
  die Zulässigkeit eines Retries einzuführen.
- Regressionstests beweisen, dass Doppeltaps genau einen Lauf erzeugen und ein
  transienter `getRecording`-Fehler eines `ready`-Jobs weder
  `completeProcessing` noch Modellstufen oder zusätzliche Aufgaben auslöst.
- Erfolgskriterium: Zu jeder Job-ID existiert höchstens ein aktiver Pipeline-Lauf;
  ein `ready`-Eintrag bleibt bei einem reinen Lade-Retry byte- und
  beziehungsidentisch erhalten.

## Non-Goals

- Kein neues DB-Schema, kein neuer persistenter Status und keine Migration.
- Keine Änderung an Pipeline-Inhalten, Modellen, Prompts, Klassifikation,
  Aufgaben-Erkennung oder den sechs Verarbeitungssprachen.
- Keine Neugestaltung der Queue, des Recovery-Service oder der Fehler-UI; nur
  die bestehende Retry-Aktion und ihre Zustandssemantik werden gehärtet.
- Keine Änderung am WAV-Besitz: Der bestehende STT-Retry behält weiterhin
  denselben `transcribing`-Anker und dieselbe WAV bis Erfolg oder Abbruch.

## Capabilities

### New Capabilities

Keine.

### Modified Capabilities

- `pipeline-resilience`: Retry wird single-flight ausgeführt und richtet sich
  nach dem persistenten Verarbeitungszustand; ein `ready`-Lesefehler darf keine
  erneute Pipeline-Verarbeitung auslösen.

## Impact

- **Code:** `lib/core/di/active_job_provider.dart` und
  `lib/features/capture/processing_screen.dart`; gegebenenfalls eine kleine
  interne Fehler-/Retry-Zustandsdarstellung im Active Job.
- **Tests:** gezielte Controller-/Widgettests in `test/features/minimize_test.dart`
  und bei Bedarf Recovery-/Pipeline-Assertions; kein App-/Python-SYNC-Paar ist
  fachlich betroffen.
- **Privacy/Security:** Kein neuer Klartextpfad und keine externe Übertragung.
  Das Verhindern unnötiger Reprocessing-Läufe reduziert vielmehr die Dauer und
  Anzahl lokaler Zugriffe auf sensible Eintragsdaten.
- **Persistenz/Recovery/Rückwärtskompatibilität:** Keine Format- oder
  Datenmigration. Bestehende `transcribing`-, unfertige Rohtranskript- und
  `ready`-Zeilen bleiben lesbar; nur die Auswahl des korrekten Retry-Pfads wird
  präzisiert. Rollback erfolgt als gemeinsamer Code-Rollback.
- **Offline/Betrieb:** Vollständig on-device und offline. Keine Dependency-,
  Plattform- oder Berechtigungsänderung; das normale Host-Gate genügt, ergänzt
  um die neuen deterministischen Race-/Failure-Injection-Tests.

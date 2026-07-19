import 'dart:async';

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/l10n/app_localizations.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Lebenszyklus eines Jobs in der Warteschlange.
enum JobStatus {
  /// Eingereiht, wartet auf einen freien Verarbeitungs-Slot (es läuft noch ein
  /// anderer Job — es wird bewusst NUR EINER gleichzeitig verarbeitet, sonst
  /// wäre die Last (Whisper + Qwen + e5 doppelt) fürs Gerät zu hoch).
  queued,

  /// Läuft gerade durch die Pipeline (Transkribieren → … → Zusammenfassen).
  running,

  /// Pipeline durch, Eintrag persistiert (`recordingId` gesetzt) — wartet auf
  /// die Nutzer-Bestätigung im Ergebnis-Screen (Speichern/Verwerfen).
  done,

  /// Fatal fehlgeschlagen (z. B. Transkription) — als Fehler-Karte sichtbar.
  error,
}

/// Ein Verarbeitungs-Job („Ladeprozess minimieren"). Der Fortschritt lebt hier
/// (in [ActiveJobController]) statt im `State` eines Screens, damit er die
/// Navigation überlebt: der Nutzer kann den Ladescreen wegtippen (Minimieren)
/// und weiter aufnehmen, während im Hintergrund verarbeitet wird.
class ActiveJob {
  const ActiveJob({
    required this.id,
    required this.status,
    required this.isText,
    required this.step,
    required this.statements,
    required this.categories,
    this.language = 'de',
    this.restrictCategoryId,
    this.restrictSubcategory,
    this.audioPath,
    this.rawText,
    this.error,
    this.recordingId,
    this.savedRecordingId,
  });

  /// Lokale Job-ID (kein Recording — die kommt erst mit [recordingId] bei
  /// `PipelineDone`). Identifiziert den Job in der Liste (Karten-Tap, clear).
  final String id;
  final JobStatus status;

  /// Getippte Notiz (kein STT, „Transkribieren" entfällt) vs. Aufnahme.
  final bool isText;

  /// Verarbeitungssprache DIESES Jobs — beim Aufnahme-/Tipp-Start eingefangen
  /// (RecordingScreen/TypingScreen) und hier fest verdrahtet, NICHT live aus
  /// `languageProvider` nachgelesen. Grund: ändert der Nutzer die App-Sprache,
  /// während dieser Job minimiert/in der Queue wartet, darf sich seine
  /// Verarbeitungssprache nicht mehr unter ihm ändern — sonst transkribiert
  /// Whisper mit dem falschen Sprach-Flag und die Sprach-Guards (Cleanup/
  /// Summary/Titel) verwerfen fast alles (Geräte-Befund 2026-07-18).
  final String language;

  /// Aktueller Stufen-Index (0 = erste Stufe aktiv, `totalSteps` = alles fertig).
  final int step;
  final List<Statement> statements;
  final List<Category> categories;
  final String? restrictCategoryId;
  final String? restrictSubcategory;

  // Eingangsquelle — für die verzögerte Verarbeitung aus der Queue aufbewahrt.
  final String? audioPath;
  final String? rawText;

  final Object? error;

  /// Non-null erst nach `PipelineDone` — der Eintrag ist dann vollständig
  /// gespeichert und über `repositoryProvider.getRecording` abrufbar.
  final String? recordingId;

  /// Id des FRÜH persistierten (noch unfertigen) Eintrags — gesetzt ab
  /// [PipelineRecordingSaved], also lange vor [recordingId]. Nur fürs Aufräumen
  /// beim Abbruch: der Teil-Eintrag (raw_transcript + evtl. Statements) wird
  /// darüber gelöscht. Kein Signal für „fertig".
  final String? savedRecordingId;

  bool get done => status == JobStatus.done;
  int get totalSteps => isText ? 3 : 4;

  ActiveJob copyWith({
    JobStatus? status,
    int? step,
    List<Statement>? statements,
    List<Category>? categories,
    Object? error,
    String? recordingId,
    String? savedRecordingId,
  }) =>
      ActiveJob(
        id: id,
        status: status ?? this.status,
        isText: isText,
        step: step ?? this.step,
        statements: statements ?? this.statements,
        categories: categories ?? this.categories,
        language: language,
        restrictCategoryId: restrictCategoryId,
        restrictSubcategory: restrictSubcategory,
        audioPath: audioPath,
        rawText: rawText,
        error: error ?? this.error,
        recordingId: recordingId ?? this.recordingId,
        savedRecordingId: savedRecordingId ?? this.savedRecordingId,
      );
}

/// Stufen-Labels wie im (früheren) `_steps`-Getter von ProcessingScreen —
/// gemeinsam genutzt von ProcessingScreen und der Job-Karte (Home/Journal).
List<String> stepLabels(AppLocalizations l10n, {required bool isText}) => [
      if (!isText) l10n.stepTranscribe,
      l10n.stepClean,
      l10n.stepClassify,
      l10n.stepSummarize,
    ];

/// Verwaltet die Warteschlange der Verarbeitungs-Jobs. Es wird stets höchstens
/// EIN Job gleichzeitig verarbeitet (Geräte-Last); weitere warten als `queued`
/// und starten automatisch, sobald der laufende fertig ist.
class ActiveJobController extends StateNotifier<List<ActiveJob>> {
  ActiveJobController(this._ref) : super(const []);
  final Ref _ref;
  StreamSubscription<PipelineEvent>? _sub;
  static const _uuid = Uuid();

  ActiveJob? _byId(String id) {
    for (final j in state) {
      if (j.id == id) return j;
    }
    return null;
  }

  void _update(String id, ActiveJob Function(ActiveJob) f) {
    state = [
      for (final j in state)
        if (j.id == id) f(j) else j,
    ];
  }

  /// Reiht einen neuen Job ein. Genau EINE Quelle: [audioPath] ODER [rawText].
  /// Gibt die Job-ID zurück (ProcessingScreen merkt sie sich, um genau diesen
  /// Job anzuzeigen). Startet die Verarbeitung, falls gerade kein Job läuft —
  /// sonst wartet der Job (`queued`).
  String enqueue({
    String? audioPath,
    String? rawText,
    String language = 'de',
    String? restrictCategoryId,
    String? restrictSubcategory,
  }) {
    assert((audioPath != null) != (rawText != null),
        'Entweder audioPath ODER rawText angeben');
    final id = _uuid.v4();
    state = [
      ...state,
      ActiveJob(
        id: id,
        status: JobStatus.queued,
        isText: rawText != null,
        step: 0,
        statements: const [],
        categories: const [],
        language: language,
        restrictCategoryId: restrictCategoryId,
        restrictSubcategory: restrictSubcategory,
        audioPath: audioPath,
        rawText: rawText,
      ),
    ];
    _startNextIfIdle();
    return id;
  }

  void _startNextIfIdle() {
    for (final j in state) {
      if (j.status == JobStatus.running) return; // Slot belegt
    }
    String? nextId;
    for (final j in state) {
      if (j.status == JobStatus.queued) {
        nextId = j.id;
        break; // ältester wartender Job zuerst (FIFO)
      }
    }
    if (nextId != null) unawaited(_run(nextId));
  }

  Future<void> _run(String id) async {
    _update(id, (j) => j.copyWith(status: JobStatus.running));

    // Seitenübergang (Push von ProcessingScreen) erst flüssig auslaufen lassen,
    // bevor die schwere Transkription den Thread belastet — sonst ruckelt der
    // Wechsel. (Bei aus der Queue nachrückenden Jobs harmlos.)
    await Future<void>.delayed(const Duration(milliseconds: 400));
    var job = _byId(id);
    if (job == null) {
      _startNextIfIdle();
      return; // zwischenzeitlich verworfen
    }

    final repo = _ref.read(repositoryProvider);
    final userId = _ref.read(currentUserIdProvider);
    final catsResult = await repo.getCategories(userId: userId);
    final categories = catsResult.isErr ? const <Category>[] : catsResult.value;
    job = _byId(id);
    if (job == null) {
      _startNextIfIdle();
      return;
    }
    _update(id, (j) => j.copyWith(categories: categories));

    final pipeline = _ref.read(pipelineProvider);
    // NICHT `_ref.read(languageProvider)` — das wäre die AKTUELLE App-Sprache im
    // Moment des Job-Starts, nicht die Sprache, in der der Nutzer gesprochen/
    // getippt hat. Bei einem Sprachwechsel während dieser Job minimiert/in der
    // Queue wartet, würde sonst z.B. Whisper mit falschem Sprach-Flag
    // transkribieren. `job.language` ist beim Aufnahme-/Tipp-Start eingefangen.
    final language = job.language;
    final stream = job.isText
        ? pipeline.runFromText(
            rawText: job.rawText!,
            userId: userId,
            categories: categories,
            restrictCategoryId: job.restrictCategoryId,
            restrictSubcategory: job.restrictSubcategory,
            language: language,
          )
        : pipeline.run(
            audioPath: job.audioPath!,
            userId: userId,
            categories: categories,
            restrictCategoryId: job.restrictCategoryId,
            restrictSubcategory: job.restrictSubcategory,
            language: language,
          );

    // Bei Text-Eingabe ist „Transkribieren" nicht in der Liste → Stufen-Index
    // um 1 nach vorn schieben.
    final off = job.isText ? 1 : 0;
    await _sub?.cancel();
    _sub = stream.listen(
      (event) {
        final cur = _byId(id);
        if (cur == null) return; // Job zwischenzeitlich verworfen
        switch (event) {
          case PipelineStage(:final stage):
            final newStep = switch (stage) {
              ProcessingStatus.transcribing => 0,
              ProcessingStatus.cleaning => 1 - off,
              ProcessingStatus.classifying => 2 - off,
              ProcessingStatus.summarizing => 3 - off,
              _ => cur.step,
            };
            _update(id, (j) => j.copyWith(step: newStep));
          case PipelineRecordingSaved(:final recordingId):
            // Teil-Eintrag existiert nun in der DB — Id merken, damit ein
            // Abbruch ihn aufräumen kann (noch KEIN „fertig").
            _update(id, (j) => j.copyWith(savedRecordingId: recordingId));
          case PipelineStatementReady(:final statement):
            _update(id, (j) => j.copyWith(statements: [...j.statements, statement]));
          case PipelineError(:final stage, :final error):
            if (stage == ProcessingStatus.transcribing) {
              // Fataler Fehler: kein PipelineDone folgt danach.
              _update(id, (j) => j.copyWith(status: JobStatus.error, error: error));
            } else {
              // Nicht-fatale Stufen-Fehler (Cleanup/Classify): die Pipeline
              // fällt auf Rohtext/ohne-Kategorie zurück — nicht stumm bleiben.
              vlog('[ActiveJob] Stufen-Fehler ($stage), fahre mit Fallback fort: $error');
            }
          case PipelineDone(:final recordingId):
            _update(id, (j) => j.copyWith(
                status: JobStatus.done, step: j.totalSteps, recordingId: recordingId));
        }
      },
      onError: (Object e) {
        _update(id, (j) => j.copyWith(status: JobStatus.error, error: e));
      },
      onDone: () {
        // Slot frei → nächsten wartenden Job starten.
        _sub = null;
        _startNextIfIdle();
      },
    );
    // Schmale Lücke: wurde der Job zwischen dem letzten _byId-Check und diesem
    // listen abgebrochen (cancel entfernt ihn aus state), stoppt niemand die
    // gerade erzeugte Subscription — die Pipeline liefe mit ihren DB-Writes
    // komplett durch. Darum hier sofort prüfen und ggf. abbauen.
    if (_byId(id) == null) {
      unawaited(_sub?.cancel());
      _sub = null;
      _startNextIfIdle();
    }
  }

  /// Setzt einen Fehler nachträglich (z. B. wenn das Laden des fertigen
  /// Eintrags nach `PipelineDone` fehlschlägt).
  void setError(String id, Object error) =>
      _update(id, (j) => j.copyWith(status: JobStatus.error, error: error));

  /// Bricht einen Job ab (Nutzer-Abbruch auf dem Ladeschirm). Stoppt die
  /// laufende Pipeline WIRKLICH (Subscription cancel → die async*-Pipeline hält
  /// an der nächsten Stufengrenze; nach `await cancel()` sind keine weiteren
  /// DB-Writes mehr unterwegs), löscht den früh persistierten Teil-Eintrag
  /// (raw_transcript + evtl. Statements), nimmt den Job aus der Liste und lässt
  /// den nächsten wartenden Job nachrücken. Auch für `queued`-Jobs (dann nur
  /// aus der Liste nehmen — es lief noch keine Verarbeitung).
  Future<void> cancel(String id) async {
    final job = _byId(id);
    if (job == null) return;
    final wasRunning = job.status == JobStatus.running;
    // Zuerst aus der Liste nehmen: ein evtl. gerade anlaufender _run sieht dann
    // `_byId(id) == null` und bricht von selbst ab (auch die Listen-Lücke).
    state = [
      for (final j in state)
        if (j.id != id) j,
    ];
    if (wasRunning) {
      // Warten, bis die Pipeline wirklich steht — danach schreibt sie nichts mehr.
      await _sub?.cancel();
      _sub = null;
    }
    // Teil-Eintrag entfernen, damit keine halbe Notiz zurückbleibt (best-effort).
    final recId = job.savedRecordingId ?? job.recordingId;
    if (recId != null) {
      await _ref.read(repositoryProvider).deleteRecording(recId);
    }
    if (wasRunning) _startNextIfIdle();
  }

  /// Job abgeschlossen (gespeichert/verworfen) — verschwindet aus Home/Journal,
  /// der fertige Eintrag zeigt sich fortan normal. Läuft (defensiv) der gerade
  /// aktive Job weg, wird die Subscription abgebrochen und der nächste gestartet.
  void clear(String id) {
    final job = _byId(id);
    state = [
      for (final j in state)
        if (j.id != id) j,
    ];
    if (job?.status == JobStatus.running) {
      unawaited(_sub?.cancel());
      _sub = null;
      _startNextIfIdle();
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }
}

final activeJobProvider =
    StateNotifierProvider<ActiveJobController, List<ActiveJob>>((ref) {
  return ActiveJobController(ref);
});

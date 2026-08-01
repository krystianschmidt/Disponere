import 'dart:async';
import 'dart:io';

import 'package:disponere/core/background/processing_foreground_service.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/l10n/app_localizations.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter/widgets.dart' show Locale;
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

  /// Ein Retry hat den Fehlerjob vor dem persistenten Read exklusiv
  /// reserviert. Rein transient: Recovery richtet sich weiterhin allein nach
  /// dem persistenten [ProcessingStatus].
  retrying,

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
    this.recoverFrom,
    this.runRecordingId,
    this.runCreatedAt,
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

  /// Der fertige, über `repositoryProvider.getRecording` abrufbare Eintrag —
  /// gesetzt bei `PipelineDone` (frischer Job) bzw. sofort bei einer wieder-
  /// hergestellten „fertig zur Ansicht"-Karte ([enqueueReadyForReview]). Bis
  /// dahin null; der noch unfertige Anker steckt derweil in [savedRecordingId].
  final String? recordingId;

  /// Id des FRÜH persistierten (noch unfertigen) Eintrags — gesetzt ab
  /// [PipelineRecordingSaved], also lange vor [recordingId]. Nur fürs Aufräumen
  /// beim Abbruch: der Teil-Eintrag (raw_transcript + evtl. Statements) wird
  /// darüber gelöscht. Kein Signal für „fertig".
  final String? savedRecordingId;

  /// Crash-Recovery: die abgebrochene Aufnahme, die dieser Job fortsetzt (statt
  /// neu zu starten). `status == transcribing` → erneut transkribieren (aus
  /// `audioPath`); sonst (cleaning/classifying/summarizing) → Stufen 2–4 aus dem
  /// gespeicherten Rohtranskript neu. null bei normalen (frischen) Jobs.
  final Recording? recoverFrom;

  /// Fürs Persistieren des DURABLEN ANKERS eines frischen Jobs: schon beim
  /// Einreihen wird eine Recording-Zeile (transcribing bzw. cleaning) mit dieser
  /// Id/Zeit gespeichert, damit auch eine WARTENDE (queued) Aufnahme einen
  /// App-Neustart überlebt (Recovery findet sie). Die Pipeline nutzt genau diese
  /// Id/createdAt weiter (kein zweiter Eintrag). null bei Recovery-Jobs (die
  /// tragen die vorhandene Zeile in [recoverFrom]).
  final String? runRecordingId;
  final DateTime? runCreatedAt;

  bool get done => status == JobStatus.done;
  int get totalSteps => isText ? 3 : 4;

  /// Aufnahmezeit dieses Jobs (für die Sortierung der Karten). NICHT die
  /// Einreih-Position nehmen: die Recovery reiht Jobs in DB-Reihenfolge ein
  /// (`created_at DESC`), sodass die Liste dann verdreht wäre.
  DateTime? get startedAt => runCreatedAt ?? recoverFrom?.createdAt;

  ActiveJob copyWith({
    JobStatus? status,
    int? step,
    List<Statement>? statements,
    List<Category>? categories,
    Object? error,
    bool clearError = false,
    String? recordingId,
    String? savedRecordingId,
  }) => ActiveJob(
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
    error: clearError ? null : error ?? this.error,
    recordingId: recordingId ?? this.recordingId,
    savedRecordingId: savedRecordingId ?? this.savedRecordingId,
    recoverFrom: recoverFrom,
    runRecordingId: runRecordingId,
    runCreatedAt: runCreatedAt,
  );
}

/// Job-Karten IMMER neueste Aufnahme zuerst. Bewusst nach [ActiveJob.startedAt]
/// statt nach der Listen-Position: beim App-Start reiht die Recovery die Jobs in
/// DB-Reihenfolge ein (`created_at DESC`), die Liste wäre sonst verdreht — dann
/// stünde z. B. eine ältere „fertig zur Ansicht"-Karte über der neueren, noch
/// ladenden Aufnahme (Geräte-Befund). Jobs ohne Zeit (Altfälle) hängen hinten an.
List<ActiveJob> jobsNewestFirst(List<ActiveJob> jobs) {
  final sorted = [...jobs];
  sorted.sort((a, b) {
    final ta = a.startedAt;
    final tb = b.startedAt;
    if (ta == null && tb == null) return 0;
    if (ta == null) return 1;
    if (tb == null) return -1;
    return tb.compareTo(ta); // neueste zuerst
  });
  return sorted;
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
  static const _foreground = ProcessingForegroundService();
  bool _serviceWanted = false;

  ActiveJob? _byId(String id) {
    for (final j in state) {
      if (j.id == id) return j;
    }
    return null;
  }

  /// EINZIGER Weg, die Job-Liste zu setzen — hält den Foreground-Service in
  /// Sync (siehe [_syncForegroundService]).
  void _setJobs(List<ActiveJob> jobs) {
    state = jobs;
    _syncForegroundService();
  }

  /// Meldet, ob die App gerade sichtbar ist. Solange sie im VORDERGRUND ist,
  /// braucht es keinen Foreground-Service (Android friert nichts ein) — und
  /// vor allem keine Benachrichtigung. Erst beim Verlassen der App wird er
  /// gestartet, beim Zurückkommen wieder gestoppt.
  void setAppForeground(bool inForeground) {
    if (_appInForeground == inForeground) return;
    _appInForeground = inForeground;
    vlog(
      '[Foreground] App ${inForeground ? 'VORDERGRUND' : 'HINTERGRUND'} '
      '(Jobs aktiv: ${state.any((j) => j.status == JobStatus.running || j.status == JobStatus.queued)})',
    );
    _syncForegroundService();
  }

  bool _appInForeground = true;

  /// Hält den Foreground-Service genau dann, wenn Arbeit läuft/wartet UND die
  /// App im Hintergrund ist — damit Android den Prozess nicht einfriert (sonst
  /// pausiert die Verarbeitung, bis der Nutzer die App wieder öffnet). Im
  /// Vordergrund oder bei leerer Queue wird er gestoppt (Benachrichtigung weg).
  /// Nur bei ECHTEN Wechseln (nicht bei jedem Stufen-Update).
  void _syncForegroundService() {
    final hasWork = state.any(
      (j) => j.status == JobStatus.running || j.status == JobStatus.queued,
    );
    final wanted = hasWork && !_appInForeground;
    if (wanted == _serviceWanted) return;
    _serviceWanted = wanted;
    if (!wanted) {
      unawaited(_foreground.ensureStopped());
      return;
    }
    // Benachrichtigungstext in der App-Sprache (kein BuildContext hier).
    final l10n = lookupAppLocalizations(Locale(_ref.read(languageProvider)));
    unawaited(
      _foreground.ensureRunning(
        title: l10n.processingNotificationTitle,
        text: l10n.processingNotificationText,
      ),
    );
  }

  void _update(String id, ActiveJob Function(ActiveJob) f) {
    _setJobs([
      for (final j in state)
        if (j.id == id) f(j) else j,
    ]);
  }

  /// Persistiert zuerst den Recovery-Anker und reiht den Job ausschließlich
  /// nach dessen `Ok` ein. Bis dahin bleibt der Eingang im Besitz des
  /// ProcessingScreens und keine Job-Karte behauptet Dauerhaftigkeit.
  Future<Result<String>> enqueue({
    String? audioPath,
    String? rawText,
    String language = 'de',
    String? restrictCategoryId,
    String? restrictSubcategory,
  }) async {
    assert(
      (audioPath != null) != (rawText != null),
      'Entweder audioPath ODER rawText angeben',
    );
    final id = _uuid.v4();
    final isText = rawText != null;
    final recId = _uuid.v4();
    final now = DateTime.now();

    // DURABLER ANKER zuerst speichern (nicht erst, wenn der Job LÄUFT): so
    // überlebt auch eine WARTENDE Aufnahme in der Queue einen App-Neustart —
    // der RecoveryService findet sie und nimmt sie wieder auf. Audio → Anker
    // `transcribing` (STT steht noch aus); Text → `cleaning` (Text IST das
    // Rohtranskript). Die Pipeline nutzt genau diese Id/createdAt weiter (kein
    // Zweit-Eintrag). Der Write wird bewusst abgewartet: erst sein `Ok` macht
    // die Aufnahme recoveryfähig und damit berechtigt für eine Job-Karte.
    final anchor = Recording(
      id: recId,
      userId: _ref.read(currentUserIdProvider),
      createdAt: now,
      updatedAt: now,
      audioPath: audioPath,
      rawTranscript: isText ? rawText.trim() : '',
      status: isText
          ? ProcessingStatus.cleaning
          : ProcessingStatus.transcribing,
      language: language,
    );
    final anchorResult = await _ref
        .read(repositoryProvider)
        .saveRecording(anchor);
    if (anchorResult.isErr) return Err(anchorResult.error);

    // Benachrichtigungs-Erlaubnis JETZT holen — hier ist die App garantiert im
    // Vordergrund, der System-Dialog also beantwortbar. Beim späteren Verlassen
    // der App wäre es zu spät (der Dialog bliebe offen, und ohne Erlaubnis
    // beendet Android den Foreground-Service sofort wieder). Einmalig: danach
    // ist der Aufruf nur noch ein Status-Abruf.
    unawaited(_foreground.ensurePermission());

    _setJobs([
      ...state,
      ActiveJob(
        id: id,
        status: JobStatus.queued,
        isText: isText,
        step: 0,
        statements: const [],
        categories: const [],
        language: language,
        restrictCategoryId: restrictCategoryId,
        restrictSubcategory: restrictSubcategory,
        audioPath: audioPath,
        rawText: rawText,
        runRecordingId: recId,
        runCreatedAt: now,
        // Ab jetzt bekannt (Anker existiert) → Abbruch räumt ihn, Timeline
        // versteckt ihn schon vor PipelineRecordingSaved.
        savedRecordingId: recId,
      ),
    ]);
    _startNextIfIdle();
    return Ok(id);
  }

  /// Startet einen fatal fehlgeschlagenen Job aus seinem persistenten Anker neu.
  /// Nach einem finalen Paketfehler ist die WAV bereits gelöscht, das
  /// Rohtranskript aber sicher gespeichert → dann läuft `resume` (Stufen 2–4).
  Future<Result<void>> retry(String id) async {
    var job = _byId(id);
    if (job != null &&
        (job.status == JobStatus.retrying ||
            job.status == JobStatus.queued ||
            job.status == JobStatus.running)) {
      return const Ok(null);
    }
    final recordingId = job?.savedRecordingId ?? job?.recordingId;
    if (job == null || job.status != JobStatus.error || recordingId == null) {
      return Err(StateError('Job $id ist nicht retrybar'));
    }

    // Synchron vor dem ersten await reservieren. So kann kein zweiter Aufruf
    // denselben persistenten Anker lesen oder den Job erneut einreihen.
    _update(
      id,
      (current) =>
          current.copyWith(status: JobStatus.retrying, clearError: true),
    );
    final recordingResult = await _ref
        .read(repositoryProvider)
        .getRecording(recordingId);
    if (!mounted) return const Ok(null);
    job = _byId(id);
    if (job == null || job.status != JobStatus.retrying) {
      return const Ok(null);
    }
    if (recordingResult.isErr) {
      _update(
        id,
        (current) => current.copyWith(
          status: JobStatus.error,
          error: recordingResult.error,
        ),
      );
      return Err(recordingResult.error);
    }
    final recording = recordingResult.value;

    if (recording.status == ProcessingStatus.ready) {
      _update(
        id,
        (current) => current.copyWith(
          status: JobStatus.done,
          recordingId: recording.id,
          savedRecordingId: recording.id,
          clearError: true,
        ),
      );
      return const Ok(null);
    }

    final sttResume = recording.status == ProcessingStatus.transcribing;
    final hasDurableRawTranscript =
        recording.rawTranscript.trim().isNotEmpty &&
        (recording.status == ProcessingStatus.cleaning ||
            recording.status == ProcessingStatus.classifying ||
            recording.status == ProcessingStatus.summarizing);
    if (!sttResume && !hasDurableRawTranscript) {
      final error = StateError(
        'Recording ${recording.id} mit Status ${recording.status.name} '
        'ist nicht retrybar',
      );
      _update(
        id,
        (current) => current.copyWith(status: JobStatus.error, error: error),
      );
      return Err(error);
    }

    final retryJob = ActiveJob(
      id: job.id,
      status: JobStatus.queued,
      isText: !sttResume,
      step: 0,
      statements: const [],
      categories: job.categories,
      language: recording.language,
      restrictCategoryId: job.restrictCategoryId,
      restrictSubcategory: job.restrictSubcategory,
      savedRecordingId: recording.id,
      recoverFrom: recording,
      runRecordingId: recording.id,
      runCreatedAt: recording.createdAt,
    );
    _setJobs([
      for (final current in state)
        if (current.id == id) retryJob else current,
    ]);
    _startNextIfIdle();
    return const Ok(null);
  }

  /// Crash-Recovery: reiht eine beim App-Absturz abgebrochene Aufnahme wieder
  /// ein (aus dem persistierten Anker). Läuft danach wie ein minimierter Job
  /// (Job-Karte in Home/Journal → antippen → Ergebnis → Speichern). [recording]
  /// ist die unfertige DB-Zeile (status != done).
  String enqueueRecovery(Recording recording) {
    final id = _uuid.v4();
    // status=transcribing → STT-Resume (4 Schritte); sonst Rohtranskript da →
    // nur Stufen 2–4 (wie eine getippte Notiz, 3 Schritte).
    final sttResume = recording.status == ProcessingStatus.transcribing;
    _setJobs([
      ...state,
      ActiveJob(
        id: id,
        status: JobStatus.queued,
        isText: !sttResume,
        step: 0,
        statements: const [],
        categories: const [],
        language: recording.language,
        // audioPath/rawText NICHT setzen: der Recovery-Pfad in _run liest die
        // Quelle aus recoverFrom (recording.audioPath bzw. -.rawTranscript).
        savedRecordingId: recording.id,
        recoverFrom: recording,
      ),
    ]);
    _startNextIfIdle();
    return id;
  }

  /// Crash-Recovery einer FERTIG verarbeiteten, aber noch nicht bestätigten
  /// Notiz (`status == ready`): sie kommt genau so zurück, wie sie vor dem
  /// App-Schließen stand — als „fertig zur Ansicht"-Karte. Es wird NICHTS neu
  /// verarbeitet; Statements/Kategorien werden nur nachgeladen, damit der
  /// Ergebnis-Screen sie zeigt.
  String enqueueReadyForReview(Recording recording) {
    final id = _uuid.v4();
    _setJobs([
      ...state,
      ActiveJob(
        id: id,
        status: JobStatus.done, // fertig — wartet nur auf „Speichern"
        isText:
            false, // rein kosmetisch (Schritt-Anzeige), Job ist ohnehin durch
        step: 4,
        statements: const [],
        categories: const [],
        language: recording.language,
        recordingId: recording.id,
        savedRecordingId: recording.id,
        // Aufnahmezeit MITGEBEN, sonst hat die Karte keine Zeit und rutscht
        // beim App-Neustart ans Ende — die Reihenfolge der Karten änderte sich
        // dadurch gegenüber vor dem Schließen (Geräte-Befund 2026-07-24).
        runRecordingId: recording.id,
        runCreatedAt: recording.createdAt,
      ),
    ]);
    unawaited(_hydrateReadyJob(id, recording.id));
    return id; // KEIN _startNextIfIdle: hier ist nichts zu verarbeiten
  }

  // Statements + Kategorien des fertigen Eintrags nachladen (der Ergebnis-Screen
  // bekommt sie aus dem Job).
  Future<void> _hydrateReadyJob(String jobId, String recordingId) async {
    final repo = _ref.read(repositoryProvider);
    final cats = await repo.getCategories(
      userId: _ref.read(currentUserIdProvider),
    );
    final stmts = await repo.getStatementsForRecording(recordingId);
    if (_byId(jobId) == null) return; // zwischenzeitlich abgeräumt
    _update(
      jobId,
      (j) => j.copyWith(
        categories: cats.isOk ? cats.value : const [],
        statements: stmts.isOk ? stmts.value : const [],
      ),
    );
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
    // `_run` ist fire-and-forget (unawaited) und überlebt damit potenziell den
    // Notifier: wird der Container während dieser 400 ms entsorgt, wirft jeder
    // Zugriff auf `state`. Nach JEDEM await also erst prüfen, ob wir noch leben.
    if (!mounted) return;
    var job = _byId(id);
    if (job == null) {
      _startNextIfIdle();
      return; // zwischenzeitlich verworfen
    }

    final repo = _ref.read(repositoryProvider);
    final userId = _ref.read(currentUserIdProvider);
    final catsResult = await repo.getCategories(userId: userId);
    if (!mounted) return;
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
    final recover = job.recoverFrom;
    final Stream<PipelineEvent> stream;
    if (recover != null) {
      // Crash-Recovery: entweder erneut transkribieren (STT-Fenster) oder die
      // Stufen 2–4 aus dem gespeicherten Rohtranskript neu (der Normalfall).
      stream = recover.status == ProcessingStatus.transcribing
          ? pipeline.run(
              audioPath: recover.audioPath ?? '',
              userId: userId,
              categories: categories,
              restrictCategoryId: job.restrictCategoryId,
              restrictSubcategory: job.restrictSubcategory,
              language: language,
              recordingId: recover.id,
              createdAt: recover.createdAt,
            )
          : pipeline.resume(
              recording: recover,
              userId: userId,
              categories: categories,
              restrictCategoryId: job.restrictCategoryId,
              restrictSubcategory: job.restrictSubcategory,
            );
    } else {
      // Frischer Job: die Pipeline setzt auf dem beim Einreihen gespeicherten
      // Anker auf (runRecordingId/runCreatedAt) — kein zweiter Eintrag.
      stream = job.isText
          ? pipeline.runFromText(
              rawText: job.rawText!,
              userId: userId,
              categories: categories,
              restrictCategoryId: job.restrictCategoryId,
              restrictSubcategory: job.restrictSubcategory,
              language: language,
              recordingId: job.runRecordingId,
              createdAt: job.runCreatedAt,
            )
          : pipeline.run(
              audioPath: job.audioPath!,
              userId: userId,
              categories: categories,
              restrictCategoryId: job.restrictCategoryId,
              restrictSubcategory: job.restrictSubcategory,
              language: language,
              recordingId: job.runRecordingId,
              createdAt: job.runCreatedAt,
            );
    }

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
            _update(
              id,
              (j) => j.copyWith(statements: [...j.statements, statement]),
            );
          case PipelineError(:final stage, :final error, :final fatal):
            if (fatal) {
              // Fataler Fehler: kein PipelineDone folgt danach.
              _update(
                id,
                (j) => j.copyWith(status: JobStatus.error, error: error),
              );
            } else {
              // Nicht-fatale Stufen-Fehler (Cleanup/Classify): die Pipeline
              // fällt auf Rohtext/ohne-Kategorie zurück — nicht stumm bleiben.
              vlog(
                '[ActiveJob] Stufen-Fehler ($stage), fahre mit Fallback fort: $error',
              );
            }
          case PipelineDone(:final recordingId):
            _update(
              id,
              (j) => j.copyWith(
                status: JobStatus.done,
                step: j.totalSteps,
                recordingId: recordingId,
              ),
            );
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
    _setJobs([
      for (final j in state)
        if (j.id != id) j,
    ]);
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
    _deleteJobAudio(job);
    if (wasRunning) _startNextIfIdle();
  }

  /// Audio bleibt bei einem STT-Fehler absichtlich für Retry erhalten. Erst
  /// Job-Abbruch/Alles-löschen beendet diesen Besitz und räumt die WAV auf.
  void _deleteJobAudio(ActiveJob job) {
    final audioPath = job.audioPath ?? job.recoverFrom?.audioPath;
    if (audioPath == null || audioPath.isEmpty) return;
    try {
      final file = File(audioPath);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // Best-effort; der Bootstrap-Orphan-Cleanup bleibt Fallback.
    }
  }

  /// Alle Jobs entfernen (z. B. „Alles löschen" in den Einstellungen räumt die
  /// zugehörigen Einträge aus der DB — die Job-Karten dürfen dann nicht als tote
  /// Karten zurückbleiben). Stoppt zuerst einen ggf. laufenden Lauf.
  Future<void> clearAll() async {
    final jobs = [...state];
    await _sub?.cancel();
    _sub = null;
    for (final job in jobs) {
      _deleteJobAudio(job);
    }
    _setJobs(const []);
  }

  /// Job abgeschlossen (gespeichert/verworfen) — verschwindet aus Home/Journal,
  /// der fertige Eintrag zeigt sich fortan normal. Läuft (defensiv) der gerade
  /// aktive Job weg, wird die Subscription abgebrochen und der nächste gestartet.
  void clear(String id) {
    final job = _byId(id);
    _setJobs([
      for (final j in state)
        if (j.id != id) j,
    ]);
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

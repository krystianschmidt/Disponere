import 'dart:io';

import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/lang/language_config.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/text/task_extraction.dart';
import 'package:disponere/core/text/text_utils.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/domain/services/classifier.dart';
import 'package:disponere/domain/services/cleanup_service.dart';
import 'package:disponere/domain/services/journal_repository.dart';
import 'package:disponere/domain/services/transcription_service.dart';
import 'package:disponere/pipeline/summary_builder.dart';
import 'package:uuid/uuid.dart';

sealed class PipelineEvent {
  const PipelineEvent();
}

final class PipelineStage extends PipelineEvent {
  const PipelineStage(this.stage);
  final ProcessingStatus stage;
}

/// Eine klassifizierte Phrase (Kategorie-Mark) wurde gespeichert — für Live-Feedback.
final class PipelineStatementReady extends PipelineEvent {
  const PipelineStatementReady(this.statement);
  final Statement statement;
}

/// Das Rohtranskript wurde FRÜH persistiert (Rohtranskript-Regel) — der Eintrag
/// existiert ab jetzt in der DB, ist aber noch unfertig. Trägt die `recordingId`
/// nach außen, damit ein Abbruch den Teil-Eintrag gezielt aufräumen kann (der
/// [PipelineDone] mit derselben Id kommt erst am Ende).
final class PipelineRecordingSaved extends PipelineEvent {
  const PipelineRecordingSaved(this.recordingId);
  final String recordingId;
}

final class PipelineError extends PipelineEvent {
  const PipelineError(this.stage, this.error);
  final ProcessingStatus stage;
  final Object error;
}

final class PipelineDone extends PipelineEvent {
  const PipelineDone(this.recordingId);
  final String recordingId;
}

class JournalPipeline {
  const JournalPipeline({
    required this.transcription,
    required this.cleanup,
    required this.classifier,
    required this.repository,
  });

  final TranscriptionService transcription;
  final CleanupService cleanup;
  final Classifier classifier;
  final JournalRepository repository;

  static const _uuid = Uuid();

  /// Schwelle für den Confidence-Gap (Top-1↔Top-2). Liegt der Gap darunter,
  /// markiert die UI die Aussage zur Bestätigung („nachfragen"). Aus Spike 3:
  /// dort lagen alle Fehlklassifikationen unter ~0.015. In Phase 1 gegen einen
  /// größeren gelabelten Satz feinkalibrieren.
  static const lowConfidenceThreshold = 0.05;

  static String _catName(List<Category> cats, String id) =>
      cats.where((c) => c.id == id).firstOrNull?.name ?? id;

  // Titel-Eingabe ohne Summary: die ersten Segmente bis ~maxChars (Segment-
  // grenzen, wie ein Cleanup-Chunk) — passt sicher in den ekv1280-Kontext.
  static String _leadingChunk(
      List<String> segments, String fallback, int maxChars) {
    if (segments.isEmpty) return fallback;
    final buf = StringBuffer();
    for (final s in segments) {
      if (buf.isNotEmpty && buf.length + s.length + 1 > maxChars) break;
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(s);
    }
    return buf.isEmpty ? segments.first : buf.toString();
  }

  // Satz-Split (Fallback, wenn Cleanup scheitert) — jeder Satz ein Teilstring.
  // Kernlogik im geteilten Helfer `splitSentences` (core/text/text_utils.dart).
  static List<String> _splitSentences(String text, String language) {
    final parts = splitSentences(text, language: language);
    return parts.isEmpty ? [text] : parts;
  }

  // Löscht die (unverschlüsselte) Audio-Datei — best-effort, wirft nie.
  // Test-Fixtures ('fixture://…', 'x.wav') existieren nicht → No-op.
  static void _discardAudio(String audioPath) {
    try {
      final f = File(audioPath);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {/* best-effort — Datei liegt im temp-Verzeichnis */}
  }

  /// Gesprochene Aufnahme: Stufe 1 (STT) + gemeinsame Stufen 2–4.
  /// [language] = Verarbeitungssprache dieser Aufnahme (aus der Einstellung
  /// beim Start; wird am Recording persistiert).
  Stream<PipelineEvent> run({
    required String audioPath,
    required String userId,
    required List<Category> categories,
    String? restrictCategoryId,
    String? restrictSubcategory,
    String language = 'de',
    // Für die Crash-Recovery: eine bestehende (status=transcribing) Aufnahme
    // erneut transkribieren, statt eine neue anzulegen. Dann existiert der Anker
    // schon → nicht noch einmal speichern, ursprüngliche createdAt beibehalten.
    String? recordingId,
    DateTime? createdAt,
  }) async* {
    final sw = Stopwatch()..start();
    final recId = recordingId ?? _uuid.v4();
    final created = createdAt ?? DateTime.now();

    // FRÜHER, DURABLER ANKER (vor der Transkription): Recording mit
    // status=transcribing + audio_path speichern, damit ein Absturz WÄHREND der
    // STT wiederaufsetzbar ist (Recovery findet die Zeile + die WAV). Bei einem
    // Recovery-Lauf (recordingId gesetzt) existiert der Anker bereits.
    if (recordingId == null) {
      final now = DateTime.now();
      final anchor = Recording(
        id: recId,
        userId: userId,
        createdAt: created,
        updatedAt: now,
        audioPath: audioPath,
        rawTranscript: '',
        status: ProcessingStatus.transcribing,
        language: language,
      );
      final anchorRes = await repository.saveRecording(anchor);
      if (anchorRes.isErr) {
        yield PipelineError(ProcessingStatus.transcribing, anchorRes.error);
        return;
      }
    }
    yield PipelineRecordingSaved(recId);

    // --- Stufe 1: Transkription ---
    yield const PipelineStage(ProcessingStatus.transcribing);
    final transcriptResult =
        await transcription.transcribe(audioPath, language: language);
    if (transcriptResult.isErr) {
      // Audio-Klartext nicht liegen lassen (harte Regel „niemals unverschlüsselt
      // speichern") UND den Anker entfernen — sonst würde die Recovery dieselbe
      // kaputte Aufnahme bei jedem Start erneut (vergeblich) zu transkribieren
      // versuchen (Endlos-Retry).
      _discardAudio(audioPath);
      await repository.deleteRecording(recId);
      yield PipelineError(ProcessingStatus.transcribing, transcriptResult.error);
      return;
    }

    yield* _processTranscript(
      recordingId: recId,
      createdAt: created,
      rawTranscript: transcriptResult.value,
      audioPath: audioPath,
      userId: userId,
      categories: categories,
      restrictCategoryId: restrictCategoryId,
      restrictSubcategory: restrictSubcategory,
      msTranscribe: sw.elapsedMilliseconds,
      language: language,
    );
  }

  /// Crash-Recovery für eine Aufnahme, deren Rohtranskript bereits persistiert
  /// ist (status cleaning/classifying/summarizing), die aber vor `done`
  /// abgebrochen wurde: die Stufen 2–4 laufen aus dem gespeicherten
  /// Rohtranskript neu (kein STT nötig). [recording] ist die abgebrochene Zeile.
  Stream<PipelineEvent> resume({
    required Recording recording,
    required String userId,
    required List<Category> categories,
  }) async* {
    yield PipelineRecordingSaved(recording.id);
    yield* _processTranscript(
      recordingId: recording.id,
      createdAt: recording.createdAt,
      rawTranscript: recording.rawTranscript,
      audioPath: '', // Audio ist längst verworfen; nur die Stufen 2–4 laufen neu
      userId: userId,
      categories: categories,
      restrictCategoryId: null,
      restrictSubcategory: null,
      msTranscribe: 0,
      language: recording.language,
    );
  }

  /// Getippte Notiz: der Text IST das Roh-Transkript — Stufe 1 (STT) entfällt,
  /// die Stufen 2–4 (Cleanup → Klassifikation → Zusammenfassung) sind identisch
  /// (Pipeline-Kontrakt: nur die Eingangsquelle variiert, keine Stufe wird
  /// übersprungen oder vermischt).
  Stream<PipelineEvent> runFromText({
    required String rawText,
    required String userId,
    required List<Category> categories,
    String? restrictCategoryId,
    String? restrictSubcategory,
    String language = 'de',
    // Wie run(): auf einem beim Einreihen gespeicherten Anker aufsetzen (Text-
    // Notizen legen den Anker als `cleaning` an) — kein zweiter Eintrag.
    String? recordingId,
    DateTime? createdAt,
  }) async* {
    final text = rawText.trim();
    if (text.isEmpty) {
      // Fatal wie ein Transkriptions-Fehler (die UI behandelt transcribing-Fehler
      // als Abbruch) — sollte durch den deaktivierten Button nie erreichbar sein.
      yield PipelineError(
          ProcessingStatus.transcribing, StateError('Leere Text-Eingabe'));
      return;
    }
    final recId = recordingId ?? _uuid.v4();
    yield PipelineRecordingSaved(recId);
    yield* _processTranscript(
      recordingId: recId,
      createdAt: createdAt ?? DateTime.now(),
      rawTranscript: text,
      audioPath: '', // kein Audio — nichts zu löschen, nichts zu persistieren
      userId: userId,
      categories: categories,
      restrictCategoryId: restrictCategoryId,
      restrictSubcategory: restrictSubcategory,
      msTranscribe: 0,
      language: language,
    );
  }

  /// Gemeinsame Stufen 2–4 für Audio- und Text-Eingang: Roh persistieren →
  /// Cleanup → Klassifikation → Zusammenfassung → Paket speichern.
  Stream<PipelineEvent> _processTranscript({
    required String recordingId,
    required DateTime createdAt,
    required String rawTranscript,
    required String audioPath,
    required String userId,
    required List<Category> categories,
    required String? restrictCategoryId,
    required String? restrictSubcategory,
    required int msTranscribe,
    String language = 'de',
  }) async* {
    final now = DateTime.now();

    // RESUME (Crash-Recovery): evtl. vorhandene (Teil-)Statements dieses Eintrags
    // aus einem abgebrochenen Lauf entfernen, damit die Stufen 2–4 sauber neu
    // aufsetzen (keine Duplikate). Bei einem frischen Lauf gibt es keine → No-op.
    final existingStmts =
        await repository.getStatementsForRecording(recordingId);
    if (existingStmts.isOk) {
      for (final s in existingStmts.value) {
        await repository.deleteStatement(s.id);
      }
    }

    // Stufen-Zeitmessung (fürs Vergleichen von Läufen; Ausgabe am Ende).
    final sw = Stopwatch()..start();
    var tPrev = 0;
    int lap() {
      final t = sw.elapsedMilliseconds;
      final d = t - tPrev;
      tPrev = t;
      return d;
    }

    // „Auf Kategorie beschränken": Ist eine Kategorie gesetzt, klassifiziert der
    // Classifier NUR gegen deren Prototyp (+ Neutral-Referenz) — er kann dann nur
    // diese Kategorie oder „keine" vergeben. Das ist ein reiner Zusatz-Pfad: ohne
    // Beschränkung bleibt die (test-gegatete) Standard-Klassifikation unverändert.
    // Voller `categories`-Kontext bleibt fürs Benennen/Loggen erhalten.
    final restrictedId = (restrictCategoryId != null &&
            categories.any((c) => c.id == restrictCategoryId))
        ? restrictCategoryId
        : null;
    final classifyCategories = restrictedId != null
        ? categories.where((c) => c.id == restrictedId).toList()
        : categories;

    // Bei „auf Unterkategorie beschränken" (nur mit Kategorie-Beschränkung
    // gültig) bekommen die zugeordneten Statements diese Unterkategorie gesetzt.
    // Ohne Beschränkung bleibt sie null — Auto-Zuordnung ist TODO(phase2).
    final forcedSub = restrictedId != null ? restrictSubcategory : null;

    vlog('[Pipeline] raw: $rawTranscript');

    // Rohtranskript SOFORT persistieren — danach darf nichts mehr verloren gehen.
    // createdAt bleibt die ursprüngliche Aufnahmezeit (bei Recovery erhalten).
    var recording = Recording(
      id: recordingId,
      userId: userId,
      createdAt: createdAt,
      updatedAt: now,
      audioPath: audioPath,
      rawTranscript: rawTranscript,
      status: ProcessingStatus.cleaning,
      language: language,
    );
    final saveResult = await repository.saveRecording(recording);
    if (saveResult.isErr) {
      yield PipelineError(ProcessingStatus.transcribing, saveResult.error);
      return;
    }
    // PipelineRecordingSaved wird bereits von den Einstiegen (run/resume/
    // runFromText) emittiert, sobald die Zeile existiert — hier NICHT erneut.

    // Transkript ist sicher in der VERSCHLÜSSELTEN DB → die unverschlüsselte
    // WAV-Datei hat ihren Zweck erfüllt und wird gelöscht
    // (harte Regel: Klartext darf nicht auf der Platte bleiben). Es gibt in
    // Phase 1 keine Audio-Wiedergabe; die Wahrheit ist das Rohtranskript.
    _discardAudio(audioPath);
    recording = recording.copyWith(audioPath: '');

    // --- Stufe 3: Cleanup (zusammenhängender Fließtext) ---
    yield const PipelineStage(ProcessingStatus.cleaning);
    final cleanupResult = await cleanup.clean(rawTranscript, language: language);
    final String cleanedText;
    final List<String> segments;
    if (cleanupResult.isErr) {
      // Cleanup fehlgeschlagen — Fehler melden, aber mit Rohtranskript weiter.
      // Trotzdem pro Satz segmentieren, damit Klassifikation + Färbung greifen.
      yield PipelineError(ProcessingStatus.cleaning, cleanupResult.error);
      cleanedText = rawTranscript;
      segments = _splitSentences(rawTranscript, language);
    } else {
      cleanedText = cleanupResult.value.cleaned;
      segments = cleanupResult.value.segments;
    }

    final msCleanup = lap();

    // --- Stufe 4: Klassifikation ---
    yield const PipelineStage(ProcessingStatus.classifying);
    await classifier.warmUp(classifyCategories, language: language);

    vlog('[Pipeline] cleaned: $cleanedText');
    vlog('[Pipeline] ${segments.length} Segmente');

    // Segmente klassifizieren → Kategorie-Marks. Nur einsortieren, wenn der
    // Treffer stark genug ist (assign); neutrale Sätze bleiben ohne Kategorie.
    // Unterkategorie: bei „auf Unterkategorie beschränken" wird sie hier gesetzt
    // (forcedSub); die AUTOMATISCHE Zuordnung pro Satz (2. Classifier-Ebene über
    // Category.subcategories) bleibt TODO(phase2) — device-seitig zu tunen.
    final kept = <Statement>[];
    // Bestes NICHT eingeordnetes Segment (größter Vorsprung gegenüber Neutral) —
    // nur relevant, wenn beschränkt: Fällt alles durch die Marge, wird trotzdem
    // die vom Nutzer gewählte Kategorie am stärksten Segment gesetzt (sonst wäre
    // die bewusst gewählte Kategorie nach dem Speichern unsichtbar).
    ({int i, ClassificationResult cr})? bestUnassigned;
    for (var i = 0; i < segments.length; i++) {
      final classResult = await classifier.classify(
          segments[i], classifyCategories,
          language: language);
      if (classResult.isErr) {
        yield PipelineError(ProcessingStatus.classifying, classResult.error);
        continue;
      }
      final cr = classResult.value;
      if (!cr.assign) {
        if (restrictedId != null) {
          final margin = cr.score - cr.neutralScore;
          final prev = bestUnassigned;
          final bestMargin = prev == null
              ? double.negativeInfinity
              : prev.cr.score - prev.cr.neutralScore;
          if (margin > bestMargin) bestUnassigned = (i: i, cr: cr);
        }
        vlog('[Pipeline] seg[$i] ohne Kategorie '
            '(score ${cr.score.toStringAsFixed(3)}, gap ${cr.confidence.toStringAsFixed(3)}) '
            '"${segments[i]}"');
        continue;
      }
      vlog('[Pipeline] seg[$i] "${segments[i]}" -> '
          '${_catName(categories, cr.categoryId)} '
          '(score ${cr.score.toStringAsFixed(3)}, gap ${cr.confidence.toStringAsFixed(3)})');
      final stmt = Statement(
        id: _uuid.v4(),
        recordingId: recordingId,
        userId: userId,
        text: segments[i],
        categoryId: cr.categoryId,
        subcategory: forcedSub,
        confidence: cr.confidence,
        userConfirmed: false,
        orderIndex: i,
        createdAt: now,
        updatedAt: now,
      );
      await repository.saveStatement(stmt);
      kept.add(stmt);
      yield PipelineStatementReady(stmt);
    }

    // Beschränkung gewählt, aber nichts über die Marge → das stärkste Segment der
    // gewählten Kategorie zuweisen. Der Nutzer hat die Kategorie bewusst vorgegeben;
    // der Eintrag muss danach sichtbar getaggt sein.
    final forced = bestUnassigned;
    if (kept.isEmpty && restrictedId != null && forced != null) {
      final i = forced.i;
      final stmt = Statement(
        id: _uuid.v4(),
        recordingId: recordingId,
        userId: userId,
        text: segments[i],
        categoryId: restrictedId,
        subcategory: forcedSub,
        confidence: forced.cr.confidence,
        userConfirmed: false,
        orderIndex: i,
        createdAt: now,
        updatedAt: now,
      );
      await repository.saveStatement(stmt);
      kept.add(stmt);
      yield PipelineStatementReady(stmt);
      vlog('[Pipeline] Beschränkung → erzwinge Kategorie für seg[$i] "${segments[i]}"');
    }

    final msClassify = lap();

    // Die Verdichtung dauert real 6–10 s (LLM) — eigenes Stufen-Event, damit
    // die UI nicht scheinbar bei „Sortieren" hängt.
    yield const PipelineStage(ProcessingStatus.summarizing);

    // Zusammenfassung (Pipeline-Kontrakt Stufe 4): verdichtet den BEREINIGTEN
    // TEXT — entkoppelt vom Klassifikations-Erfolg. Vorher hing die Summary NUR
    // an den eingeordneten Statements — schlug die Klassifikation fehl
    // (Geräte-Test 2026-07-05), gab es statt Verdichtung nur den wörtlichen
    // Fallback. Kernlogik im geteilten [buildSummaryBullets] (auch vom
    // Bearbeiten-Modus „Zusammenfassung neu generieren" genutzt).
    final summary = await buildSummaryBullets(
      cleanup: cleanup,
      segments: segments,
      catByIndex: {for (final s in kept) s.orderIndex: s.categoryId},
      confByIndex: {for (final s in kept) s.orderIndex: s.confidence},
      language: language,
    );
    // Bullets mitloggen — für die Mojibake-/Qualitäts-Diagnose am Gerät (die
    // Zusammenfassung wurde bisher nicht geloggt, nur roh/cleaned/Segmente).
    for (final b in summary) {
      vlog('[Pipeline] bullet: ${b.text}');
    }

    final msSummary = lap();

    // Titel (LLM, gleiche Stufe „Zusammenfassen"): EINE sehr kurze Überschrift
    // aus den bereits verdichteten (guardeten) Bullets — kleiner Prompt, beste
    // Chance fürs 1.5B; ohne Bullets der Anfang des bereinigten Texts (~450
    // Zeichen an Segmentgrenzen, wie ein Cleanup-Chunk). Fail-soft und bewusst
    // LEISE: schlägt der Schritt fehl, bleibt title null — die UI blendet die
    // Titel-Zeile aus, es gibt keinen Fehlerzustand (Design-Entscheidung).
    String? title;
    // Nur die ersten Stichpunkte als Titel-Input — begrenzt den Prompt und
    // verhindert, dass gleichthemige Bullets doppelte Titel erzeugen.
    final titleInput = summary.isNotEmpty
        ? [for (final b in summary.take(3)) b.text].join('. ')
        : _leadingChunk(segments, cleanedText, 450);
    final titleRes = await cleanup.title(titleInput, language: language);
    if (titleRes.isOk) {
      title = titleRes.value;
      vlog('[Pipeline] titel: $title');
    } else {
      vlog('[Pipeline] Titel-Generierung fehlgeschlagen: ${titleRes.error}');
    }

    final msTitle = lap();

    // Recording mit Fließtext + Stichpunkten + Titel aktualisieren (ein Paket).
    // Status = `ready`, NICHT `done`: die Verarbeitung ist durch, aber der
    // Nutzer hat den Eintrag noch nicht im Ergebnis-Screen bestätigt. Erst
    // „Im Journal speichern" setzt `done` (→ Timeline). So überlebt der
    // „fertig zur Ansicht"-Zustand ein App-Schließen (Recovery stellt ihn her).
    recording = recording.copyWith(
      cleanedText: cleanedText,
      summary: summary,
      title: title,
      status: ProcessingStatus.ready,
      updatedAt: DateTime.now(),
    );
    await repository.saveRecording(recording);

    // Aufgaben-Erkennung (Phase 2): eindeutige To-do-Sätze („ich muss noch …")
    // WÖRTLICH als Aufgaben speichern — deterministisch, kein LLM (Kontrakt:
    // nichts erfinden; keine zusätzliche Latenz). Fail-soft: ein Fehler hier
    // darf den fertigen Eintrag nicht mehr gefährden. Herkunft = recordingId
    // (Aufgabe überlebt bewusst, wenn der Eintrag gelöscht wird).
    // Herkunfts-Kategorie je Segmenttext (Aufgabe erbt Kategorie/Unterkategorie
    // ihres Quell-Segments — der Aufgaben-Tab ist nach Kategorie gruppiert). Der
    // Kandidat ist WÖRTLICH ein Segment (task_extraction), daher Text-Match.
    // Auto-Aufgaben: ALLE Sprachen nutzen den Hybrid-LLM-Task-Schritt (extractTasks
    // liefert Indizes -> Aufgabentext bleibt woertlich das Segment). Die deutsche
    // Regex ist deaktiviert (autoTasks ueberall false, VESTIGIAL — nur Rollback;
    // TODO(phase3): Regex-Zweig + task_extraction.dart entfernen, sobald der Hybrid
    // am Geraet breit bestaetigt ist). Gate DISPONERE_AUTO_TASKS. Manuelle Aufgaben gehen in jeder
    // Sprache; ein Fehler hier gefaehrdet den fertigen Eintrag nicht (fail-soft).
    List<String> taskCandidates = const [];
    if (kAutoTasks) {
      if (languageConfigFor(language).autoTasks) {
        taskCandidates = extractTaskCandidates(segments);
      } else {
        final taskRes = await cleanup.extractTasks(segments, language: language);
        if (taskRes.isOk) {
          taskCandidates = taskRes.value;
        } else {
          vlog('[Pipeline] Aufgaben-Extraktion fehlgeschlagen: ${taskRes.error}');
        }
      }
    }
    final stmtByText = <String, Statement>{};
    for (final s in kept) {
      stmtByText.putIfAbsent(s.text, () => s);
    }
    for (final candidate in taskCandidates) {
      final src = stmtByText[candidate];
      final res = await repository.saveTask(Task(
        id: _uuid.v4(),
        userId: userId,
        text: candidate,
        done: false,
        recordingId: recordingId,
        categoryId: src?.categoryId,
        subcategory: src?.subcategory,
        // Anker für die Unterstreichung im Fließtext = der wörtliche Kandidat
        // (== Segmenttext). Bleibt stabil, auch wenn der Nutzer den Aufgaben-
        // text später umbenennt.
        sourceText: candidate,
        createdAt: now,
        updatedAt: now,
      ));
      if (res.isErr) {
        vlog('[Pipeline] Aufgabe konnte nicht gespeichert werden: ${res.error}');
      } else {
        vlog('[Pipeline] Aufgabe erkannt: "$candidate"');
      }
    }

    // Zeiten pro Stufe — zum Vergleichen (z.B. Transkribieren-Regression suchen).
    vlog('[Pipeline] Zeit(ms): transkribieren=$msTranscribe · bereinigen=$msCleanup '
        '· sortieren=$msClassify · zusammenfassen=$msSummary · titel=$msTitle '
        '· GESAMT=${sw.elapsedMilliseconds}');

    yield PipelineDone(recordingId);
  }
}

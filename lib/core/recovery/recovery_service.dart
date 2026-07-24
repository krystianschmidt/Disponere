import 'dart:io';

import 'package:disponere/core/audio/pending_audio.dart';
import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/services/journal_repository.dart';

/// Crash-Recovery beim App-Start: Notizen, deren Verarbeitung durch ein
/// Schließen/Abstürzen der App unterbrochen wurde, wiederaufnehmen — statt sie
/// als unsichtbare (status != done) Waise zurückzulassen.
///
/// Zwei Fälle:
///  - **status == transcribing:** die App wurde WÄHREND der Transkription beendet
///    (Rohtranskript noch nicht persistiert). Wiederherstellbar nur, wenn die
///    (durable, in `pending_audio`) WAV noch existiert → erneut transkribieren.
///  - **cleaning/classifying/summarizing:** Rohtranskript ist bereits in der
///    verschlüsselten DB → die Stufen 2–4 laufen aus dem Rohtranskript neu (kein
///    STT). Das ist der häufige Fall (die LLM-Stufen dauern am längsten).
///
/// Nicht wiederherstellbare Zeilen (transcribing ohne Audio; oder ein leerer
/// Rohtranskript) werden entfernt. Verwaiste WAVs (keine transcribing-Zeile
/// verweist darauf — z. B. eine Aufnahme, die VOR dem Stopp abgebrochen wurde)
/// werden gelöscht, damit kein unverschlüsselter Klartext liegen bleibt.
class RecoveryService {
  RecoveryService(
    this._repo,
    this._jobs, {
    bool Function(String path)? audioExists,
  }) : _audioExists = audioExists ?? _defaultExists;

  final JournalRepository _repo;
  final ActiveJobController _jobs;
  final bool Function(String) _audioExists;

  static bool _defaultExists(String p) => p.isNotEmpty && File(p).existsSync();

  /// Voller Recovery-Lauf: unfertige Einträge wiederaufnehmen + verwaiste WAVs
  /// aufräumen. Best-effort — Fehler dürfen den App-Start nicht blockieren.
  Future<void> recover({required String userId}) async {
    final keepAudio = await resumeUnfinished(userId: userId);
    await _cleanupOrphanAudio(keepAudio);
  }

  /// Reiht die unfertigen Einträge wieder ein und gibt die Audio-Pfade zurück,
  /// die dafür noch gebraucht werden (fürs Orphan-Cleanup). Getrennt (und public),
  /// damit die Entscheidungslogik host-testbar ist (ohne echtes Dateisystem /
  /// path_provider-Plattformkanal).
  Future<Set<String>> resumeUnfinished({required String userId}) async {
    List<Recording> recs;
    try {
      recs = await _repo.watchRecordings(userId: userId).first;
    } catch (_) {
      return const {};
    }

    // ÄLTESTE ZUERST wieder einreihen: die Queue arbeitet FIFO ab (der erste
    // wartende Job startet). `watchRecordings` liefert `created_at DESC` — ohne
    // dieses Umdrehen liefe nach einem Neustart die NEUESTE Notiz zuerst, obwohl
    // vorher die älteste in Arbeit war. Genau das ließ die gerade ladende Karte
    // nach oben springen (Geräte-Befund 2026-07-24): nicht die Sortierung der
    // Karten war verdreht, sondern die Verarbeitungs-Reihenfolge.
    final pending = [...recs]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final keepAudio = <String>{};
    for (final r in pending) {
      // Bereits bestätigt → normaler Timeline-Eintrag, nichts zu tun.
      if (r.status == ProcessingStatus.done) continue;

      // Fertig verarbeitet, aber noch nicht bestätigt: genau so zurückbringen,
      // wie es vor dem App-Schließen stand („fertig zur Ansicht"-Karte) — NICHT
      // still in die Timeline übernehmen und NICHT neu verarbeiten.
      if (r.status == ProcessingStatus.ready) {
        _jobs.enqueueReadyForReview(r);
        continue;
      }

      if (r.status == ProcessingStatus.transcribing) {
        final path = r.audioPath ?? '';
        if (_audioExists(path)) {
          keepAudio.add(path);
          _jobs.enqueueRecovery(r);
        } else {
          // Kein Audio + kein Rohtranskript → nichts zu retten.
          await _repo.deleteRecording(r.id);
        }
      } else {
        // cleaning/classifying/summarizing.
        if (r.rawTranscript.trim().isEmpty) {
          await _repo.deleteRecording(r.id);
        } else {
          _jobs.enqueueRecovery(r);
        }
      }
    }
    return keepAudio;
  }

  Future<void> _cleanupOrphanAudio(Set<String> keep) async {
    // Über DATEINAMEN vergleichen, nicht über den vollen Pfad: das App-Support-
    // Verzeichnis kann zwischen zwei Läufen minimal anders geschrieben sein
    // (z. B. `/data/user/0/…` vs. `/data/data/…` — dasselbe Verzeichnis per
    // Symlink, aber andere Zeichenkette). Ein voller Pfadvergleich würde dann
    // eine NOCH GEBRAUCHTE WAV fälschlich als verwaist löschen (→ Recovery
    // scheitert). Der Dateiname ist eine UUID und eindeutig.
    final keepNames = keep.map(_basename).toSet();
    try {
      final dir = await pendingAudioDir();
      for (final f in dir.listSync()) {
        if (f is File && !keepNames.contains(_basename(f.path))) {
          try {
            f.deleteSync();
          } catch (_) {/* best-effort */}
        }
      }
    } catch (_) {/* Verzeichnis fehlt/leer → nichts zu tun */}
  }

  static String _basename(String path) => path.split(RegExp(r'[\\/]')).last;
}

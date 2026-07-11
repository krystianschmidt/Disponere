import 'dart:typed_data';

import 'package:disponere/core/result.dart';

abstract interface class TranscriptionService {
  /// [language] setzt das Whisper-Sprachflag (ISO-639-1) — Default Deutsch.
  Future<Result<String>> transcribe(String audioPath, {String language = 'de'});
  Future<bool> isAvailable();
}

/// Wegwerfbare Live-Vorschau (Pseudo-Live, chunked Whisper). Läuft während der
/// Aufnahme in Intervallen auf dem seit der letzten Sprechpause aufgenommenen
/// Audio (Silence-segmentiert) für eine niedrig-latente Vorschau.
///
/// **Nicht persistieren** — reines UX, keine Datenquelle. Die maßgebliche
/// `raw_transcript` entsteht weiterhin per [TranscriptionService.transcribe]
/// beim Stopp über das vollständige Audio (Pipeline-Kontrakt Stufe 0/1).
abstract interface class LivePreviewTranscriber {
  /// Dekodiert ein ≤30-s-Fenster rohes PCM (S16LE, Mono, 16 kHz, OHNE
  /// WAV-Header) und liefert den Vorschau-Text. [language] = Whisper-Sprachflag
  /// (wie beim Stopp-Lauf). Fehler → [Err]; der Aufrufer behandelt das als
  /// stillen no-op (eine kaputte Vorschau darf die Aufnahme nie stören).
  Future<Result<String>> transcribePreviewWindow(Uint8List pcm16le,
      {String language = 'de'});
}

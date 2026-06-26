import 'package:disponere/core/result.dart';
import 'package:disponere/domain/services/transcription_service.dart';

// TODO(Phase 1): Implementierung mit sherpa_onnx Whisper-tiny (Entscheidung aus
// Spike 1, ~4.5 s für kurze Aufnahme auf S9). Referenz (Modell-Download/Entpacken
// + OfflineRecognizer) in features/spikes/spike1_stt.dart.
// Auf iOS/macOS optional WhisperKitTranscriptionService (flutter_whisper_kit)
// hinter demselben Interface als performanterer Pfad.
class SherpaTranscriptionService implements TranscriptionService {
  @override
  Future<bool> isAvailable() async => false; // bis Spike 1 abgeschlossen

  @override
  Future<Result<String>> transcribe(String audioPath) async {
    throw UnimplementedError('Spike 1 abwarten: sherpa_onnx-Implementierung');
  }
}

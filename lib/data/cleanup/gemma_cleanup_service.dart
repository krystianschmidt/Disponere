import 'package:disponere/core/result.dart';
import 'package:disponere/domain/services/cleanup_service.dart';

// TODO(Phase 1): Implementierung mit Qwen 2.5 0.5B Instruct über flutter_gemma
// (Entscheidung aus Spike 2). Modell: litert-community/Qwen2.5-0.5B-Instruct
// (.task, ~500 MB, kein Token). Referenz-Pipeline (Download → addQueryChunk →
// getResponseAsync → JSON robust parsen) in features/spikes/spike2_llm.dart.
// Prompt-Template siehe kCleanupPromptTemplate unten.
class GemmaCleanupService implements CleanupService {
  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<Result<List<String>>> cleanAndSegment(String rawText) async {
    throw UnimplementedError('Spike 2 abwarten: flutter_gemma-Implementierung');
  }
}

// Prompt-Template — hier zentral gepflegt, nicht dupliziert
const kCleanupPromptTemplate = '''
Du bist ein reines Aufbereitungs-Werkzeug für gesprochene Tagebuch-Notizen. Deine EINZIGE Aufgabe: den folgenden Rohtext (1) sprachlich säubern (Füllwörter, Wiederholungen, Versprecher entfernen, Satzzeichen und Groß-/Kleinschreibung korrigieren) und (2) in einzelne, in sich geschlossene Aussagen zerlegen.

STRIKTE REGELN:
- Verändere den Inhalt nicht. Füge nichts hinzu, deute nichts, bewerte nichts, gib keine Ratschläge.
- Erfinde keine Informationen. Lass nichts inhaltlich weg.
- Bleib so nah wie möglich am ursprünglichen Wortlaut.
- Jede Aussage behandelt EIN Thema. Trenne, wenn das Thema wechselt.
- Antworte AUSSCHLIESSLICH mit JSON, ohne weiteren Text: {"statements": ["...", "..."]}

Rohtext: {{TRANSKRIPT}}
''';

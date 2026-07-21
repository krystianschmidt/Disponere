import 'package:disponere/app.dart';
import 'package:disponere/core/background/processing_foreground_service.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/theme/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Welcher Stand läuft? Erste Zeile im Log — verhindert Tests gegen alte Builds.
  logBuildTag();
  // Plugin-Vorgabe: Kommunikations-Port zum Task-Isolate des Foreground-Service
  // einrichten (hält die Verarbeitung im Hintergrund am Leben).
  ProcessingForegroundService.initCommunicationPort();
  sherpa.initBindings();
  // LLM (Qwen) für Spike 2 Cleanup. Embeddings (Spike 3) laufen über onnxruntime
  // (e5-small), nicht über flutter_gemma — daher keine embeddingBackends nötig.
  await FlutterGemma.initialize(inferenceEngines: [MediaPipeEngine()]);
  // Gespeicherte Theme- und Sprachwahl VOR dem ersten Frame laden → kein
  // Theme-/Sprach-Flash beim Kaltstart.
  final themeSettings = await ThemeSettingsStore().load();
  final language = await LanguageSettingsStore().load();
  // Stabile, geräteübergreifende User-ID (AP-0). Beim Erst-Setup lokal erzeugt,
  // danach persistiert — ersetzt das harte 'local' aus Phase 1 überall.
  final userId = await UserIdentityStore().getOrCreate();
  runApp(
    ProviderScope(
      overrides: [
        themeSettingsInitProvider.overrideWithValue(themeSettings),
        languageInitProvider.overrideWithValue(language),
        currentUserIdProvider.overrideWithValue(userId),
      ],
      child: const DisponereApp(),
    ),
  );
}

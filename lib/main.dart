import 'package:disponere/app.dart';
import 'package:disponere/core/diagnostics.dart';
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
  sherpa.initBindings();
  // LLM (Qwen) für Spike 2 Cleanup. Embeddings (Spike 3) laufen über onnxruntime
  // (e5-small), nicht über flutter_gemma — daher keine embeddingBackends nötig.
  await FlutterGemma.initialize(inferenceEngines: [MediaPipeEngine()]);
  // Gespeicherte Theme-Wahl VOR dem ersten Frame laden → kein Theme-Flash.
  final themeSettings = await ThemeSettingsStore().load();
  runApp(
    ProviderScope(
      overrides: [themeSettingsInitProvider.overrideWithValue(themeSettings)],
      child: const DisponereApp(),
    ),
  );
}

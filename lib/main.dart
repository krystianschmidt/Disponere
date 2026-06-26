import 'package:disponere/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sherpa.initBindings();
  // LLM (Qwen) für Spike 2 Cleanup. Embeddings (Spike 3) laufen über onnxruntime
  // (e5-small), nicht über flutter_gemma — daher keine embeddingBackends nötig.
  await FlutterGemma.initialize(inferenceEngines: [MediaPipeEngine()]);
  runApp(
    const ProviderScope(
      child: DisponereApp(),
    ),
  );
}

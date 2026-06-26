import 'package:disponere/core/result.dart';

abstract interface class TranscriptionService {
  Future<Result<String>> transcribe(String audioPath);
  Future<bool> isAvailable();
}

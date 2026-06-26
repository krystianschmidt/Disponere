import 'package:disponere/core/result.dart';

abstract interface class CleanupService {
  Future<Result<List<String>>> cleanAndSegment(String rawText);
  Future<bool> isAvailable();
}

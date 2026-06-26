import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';

abstract interface class JournalRepository {
  // Recordings
  Future<Result<void>> saveRecording(Recording recording);
  Future<Result<Recording>> getRecording(String id);
  Stream<List<Recording>> watchRecordings({String? userId});

  // Statements
  Future<Result<void>> saveStatement(Statement statement);
  Future<Result<List<Statement>>> getStatementsForRecording(String recordingId);
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
  });
  Stream<List<Statement>> watchStatements({String? categoryId, String? userId});

  // Categories
  Future<Result<void>> saveCategory(Category category);
  Future<Result<List<Category>>> getCategories({String? userId});
  Future<Result<void>> seedDefaultCategories(String userId);
}

import 'package:disponere/domain/models/recording.dart';

/// Ein Timeline-Eintrag = EINE Aufnahme als Paket, plus die (verschiedenen)
/// Kategorien, die ihre Phrasen berühren — für die farbigen Punkte auf der Karte.
class JournalEntry {
  const JournalEntry({
    required this.recording,
    required this.categoryIds,
    this.subcategories = const [],
  });

  final Recording recording;
  final List<String> categoryIds;

  /// Distinkte Unterkategorie-Namen der Textstellen dieses Eintrags — für den
  /// Unterkategorie-Filter im Journal. Leer, wenn keine gesetzt.
  final List<String> subcategories;
}

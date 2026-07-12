// WP-1: native Klassifikations-Prototypen. Prüft, dass eine unveränderte Default-
// Kategorie ihren Prototyp in der AUFNAHME-Sprache bekommt (nativeDefaultDescription
// / prototypeTextForLanguage), Deutsch byte-identisch bleibt und eigene/umbenannte
// Kategorien auf den bisherigen (cross-lingualen) Prototyp zurückfallen.

import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:flutter_test/flutter_test.dart';

Category _cat(String desc, {String name = 'X', List<String> subs = const []}) =>
    Category(
      id: 'id',
      userId: 'local',
      name: name,
      colorValue: 0,
      description: desc,
      sortOrder: 0,
      subcategories: subs,
    );

void main() {
  // Index 4 ist in jeder Sprache dieselbe Kategorie (Gesundheit/Health/Salute …).
  final deGesundheit = defaultCategoriesFor('de')[4].description;
  final itSalute = defaultCategoriesFor('it')[4].description;
  final enHealth = defaultCategoriesFor('en')[4].description;

  group('nativeDefaultDescription', () {
    test('de-Seed → de-Aufnahme: identisch (Deutsch-Invariante)', () {
      expect(nativeDefaultDescription(deGesundheit, 'de'), deGesundheit);
    });
    test('de-Seed → it-Aufnahme: nativer it-Prototyp', () {
      expect(nativeDefaultDescription(deGesundheit, 'it'), itSalute);
    });
    test('it-Seed → de-Aufnahme: nativer de-Prototyp (jede Seed-Sprache)', () {
      expect(nativeDefaultDescription(itSalute, 'de'), deGesundheit);
    });
    test('en-Seed → it-Aufnahme: nativer it-Prototyp', () {
      expect(nativeDefaultDescription(enHealth, 'it'), itSalute);
    });
    test('eigene Beschreibung → null (kein Default-Treffer)', () {
      expect(
          nativeDefaultDescription(
              'Meine eigene Kategorie über Gartenarbeit.', 'it'),
          isNull);
    });
    test('leere Beschreibung → null', () {
      expect(nativeDefaultDescription('', 'it'), isNull);
      expect(nativeDefaultDescription('   ', 'it'), isNull);
    });
  });

  group('prototypeTextForLanguage', () {
    test('Default-Kategorie: de-Aufnahme == prototypeTextFor (byte-identisch)', () {
      final c = _cat(deGesundheit);
      expect(prototypeTextForLanguage(c, 'de'), prototypeTextFor(c));
      expect(prototypeTextForLanguage(c, 'de'), deGesundheit);
    });
    test('Default-Kategorie: it-Aufnahme == nativer it-Prototyp', () {
      expect(prototypeTextForLanguage(_cat(deGesundheit), 'it'), itSalute);
    });
    test('Custom-Kategorie (leere Beschreibung) → Fallback Name+Subs', () {
      final c = _cat('', name: 'Garten', subs: ['Gemüse']);
      // Fällt auf prototypeTextFor zurück (Name + Subs), sprach-unabhängig.
      expect(prototypeTextForLanguage(c, 'it'), prototypeTextFor(c));
      expect(prototypeTextForLanguage(c, 'it'), 'Garten. Gemüse');
    });
  });
}

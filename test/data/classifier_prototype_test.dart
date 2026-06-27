// Reine Tests für prototypeTextFor — die Prototyp-Ableitung für nutzer-angelegte
// Kategorien (kein ONNX nötig). Deckt ab, dass eine neue Kategorie mit leerer
// description ihren Classifier-Prototyp aus Name + Unterkategorien bildet, während
// Default-Kategorien ihre getunte description behalten.

import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:flutter_test/flutter_test.dart';

Category _cat({String name = 'X', String description = '', List<String> subs = const []}) =>
    Category(id: 'id', userId: 'local', name: name, colorValue: 0xFFFFFFFF,
        description: description, sortOrder: 0, subcategories: subs);

void main() {
  test('vorhandene description gewinnt (Default-Kategorie)', () {
    final c = _cat(name: 'Arbeit', description: 'Heute war viel los im Büro.', subs: ['Hauptjob']);
    expect(prototypeTextFor(c), 'Heute war viel los im Büro.');
  });

  test('leere description → Name + Unterkategorien als Sätze', () {
    final c = _cat(name: 'Reisen', subs: ['Urlaub', 'Flug']);
    expect(prototypeTextFor(c), 'Reisen. Urlaub. Flug');
  });

  test('leere description, keine Subs → nur der Name', () {
    expect(prototypeTextFor(_cat(name: 'Hobbys')), 'Hobbys');
  });

  test('Whitespace wird getrimmt, leere Subs fallen weg', () {
    final c = _cat(name: '  Garten ', subs: ['  ', 'Gemüse ', '']);
    expect(prototypeTextFor(c), 'Garten. Gemüse');
  });

  test('nur-Whitespace-description zählt als leer → Ableitung greift', () {
    final c = _cat(name: 'Musik', description: '   ', subs: ['Gitarre']);
    expect(prototypeTextFor(c), 'Musik. Gitarre');
  });
}

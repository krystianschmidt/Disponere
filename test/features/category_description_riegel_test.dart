// RIEGEL für die S-2-Entscheidung „`description` bleibt bewusst Klartext".
//
// Der Change `kategorien-verschluesseln` verschlüsselt `name` und `subcategories`,
// lässt `description` aber im Klartext. Die Begründung steht und fällt mit EINER
// Tatsache: `description` ist der Classifier-Prototyp und trägt KEINE
// Nutzerinformation — sie ist entweder eine einkompilierte Konstante aus
// `defaultCategoriesFor(...)` oder bei selbst angelegten Kategorien leer. Die UI
// bietet kein Eingabefeld dafür.
//
// Diese Tests sind der Riegel: Entsteht je ein Pfad, über den NUTZERTEXT in
// `description` gelangt, fallen sie um. Dann ist die Entscheidung ungültig und
// `description` muss mitverschlüsselt werden (S-2 im Sicherheits-Register neu
// bewerten, Feldliste in AP3-Backend-Plan § 1 nachziehen).
//
// Ein Kommentar hätte das nicht geleistet — er wäre stillschweigend unwahr geworden.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

void main() {
  testWidgets(
      'RIEGEL: eine selbst angelegte Kategorie hat eine LEERE description — '
      'die UI bietet kein Feld dafür (Grundlage der S-2-Entscheidung)',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(const EditCategoryScreen()),
    ));
    await tester.pump();

    // Alles ausfüllen, was der Editor hergibt — Name UND Unterkategorie.
    await tester.enterText(find.byType(TextField).first, 'Therapie');
    await tester.pump();
    await tester.tap(find.text('Unterkategorie hinzufügen'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Sitzungen');
    await tester.pump();

    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();

    final cat = (await repo.getCategories(userId: 'local'))
        .value
        .firstWhere((c) => c.name == 'Therapie');

    // Der eigentliche Riegel: nichts vom Getippten ist in der description gelandet.
    expect(cat.description, isEmpty,
        reason: 'Nutzertext darf NIE in description landen — sonst ist sie '
            'Nutzerdaten und muss verschlüsselt werden (S-2).');
    expect(cat.subcategories, ['Sitzungen']);
  });

  testWidgets(
      'RIEGEL: Bearbeiten ändert die description einer Default-Kategorie nicht — '
      'auch nicht über Name oder Unterkategorien', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final arbeit = (await repo.getCategories(userId: 'local'))
        .value
        .firstWhere((c) => c.name == 'Arbeit');
    expect(arbeit.description, isNotEmpty,
        reason: 'Default-Prototyp kommt aus defaultCategoriesFor — Konstante.');

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(EditCategoryScreen(category: arbeit)),
    ));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'Scheidung');
    await tester.pump();
    await tester.tap(find.text('Unterkategorie hinzufügen'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Anwalt');
    await tester.pump();

    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();

    final updated = (await repo.getCategories(userId: 'local'))
        .value
        .firstWhere((c) => c.id == arbeit.id);

    expect(updated.name, 'Scheidung');
    expect(updated.subcategories, ['Anwalt']);
    // Der Riegel: der Prototyp ist unverändert die Konstante geblieben.
    expect(updated.description, arbeit.description,
        reason: 'Bearbeiten darf die description nicht mit Nutzertext füllen.');
  });
}

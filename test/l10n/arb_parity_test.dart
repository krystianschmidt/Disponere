// WP-3: ARB-Parität. Jede Übersetzungs-ARB muss GENAU die Message-Keys der Vorlage
// (app_de.arb) haben — fängt fehlende/überzählige Keys zur Test-Zeit ab (nicht erst
// im gen-l10n-Report). @-Metadaten (nur in der Vorlage) werden ignoriert.

import 'dart:convert';
import 'dart:io';

import 'package:disponere/core/lang/language_controller.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> _messageKeys(String path) {
  final map = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  // @@locale, @keyName-Metadaten raus — nur echte Message-Keys vergleichen.
  return map.keys.where((k) => !k.startsWith('@')).toSet();
}

void main() {
  test('jede app_<lang>.arb hat exakt die Keys von app_de.arb', () {
    final template = _messageKeys('lib/l10n/app_de.arb');
    expect(template, isNotEmpty, reason: 'Vorlage app_de.arb ist leer?');

    for (final code in kSupportedLanguages) {
      if (code == 'de') continue;
      final keys = _messageKeys('lib/l10n/app_$code.arb');
      expect(
        keys,
        template,
        reason: 'app_$code.arb weicht von der Vorlage ab — '
            'fehlt: ${template.difference(keys)}; '
            'zu viel: ${keys.difference(template)}',
      );
    }
  });
}

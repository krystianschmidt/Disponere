import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Die von der App unterstützten Sprachen. EINE Einstellung steuert App-UI
/// (ARB/gen_l10n) UND Modelle/Pipeline (Whisper-Flag, Prompts, Füllwörter …).
/// Auswahl v1 = Schnittmenge, die alle drei Modelle sicher tragen (Whisper
/// small, Qwen 2.5 1.5B, multilingual-e5-base) — s. docs/phase2/
/// Mehrsprachigkeit_Plan.md §Umsetzungsplan. Weitere Sprachen = Daten-Arbeit
/// (ARB + LanguageConfig), kein Code-Umbau.
const kSupportedLanguages = ['de', 'en', 'es', 'fr', 'it', 'pt'];

/// Endonyme (Eigenname der Sprache in sich selbst) — bewusst NICHT übersetzt,
/// damit jede Sprache in der Auswahl für ihre Sprecher erkennbar ist.
const kLanguageNames = <String, String>{
  'de': 'Deutsch',
  'en': 'English',
  'es': 'Español',
  'fr': 'Français',
  'it': 'Italiano',
  'pt': 'Português',
};

/// Persistiert die Sprachwahl im verschlüsselten Secure Storage — dasselbe
/// Muster wie [ThemeSettingsStore]/[OnboardingStore].
class LanguageSettingsStore {
  static const _kLanguage = 'app_language_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  /// Gespeicherte Wahl; ohne gespeicherte Wahl die Gerätesprache, falls
  /// unterstützt, sonst Deutsch (Quellsprache der App).
  Future<String> load() async {
    try {
      final stored = await _storage.read(key: _kLanguage);
      if (stored != null && kSupportedLanguages.contains(stored)) return stored;
    } catch (_) {/* im Zweifel unten weiter */}
    final device = PlatformDispatcher.instance.locale.languageCode;
    return kSupportedLanguages.contains(device) ? device : 'de';
  }

  Future<void> save(String code) async {
    try {
      await _storage.write(key: _kLanguage, value: code);
    } catch (_) {/* best-effort */}
  }
}

/// Persistiert die SEED-Sprache der Default-Kategorien — einmalig beim ersten
/// Seeding gesetzt und danach unveränderlich. Grund: `seedDefaultCategories`
/// zieht die Klassifikations-Prototypen per sort_order nach; liefe das mit der
/// AKTUELLEN Sprache, würde ein Sprachwechsel die kalibrierten Prototypen
/// bestehender Nutzer überschreiben und deren Klassifikation verändern.
/// Kategorien bleiben bei Sprachwechsel bewusst unangetastet (Nutzer-Daten).
class SeedLanguageStore {
  static const _kSeedLang = 'categories_seed_lang_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String?> load() async {
    try {
      final stored = await _storage.read(key: _kSeedLang);
      if (stored != null && kSupportedLanguages.contains(stored)) return stored;
    } catch (_) {}
    return null;
  }

  Future<void> save(String code) async {
    try {
      await _storage.write(key: _kSeedLang, value: code);
    } catch (_) {/* best-effort */}
  }
}

/// Startwert, den [main] mit der geladenen Wahl überschreibt (kein
/// Sprach-Flash beim Kaltstart). Ohne Override: Deutsch.
final languageInitProvider = Provider<String>((_) => 'de');

/// Aktive Sprache (ISO-639-1-Code). Änderungen greifen sofort app-weit
/// (MaterialApp.locale) und werden persistiert. Die Pipeline liest sie beim
/// Start einer Verarbeitung (neue Aufnahmen; Bestand behält recording.language).
final languageProvider =
    NotifierProvider<LanguageNotifier, String>(LanguageNotifier.new);

class LanguageNotifier extends Notifier<String> {
  final _store = LanguageSettingsStore();

  @override
  String build() => ref.read(languageInitProvider);

  void setLanguage(String code) {
    if (!kSupportedLanguages.contains(code)) {
      debugPrint('[Language] unbekannter Code "$code" ignoriert');
      return;
    }
    state = code;
    _store.save(code);
  }
}

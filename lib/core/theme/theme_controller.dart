import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_palette.dart';

/// Nutzer-Wahl fürs Erscheinungsbild: welches Theme + welche Akzentfarbe.
@immutable
class ThemeSettings {
  const ThemeSettings({this.themeId = 'dark', this.accentId = 'amber'});
  final String themeId;
  final String accentId;

  ThemeSettings copyWith({String? themeId, String? accentId}) =>
      ThemeSettings(themeId: themeId ?? this.themeId, accentId: accentId ?? this.accentId);
}

/// Persistiert die Theme-Wahl im verschlüsselten Secure Storage — wie
/// [OnboardingStore] und der DB-Schlüssel. Zwei Keys (Theme + Akzent),
/// entsprechend `sc-theme` / `sc-accent` im Mockup.
class ThemeSettingsStore {
  static const _kTheme = 'appearance_theme_v1';
  static const _kAccent = 'appearance_accent_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<ThemeSettings> load() async {
    try {
      final theme = await _storage.read(key: _kTheme);
      final accent = await _storage.read(key: _kAccent);
      return ThemeSettings(
        themeId: _validTheme(theme) ? theme! : 'dark',
        accentId: _validAccent(accent) ? accent! : 'amber',
      );
    } catch (_) {
      return const ThemeSettings(); // im Zweifel Dunkel/Amber
    }
  }

  Future<void> save(ThemeSettings s) async {
    try {
      await _storage.write(key: _kTheme, value: s.themeId);
      await _storage.write(key: _kAccent, value: s.accentId);
    } catch (_) {/* best-effort */}
  }

  static bool _validTheme(String? id) => id != null && kThemes.any((t) => t.id == id);
  static bool _validAccent(String? id) => id != null && kAccents.any((a) => a.id == id);
}

/// Startwert, den [main] mit der geladenen Wahl überschreibt (kein Theme-Flash
/// beim Kaltstart). Ohne Override: Default Dunkel/Amber.
final themeSettingsInitProvider = Provider<ThemeSettings>((_) => const ThemeSettings());

/// Aktive Theme-Wahl. Änderungen greifen sofort app-weit und werden persistiert.
final themeSettingsProvider =
    NotifierProvider<ThemeSettingsNotifier, ThemeSettings>(ThemeSettingsNotifier.new);

class ThemeSettingsNotifier extends Notifier<ThemeSettings> {
  final _store = ThemeSettingsStore();

  @override
  ThemeSettings build() => ref.read(themeSettingsInitProvider);

  void setTheme(String themeId) {
    state = state.copyWith(themeId: themeId);
    _store.save(state);
  }

  void setAccent(String accentId) {
    state = state.copyWith(accentId: accentId);
    _store.save(state);
  }
}

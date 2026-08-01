import 'dart:async';
import 'package:disponere/core/theme/app_palette.dart';

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/recovery/recovery_service.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/share/markdown_share.dart';
import 'package:disponere/core/theme/app_colors.dart';
import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:disponere/data/transcription/sherpa_transcription_service.dart';
import 'package:disponere/domain/services/journal_repository.dart';
import 'package:disponere/features/onboarding/onboarding_screen.dart';
import 'package:disponere/features/onboarding/onboarding_store.dart';
import 'package:disponere/features/shell/shell_screen.dart';
import 'package:disponere/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Einmalige Einrichtung beim ersten Start: DB seeden + alle drei Modelle
// herunterladen. Beim zweiten Start sind alle Dateien lokal → schneller
// Durchlauf ohne Download-UI.

enum _Ms { idle, downloading, done }

/// Verpflichtende, idempotente Persistenzschritte vor jeder Modellprüfung und
/// Navigation. `Err` wird bewusst in den einen Bootstrap-Fehlerkanal gehoben.
Future<void> performRequiredBootstrapWrites({
  required JournalRepository repository,
  required String userId,
  required String seedLanguage,
}) async {
  final migration = await repository.migrateLocalUserId(to: userId);
  if (migration.isErr) throw migration.error;
  final seed = await repository.seedDefaultCategories(
    userId,
    language: seedLanguage,
  );
  if (seed.isErr) throw seed.error;
}

class BootstrapScreen extends ConsumerStatefulWidget {
  const BootstrapScreen({super.key});

  @override
  ConsumerState<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends ConsumerState<BootstrapScreen> {
  _Ms _whisper = _Ms.idle;
  _Ms _e5 = _Ms.idle;
  _Ms _qwen = _Ms.idle;
  double _qwenProgress = 0; // 0.0–1.0
  bool _showCards = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    try {
      // Nur der app-eigene Export-Unterordner wird bereinigt. Dies läuft vor
      // jeder Navigation und bleibt bei Dateisystemfehlern best-effort.
      await cleanupStaleMarkdownExports();
      // Warte auf verschlüsselte DB, seede Default-Kategorien (idempotent).
      // SEED-Sprache: beim allerersten Start = aktuelle Sprach-Einstellung,
      // danach fest persistiert — ein späterer Sprachwechsel fasst die
      // Kategorien (Namen + kalibrierte e5-Prototypen) bewusst NICHT an.
      await ref.read(databaseProvider.future);
      final seedStore = SeedLanguageStore();
      final stored = await seedStore.load();
      final String seedLang;
      if (stored == null) {
        seedLang = ref.read(languageProvider);
        await seedStore.save(seedLang);
      } else {
        seedLang = stored;
      }
      // AP-0: Bestands-Zeilen (Phase 1, user_id='local') einmalig auf die stabile
      // User-ID umschreiben — VOR dem Seed, sonst legt der Seed unter der neuen ID
      // ein zweites Kategorie-Set an (die alten unter 'local' blieben verwaist).
      // Idempotent: nach dem Umschreiben ist es ein No-op.
      final userId = ref.read(currentUserIdProvider);
      await performRequiredBootstrapWrites(
        repository: ref.read(repositoryProvider),
        userId: userId,
        seedLanguage: seedLang,
      );

      // Transiente Instanzen nur für Verfügbarkeits-Check / Download —
      // der Riverpod-Singleton bleibt unberührt; er initialisiert Session
      // lazily beim ersten warmUp() aus der Pipeline.
      final stt = SherpaTranscriptionService();
      final clf = EmbeddingClassifier();
      final cl = GemmaCleanupService();

      final results = await Future.wait([
        stt.isAvailable(),
        clf.isAvailable(),
        cl.isAvailable(),
      ]);
      final whisperOk = results[0];
      final e5Ok = results[1];
      final qwenOk = results[2];

      // Alte Modell-Varianten aufräumen (nach einem Modellwechsel bleiben sonst
      // GB an ungenutzten Dateien liegen) — best-effort, blockiert den Start nicht.
      unawaited(
        Future.wait([
          stt.cleanupOldModels(),
          clf.cleanupOldModels(),
          cl.cleanupOldModels(),
        ]),
      );

      if (whisperOk && e5Ok && qwenOk) {
        await _go();
        return;
      }

      // Mindestens ein Modell fehlt → Download-UI zeigen
      setState(() {
        _showCards = true;
        _whisper = whisperOk ? _Ms.done : _Ms.idle;
        _e5 = e5Ok ? _Ms.done : _Ms.idle;
        _qwen = qwenOk ? _Ms.done : _Ms.idle;
      });

      // Downloads dauern Minuten — nach jedem await auf mounted prüfen, sonst
      // wirft setState nach einem Widget-Abbau (z.B. App-Neustart mitten drin).
      if (!whisperOk) {
        setState(() => _whisper = _Ms.downloading);
        await stt.ensureReady();
        if (!mounted) return;
        setState(() => _whisper = _Ms.done);
      }

      if (!e5Ok) {
        setState(() => _e5 = _Ms.downloading);
        await clf.ensureDownloaded();
        if (!mounted) return;
        setState(() => _e5 = _Ms.done);
      }

      if (!qwenOk) {
        setState(() {
          _qwen = _Ms.downloading;
          _qwenProgress = 0;
        });
        await cl.downloadIfNeeded(
          onProgress: (p) {
            if (mounted) setState(() => _qwenProgress = p / 100.0);
          },
        );
        if (!mounted) return;
        setState(() => _qwen = _Ms.done);
      }

      await _go();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _go() async {
    if (!mounted) return;
    // Crash-Recovery VOR der Navigation: unfertige Notizen (durch App-Schließen
    // abgebrochen) wieder in die Queue stellen. Best-effort — blockiert den Start
    // nicht (Fehler werden verschluckt); die Jobs laufen danach im Hintergrund,
    // der Nutzer sieht sie als Job-Karten in Home/Journal.
    try {
      await RecoveryService(
        ref.read(repositoryProvider),
        ref.read(activeJobProvider.notifier),
      ).recover(userId: ref.read(currentUserIdProvider));
    } catch (_) {
      /* Recovery darf den Start nie verhindern */
    }
    if (!mounted) return;
    // NavigatorState vorab greifen — bleibt über Async-Grenzen/pushReplacement gültig.
    final nav = Navigator.of(context);
    final seen = await OnboardingStore().seen();
    if (!mounted) return;
    if (seen) {
      unawaited(
        nav.pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const ShellScreen()),
        ),
      );
      return;
    }
    // Erststart → Einführung, danach Shell (+ „gesehen" merken).
    unawaited(
      nav.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => OnboardingScreen(
            onDone: () async {
              await OnboardingStore().markSeen();
              unawaited(
                nav.pushReplacement(
                  MaterialPageRoute<void>(builder: (_) => const ShellScreen()),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _ErrorView(
        error: _error.toString(),
        onRetry: () {
          setState(() {
            _error = null;
            _showCards = false;
          });
          _run();
        },
      );
    }

    if (!_showCards) {
      return const _SpinnerView();
    }

    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 32, 22, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Disponere',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: context.colors.text,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppLocalizations.of(context)!.setupSubtitle,
                style: TextStyle(fontSize: 14, color: context.colors.textMut),
              ),
              const SizedBox(height: 36),
              _ModelCard(
                icon: Icons.mic_rounded,
                title: AppLocalizations.of(context)!.modelStt,
                subtitle: 'Whisper small · ~358 MB',
                status: _whisper,
                progress: null,
              ),
              const SizedBox(height: 12),
              _ModelCard(
                icon: Icons.label_rounded,
                title: AppLocalizations.of(context)!.modelClassify,
                subtitle: 'e5-base ONNX · ~266 MB',
                status: _e5,
                progress: null,
              ),
              const SizedBox(height: 12),
              _ModelCard(
                icon: Icons.auto_fix_high_rounded,
                title: AppLocalizations.of(context)!.modelCleanup,
                subtitle: 'Qwen 2.5 1.5B · ~1.6 GB',
                status: _qwen,
                progress: _qwen == _Ms.downloading ? _qwenProgress : null,
              ),
              const Spacer(),
              const _Footer(),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sub-Widgets ──────────────────────────────────────────────────────────────

class _SpinnerView extends StatelessWidget {
  const _SpinnerView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: context.colors.accent,
        ),
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.progress,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final _Ms status;
  final double? progress; // null = indeterminate, 0.0–1.0 = determinate

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: context.colors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.colors.text,
                  ),
                ),
              ),
              _StatusBadge(status: status, progress: progress),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: context.colors.textDim),
          ),
          if (status == _Ms.downloading) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (progress != null && progress! > 0) ? progress : null,
                backgroundColor: context.colors.border,
                color: context.colors.accent,
                minHeight: 4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, required this.progress});
  final _Ms status;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      _Ms.done => Icon(
        Icons.check_circle_rounded,
        size: 20,
        color: AppColors.offlineGreen,
      ),
      _Ms.downloading => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (progress != null && progress! > 0)
            Text(
              '${(progress! * 100).round()} %',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.colors.accent,
              ),
            ),
          const SizedBox(width: 8),
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.colors.accent,
            ),
          ),
        ],
      ),
      _Ms.idle => Icon(
        Icons.radio_button_unchecked_rounded,
        size: 20,
        color: context.colors.textFaint,
      ),
    };
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: AppColors.offlineGreen,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          AppLocalizations.of(context)!.setupFooter,
          style: TextStyle(fontSize: 12, color: context.colors.textDim),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: AppColors.coral,
              ),
              const SizedBox(height: 20),
              Text(
                AppLocalizations.of(context)!.setupFailed,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: context.colors.text,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: context.colors.textMut,
                ),
              ),
              const SizedBox(height: 32),
              GestureDetector(
                onTap: onRetry,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    color: context.colors.accent.withValues(alpha: 0.15),
                    border: Border.all(
                      color: context.colors.accent.withValues(alpha: 0.4),
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.retryLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.colors.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

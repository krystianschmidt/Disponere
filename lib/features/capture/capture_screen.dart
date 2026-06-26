import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// TODO(Phase 1): Vollständiger Aufnahme-Screen mit Push-to-talk, Live-Transkript,
// Pipeline-Stream-Anzeige und farbiger Live-Sortierung.
class CaptureScreen extends ConsumerWidget {
  const CaptureScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Disponere',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w300),
            ),
            const SizedBox(height: 8),
            Text(
              'Sprachtagebuch — Phase 0',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.primary.withValues(alpha:0.7),
              ),
            ),
            const SizedBox(height: 48),
            // Placeholder — wird durch echten Mic-Button ersetzt (Stimme.dc.html als Referenz)
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.primary.withValues(alpha:0.15),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                ),
              ),
              child: Icon(
                Icons.mic,
                size: 36,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Spikes ausstehend',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha:0.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

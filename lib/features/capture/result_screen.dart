import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

enum _Tab { summary, clean, raw }

class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  _Tab _tab = _Tab.clean;

  void _save() => Navigator.of(context).popUntil((r) => r.isFirst);
  void _discard() => _showDiscardDialog();

  void _showDiscardDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => _DiscardDialog(onConfirm: () => Navigator.of(context).popUntil((r) => r.isFirst)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ResultHeader(),
              const SizedBox(height: 16),
              _CategoryRow(),
              const SizedBox(height: 22),
              _TabBar(selected: _tab, onTab: (t) => setState(() => _tab = t)),
              const SizedBox(height: 18),
              Expanded(child: _TabContent(tab: _tab)),
              const SizedBox(height: 20),
              _ActionButtons(onSave: _save, onDiscard: _discard),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final time = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    const months = ['Jan','Feb','Mär','Apr','Mai','Jun','Jul','Aug','Sep','Okt','Nov','Dez'];
    final date = '${now.day}. ${months[now.month - 1]} ${now.year}';

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          const Text('NEUER EINTRAG',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600,
                  color: AppColors.textDim, letterSpacing: 0.5)),
          const Spacer(),
          Text('$time · $date',
              style: const TextStyle(fontSize: 13, color: AppColors.textMut)),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Text('Automatisch einsortiert · ',
                style: TextStyle(fontSize: 12, color: AppColors.textDim)),
            Text('Spike 3 ausstehend',
                style: TextStyle(fontSize: 12, color: AppColors.textMut)),
          ],
        ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: const [
            _CategoryChip(label: 'Beruf & Arbeit', color: AppColors.catWork),
          ],
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Text(label,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('HOCH',
                style: TextStyle(
                    fontSize: 10, fontWeight: FontWeight.w700,
                    color: color, letterSpacing: 0.3)),
          ),
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onTab});
  final _Tab selected;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.inset,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _TabBtn(label: 'Zusammenfassung', tab: _Tab.summary, selected: selected, onTap: onTab),
          _TabBtn(label: 'Bereinigt', tab: _Tab.clean, selected: selected, onTap: onTab),
          _TabBtn(label: 'Roh', tab: _Tab.raw, selected: selected, onTap: onTab),
        ],
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  const _TabBtn({required this.label, required this.tab, required this.selected, required this.onTap});
  final String label;
  final _Tab tab;
  final _Tab selected;
  final ValueChanged<_Tab> onTap;

  @override
  Widget build(BuildContext context) {
    final active = tab == selected;
    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(tab),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.surface2 : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600,
              color: active ? AppColors.text : AppColors.textMut,
            ),
          ),
        ),
      ),
    );
  }
}

class _TabContent extends StatelessWidget {
  const _TabContent({required this.tab});
  final _Tab tab;

  static const _placeholder =
      'Diesen Text siehst du nach der ersten echten Aufnahme. '
      'Spikes 1–3 müssen abgeschlossen sein, damit Transkript, '
      'Bereinigung und Sortierung hier erscheinen.';

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: switch (tab) {
        _Tab.summary => _SummaryPlaceholder(),
        _Tab.clean   => Text(_placeholder,
            style: const TextStyle(fontSize: 17, height: 1.72, color: AppColors.textSoft)),
        _Tab.raw     => Text(_placeholder,
            style: const TextStyle(
                fontSize: 16, height: 1.7, color: AppColors.textDim2,
                fontStyle: FontStyle.italic)),
      },
    );
  }
}

class _SummaryPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: const [
        _Bullet(color: AppColors.catWork, text: 'Zusammenfassung erscheint nach Spike 2 (LLM-Cleanup).'),
        SizedBox(height: 12),
        _Bullet(color: AppColors.catMentalHealth, text: 'Bullet-Points werden automatisch aus dem Transkript extrahiert.'),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Container(
            width: 7, height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(text,
              style: const TextStyle(fontSize: 16, height: 1.5, color: AppColors.textSoft)),
        ),
      ],
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({required this.onSave, required this.onDiscard});
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // save & edit
        GestureDetector(
          onTap: onSave,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 15),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border3),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.edit_rounded, size: 17, color: AppColors.text),
                SizedBox(width: 8),
                Text('Speichern & bearbeiten',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                        color: AppColors.text)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 11),
        // primary save
        GestureDetector(
          onTap: onSave,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.text,
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Text('Im Journal speichern',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                    color: AppColors.onAccent)),
          ),
        ),
        const SizedBox(height: 11),
        // discard
        GestureDetector(
          onTap: onDiscard,
          child: const SizedBox(
            width: double.infinity,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('Verwerfen',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                      color: AppColors.textMut)),
            ),
          ),
        ),
      ],
    );
  }
}

class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog({required this.onConfirm});
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.inset,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48, height: 48,
              decoration: const BoxDecoration(
                  color: AppColors.coralSurf, shape: BoxShape.circle),
              child: const Icon(Icons.delete_outline_rounded, size: 24, color: AppColors.coral),
            ),
            const SizedBox(height: 14),
            const Text('Aufnahme verwerfen?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            const Text(
              'Der bereinigte Text und die Zuordnung gehen verloren.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.textMut),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.border3),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Text('Abbrechen',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                              color: AppColors.text2)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      Navigator.of(context).pop();
                      onConfirm();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.coral,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Text('Verwerfen',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                              color: AppColors.text)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

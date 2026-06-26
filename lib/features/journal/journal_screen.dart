import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class JournalScreen extends StatelessWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _JournalHeader(),
            _SearchBar(),
            _CategoryFilterRow(),
            _TimeFilterRow(),
            const Expanded(child: _EmptyJournal()),
          ],
        ),
      ),
    );
  }
}

class _JournalHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text('Journal',
              style: TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w600,
                  letterSpacing: -0.3, color: AppColors.text)),
          SizedBox(height: 2),
          Text('Noch keine Einträge',
              style: TextStyle(fontSize: 14, color: AppColors.textMut)),
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.inset,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: const [
            Icon(Icons.search_rounded, size: 18, color: AppColors.textDim),
            SizedBox(width: 9),
            Expanded(
              child: Text('Kategorie oder Unterkategorie suchen …',
                  style: TextStyle(fontSize: 15, color: AppColors.textDim)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryFilterRow extends StatelessWidget {
  static const _cats = [
    ('Mentale Gesundheit', AppColors.catMentalHealth),
    ('Beruf & Arbeit', AppColors.catWork),
    ('Familie', AppColors.catFamily),
    ('Beziehungen', AppColors.catRelations),
    ('Körper', AppColors.catBody),
    ('Finanzen', AppColors.catFinance),
    ('Alltag', AppColors.catMisc),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Row(
        children: [
          _Chip(label: 'Alle', color: AppColors.accent, selected: true),
          const SizedBox(width: 8),
          ..._cats.map((c) => Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _Chip(label: c.$1, color: c.$2, selected: false),
          )),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, required this.selected});
  final String label;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? color.withValues(alpha: 0.15) : Colors.transparent,
        border: Border.all(
          color: selected ? color.withValues(alpha: 0.5) : AppColors.border2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!selected) ...[
            Container(width: 7, height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Text(label,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600,
                  color: selected ? color : AppColors.text2)),
        ],
      ),
    );
  }
}

class _TimeFilterRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
      child: Row(
        children: [
          const Icon(Icons.schedule_rounded, size: 13, color: AppColors.textFaint),
          const SizedBox(width: 4),
          const Text('ZEIT',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                  color: AppColors.textFaint, letterSpacing: 0.4)),
          const SizedBox(width: 8),
          _timeChip('2025'),
          const SizedBox(width: 6),
          _timeChip('2026'),
        ],
      ),
    );
  }

  Widget _timeChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.inset,
        border: Border.all(color: AppColors.border2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
              color: AppColors.text2)),
    );
  }
}

class _EmptyJournal extends StatelessWidget {
  const _EmptyJournal();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.auto_stories_outlined, size: 36, color: AppColors.border3),
          SizedBox(height: 12),
          Text('Noch keine Einträge',
              style: TextStyle(fontSize: 15, color: AppColors.textMut)),
          SizedBox(height: 4),
          Text('Nimm etwas auf — es erscheint hier.',
              style: TextStyle(fontSize: 13, color: AppColors.textFaint)),
        ],
      ),
    );
  }
}

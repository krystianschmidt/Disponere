import 'package:flutter/material.dart';
import 'package:disponere/core/theme/app_palette.dart';

import '../../core/theme/app_colors.dart';

class SpikeHeader extends StatelessWidget {
  const SpikeHeader({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: TextStyle(
              fontSize: 20, fontWeight: FontWeight.w600, color: context.colors.text)),
      const SizedBox(height: 4),
      Text(subtitle,
          style: TextStyle(fontSize: 13, color: context.colors.textMut)),
    ]);
  }
}

class SpikeInfoBanner extends StatelessWidget {
  const SpikeInfoBanner({super.key, required this.text, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.colors.accent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, size: 16, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: TextStyle(fontSize: 13, height: 1.5,
                  color: color.withValues(alpha: 0.9))),
        ),
      ]),
    );
  }
}

class SpikeCard extends StatelessWidget {
  const SpikeCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class SpikePrimaryButton extends StatelessWidget {
  const SpikePrimaryButton({super.key, required this.label, this.icon, required this.onTap});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: context.colors.text,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: context.colors.onAccent),
            const SizedBox(width: 8),
          ],
          Text(label,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                  color: context.colors.onAccent)),
        ]),
      ),
    );
  }
}

class SpikeDangerButton extends StatelessWidget {
  const SpikeDangerButton({super.key, required this.label, this.icon, required this.onTap});
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.coral,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: context.colors.text),
            const SizedBox(width: 8),
          ],
          Text(label,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                  color: context.colors.text)),
        ]),
      ),
    );
  }
}

class SpikeStatusBox extends StatelessWidget {
  const SpikeStatusBox({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.inset,
        border: Border.all(color: context.colors.border2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 12, color: context.colors.textMut,
              fontFamily: 'monospace')),
    );
  }
}

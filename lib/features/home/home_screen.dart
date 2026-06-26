import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../capture/recording_screen.dart';
import '../capture/typing_screen.dart';
import '../spikes/spikes_shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;
  bool _fanOpen = false;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 2.1).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeOut),
    );
    _pulseOpacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.5, end: 0.0), weight: 70),
      TweenSequenceItem(tween: ConstantTween(0.0), weight: 30),
    ]).animate(_pulseCtrl);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 11) return 'Guten Morgen';
    if (h < 18) return 'Guten Tag';
    return 'Guten Abend';
  }

  String get _today {
    final now = DateTime.now();
    const days = ['Montag','Dienstag','Mittwoch','Donnerstag','Freitag','Samstag','Sonntag'];
    const months = ['Januar','Februar','März','April','Mai','Juni','Juli','August',
        'September','Oktober','November','Dezember'];
    return '${days[now.weekday - 1]}, ${now.day}. ${months[now.month - 1]}';
  }

  void _startRecording() {
    if (_fanOpen) { setState(() => _fanOpen = false); return; }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RecordingScreen()),
    );
  }

  void _startTyping() {
    setState(() => _fanOpen = false);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TypingScreen()),
    );
  }

  void _openSpikes() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SpikesShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: GestureDetector(
          onTap: _fanOpen ? () => setState(() => _fanOpen = false) : null,
          behavior: HitTestBehavior.translucent,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(greeting: _greeting, today: _today, onBadgeLongPress: _openSpikes),
                Expanded(child: _MicArea(
                  pulseScale: _pulseScale,
                  pulseOpacity: _pulseOpacity,
                  fanOpen: _fanOpen,
                  onMicDown: () {
                    if (!_fanOpen) _startRecording();
                  },
                  onLongPress: () => setState(() => _fanOpen = true),
                  onTyping: _startTyping,
                  onFanClose: () => setState(() => _fanOpen = false),
                )),
                _CategoryFilter(),
                const SizedBox(height: 20),
                _LastEntry(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Sub-widgets ----

class _Header extends StatelessWidget {
  const _Header({required this.greeting, required this.today, required this.onBadgeLongPress});
  final String greeting;
  final String today;
  final VoidCallback onBadgeLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w600,
                        letterSpacing: -0.3, color: AppColors.text)),
                const SizedBox(height: 3),
                Text(today,
                    style: const TextStyle(fontSize: 14, color: AppColors.textMut)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _OfflineBadge(onLongPress: onBadgeLongPress),
        ],
      ),
    );
  }
}

class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge({required this.onLongPress});
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: onLongPress,
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7, height: 7,
            decoration: const BoxDecoration(
              color: AppColors.offlineGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          const Text('Lokal · Offline',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600,
                  color: AppColors.textMut, letterSpacing: 0.2)),
        ],
      ),
      ),
    );
  }
}

class _MicArea extends StatelessWidget {
  const _MicArea({
    required this.pulseScale,
    required this.pulseOpacity,
    required this.fanOpen,
    required this.onMicDown,
    required this.onLongPress,
    required this.onTyping,
    required this.onFanClose,
  });

  final Animation<double> pulseScale;
  final Animation<double> pulseOpacity;
  final bool fanOpen;
  final VoidCallback onMicDown;
  final VoidCallback onLongPress;
  final VoidCallback onTyping;
  final VoidCallback onFanClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 200, height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // fan satellite: Tippen
              if (fanOpen)
                Positioned(
                  left: 16, top: 10,
                  child: _FanSatellite(
                    icon: Icons.keyboard_rounded,
                    label: 'Tippen',
                    onTap: onTyping,
                  ),
                ),
              // pulse ring
              AnimatedBuilder(
                animation: pulseScale,
                builder: (context, _) => Transform.scale(
                  scale: pulseScale.value,
                  child: Opacity(
                    opacity: pulseOpacity.value,
                    child: Container(
                      width: 118, height: 118,
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
              // mic button
              GestureDetector(
                onTap: onMicDown,
                onLongPress: onLongPress,
                child: Container(
                  width: 128, height: 128,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border3, width: 1.5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x99000000),
                        blurRadius: 30, offset: Offset(0, 8)),
                    ],
                  ),
                  child: const Icon(Icons.mic_rounded,
                      size: 42, color: AppColors.text),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('Tippen, um aufzunehmen',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                color: AppColors.textMut)),
        const SizedBox(height: 2),
        const Text('Halten für Tippen',
            style: TextStyle(fontSize: 12.5, color: AppColors.textDim)),
      ],
    );
  }
}

class _FanSatellite extends StatelessWidget {
  const _FanSatellite({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 62, height: 62,
            decoration: BoxDecoration(
              color: AppColors.inset,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border2),
              boxShadow: const [BoxShadow(color: Color(0xBF000000), blurRadius: 26, offset: Offset(0,10))],
            ),
            child: Icon(icon, size: 25, color: AppColors.text2),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMut)),
      ],
    );
  }
}

class _CategoryFilter extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.filter_list_rounded, size: 15, color: AppColors.textMut),
            SizedBox(width: 7),
            Text('Auf Kategorie beschränken',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    color: AppColors.textMut)),
          ],
        ),
      ),
    );
  }
}

class _LastEntry extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('ZULETZT',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600,
                color: AppColors.textDim, letterSpacing: 0.5)),
        const SizedBox(height: 11),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Stack(
            children: [
              // left color bar
              Positioned(left: -18, top: 0, bottom: 0,
                child: Container(
                  width: 3,
                  decoration: const BoxDecoration(
                    color: AppColors.catWork,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                    ),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8, height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.catWork, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      const Text('Beruf & Arbeit',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                              color: AppColors.catWork)),
                      const Spacer(),
                      const Text('Noch keine Einträge',
                          style: TextStyle(fontSize: 12, color: AppColors.textDim)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Hier erscheint dein letzter Eintrag nach der ersten Aufnahme.',
                    style: TextStyle(fontSize: 15, height: 1.5, color: AppColors.text2),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:disponere/core/theme/app_palette.dart';

import '../../core/theme/app_colors.dart';
import 'spike_widgets.dart';

class Spike4DeviceScreen extends StatefulWidget {
  const Spike4DeviceScreen({super.key});

  @override
  State<Spike4DeviceScreen> createState() => _Spike4DeviceScreenState();
}

class _Spike4DeviceScreenState extends State<Spike4DeviceScreen> {
  final Map<String, _CheckState> _checks = {
    'STT-Modell lädt ohne Crash': _CheckState.open,
    'LLM-Modell lädt ohne Crash': _CheckState.open,
    'Embedding-Klassifikation liefert plausible Kategorie': _CheckState.open,
    'STT + LLM gleichzeitig aktiv: kein OOM-Kill': _CheckState.open,
    'Voller Flow (Aufnahme → Ergebnis) in unter 60 Sek': _CheckState.open,
    'Gerät wird nur warm (nicht heiß)': _CheckState.open,
    'App bleibt flüssig während Transkription': _CheckState.open,
    'Nach 3 Durchläufen kein Absturz': _CheckState.open,
  };

  final Map<String, TextEditingController> _notes = {};

  String _deviceName = '';
  String _ramGb = '';
  String _os = '';

  @override
  void initState() {
    super.initState();
    for (final k in _checks.keys) {
      _notes[k] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final c in _notes.values) { c.dispose(); }
    super.dispose();
  }

  int get _passed => _checks.values.where((s) => s == _CheckState.pass).length;
  int get _failed => _checks.values.where((s) => s == _CheckState.fail).length;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SpikeHeader(
            title: 'Spike 4 — Geräte-Matrix',
            subtitle: 'RAM-Budget · Thermik · Stabilität',
          ),
          const SizedBox(height: 20),
          _DeviceInfo(
            nameController: TextEditingController(text: _deviceName),
            ramController: TextEditingController(text: _ramGb),
            osController: TextEditingController(text: _os),
            onChanged: (name, ram, os) => setState(() {
              _deviceName = name; _ramGb = ram; _os = os;
            }),
          ),
          const SizedBox(height: 20),
          _SummaryBar(passed: _passed, failed: _failed, total: _checks.length),
          const SizedBox(height: 16),
          ..._checks.entries.map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CheckRow(
              label: e.key,
              state: e.value,
              noteCtrl: _notes[e.key]!,
              onPass: () => setState(() => _checks[e.key] = _CheckState.pass),
              onFail: () => setState(() => _checks[e.key] = _CheckState.fail),
              onReset: () => setState(() => _checks[e.key] = _CheckState.open),
            ),
          )),
          const SizedBox(height: 20),
          _RamGuide(),
        ],
      ),
    );
  }
}

enum _CheckState { open, pass, fail }

class _DeviceInfo extends StatelessWidget {
  const _DeviceInfo({
    required this.nameController,
    required this.ramController,
    required this.osController,
    required this.onChanged,
  });
  final TextEditingController nameController;
  final TextEditingController ramController;
  final TextEditingController osController;
  final void Function(String, String, String) onChanged;

  @override
  Widget build(BuildContext context) {
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Testgerät',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.text)),
        const SizedBox(height: 12),
        _DeviceField(label: 'Gerät', hint: 'z.B. Samsung Galaxy S22', ctrl: nameController,
            onChanged: (_) => onChanged(nameController.text, ramController.text, osController.text)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _DeviceField(
              label: 'RAM', hint: '6 GB', ctrl: ramController,
              onChanged: (_) => onChanged(nameController.text, ramController.text, osController.text))),
          const SizedBox(width: 10),
          Expanded(child: _DeviceField(
              label: 'OS', hint: 'Android 13', ctrl: osController,
              onChanged: (_) => onChanged(nameController.text, ramController.text, osController.text))),
        ]),
      ]),
    );
  }
}

class _DeviceField extends StatelessWidget {
  const _DeviceField({
    required this.label,
    required this.hint,
    required this.ctrl,
    required this.onChanged,
  });
  final String label;
  final String hint;
  final TextEditingController ctrl;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
              color: context.colors.textDim, letterSpacing: 0.5)),
      const SizedBox(height: 4),
      TextField(
        controller: ctrl,
        onChanged: onChanged,
        style: TextStyle(fontSize: 14, color: context.colors.text),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: context.colors.textFaint, fontSize: 14),
          filled: true,
          fillColor: context.colors.inset,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: context.colors.border2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: context.colors.border2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: context.colors.border3),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          isDense: true,
        ),
      ),
    ]);
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.passed, required this.failed, required this.total});
  final int passed;
  final int failed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final open = total - passed - failed;
    return Row(children: [
      _Badge('$passed bestanden', AppColors.offlineGreen),
      const SizedBox(width: 8),
      _Badge('$failed fehlgeschlagen', AppColors.coral),
      const SizedBox(width: 8),
      _Badge('$open offen', context.colors.textDim),
    ]);
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.state,
    required this.noteCtrl,
    required this.onPass,
    required this.onFail,
    required this.onReset,
  });
  final String label;
  final _CheckState state;
  final TextEditingController noteCtrl;
  final VoidCallback onPass;
  final VoidCallback onFail;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final borderColor = switch (state) {
      _CheckState.pass => context.colors.greenBorder,
      _CheckState.fail => context.colors.coralBorder,
      _CheckState.open => context.colors.border,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label,
              style: TextStyle(fontSize: 14, color: context.colors.text))),
          const SizedBox(width: 8),
          if (state != _CheckState.open)
            GestureDetector(
              onTap: onReset,
              child: Icon(Icons.refresh_rounded, size: 16, color: context.colors.textDim),
            ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _CheckBtn(
            label: 'Bestanden',
            active: state == _CheckState.pass,
            color: AppColors.offlineGreen,
            onTap: onPass,
          ),
          const SizedBox(width: 8),
          _CheckBtn(
            label: 'Fehlgeschlagen',
            active: state == _CheckState.fail,
            color: AppColors.coral,
            onTap: onFail,
          ),
        ]),
        if (state == _CheckState.fail) ...[
          const SizedBox(height: 8),
          TextField(
            controller: noteCtrl,
            style: TextStyle(fontSize: 13, color: context.colors.text2),
            decoration: InputDecoration(
              hintText: 'Fehlerbeschreibung …',
              hintStyle: TextStyle(color: context.colors.textFaint, fontSize: 13),
              filled: true,
              fillColor: context.colors.inset,
              border: OutlineInputBorder(borderSide: BorderSide(color: context.colors.border2)),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: context.colors.border2)),
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              isDense: true,
            ),
          ),
        ],
      ]),
    );
  }
}

class _CheckBtn extends StatelessWidget {
  const _CheckBtn({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.15) : Colors.transparent,
          border: Border.all(
            color: active ? color : context.colors.border2, width: active ? 1.5 : 1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600,
                color: active ? color : context.colors.textDim)),
      ),
    );
  }
}

class _RamGuide extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('RAM messen — wie?',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.colors.text)),
        const SizedBox(height: 10),
        Text('Android:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.colors.textMut)),
        const SizedBox(height: 4),
        _Code('adb shell dumpsys meminfo com.disponere.disponere | grep "TOTAL"'),
        const SizedBox(height: 10),
        Text('iOS:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.colors.textMut)),
        const SizedBox(height: 4),
        Text('Xcode → Debug Navigator → Memory (während App läuft)',
            style: TextStyle(fontSize: 12, color: context.colors.text2)),
        const SizedBox(height: 10),
        Text('Mindestanforderung Phase 1: unter 1.8 GB RAM-Peak',
            style: TextStyle(fontSize: 12, color: context.colors.textMut, fontStyle: FontStyle.italic)),
      ]),
    );
  }
}

class _Code extends StatelessWidget {
  const _Code(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.colors.deep,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11, color: context.colors.accent, fontFamily: 'monospace')),
    );
  }
}

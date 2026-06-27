import 'package:flutter/material.dart';
import 'package:disponere/core/theme/app_palette.dart';

import 'spike1_stt.dart';
import 'spike2_llm.dart';
import 'spike3_embed.dart';
import 'spike4_device.dart';

class SpikesShell extends StatefulWidget {
  const SpikesShell({super.key});

  @override
  State<SpikesShell> createState() => _SpikesShellState();
}

class _SpikesShellState extends State<SpikesShell>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      appBar: AppBar(
        backgroundColor: context.colors.bg,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: context.colors.textMut),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Spike-Tests',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w600, color: context.colors.text)),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: context.colors.accent,
          labelColor: context.colors.accent,
          unselectedLabelColor: context.colors.textDim,
          labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          dividerColor: context.colors.border,
          tabs: const [
            Tab(text: 'STT'),
            Tab(text: 'LLM'),
            Tab(text: 'Embed'),
            Tab(text: 'Gerät'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          Spike1SttScreen(),
          Spike2LlmScreen(),
          Spike3EmbedScreen(),
          Spike4DeviceScreen(),
        ],
      ),
    );
  }
}

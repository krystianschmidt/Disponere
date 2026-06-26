import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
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
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.textMut),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Spike-Tests',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.text)),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.accent,
          labelColor: AppColors.accent,
          unselectedLabelColor: AppColors.textDim,
          labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          dividerColor: AppColors.border,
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

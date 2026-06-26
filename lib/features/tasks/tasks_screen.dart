import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('Aufgaben',
                            style: TextStyle(
                                fontSize: 26, fontWeight: FontWeight.w600,
                                letterSpacing: -0.3, color: AppColors.text)),
                        SizedBox(height: 2),
                        Text('Noch keine Aufgaben',
                            style: TextStyle(fontSize: 14, color: AppColors.textMut)),
                      ],
                    ),
                  ),
                  Container(
                    width: 42, height: 42,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add_rounded, size: 22, color: AppColors.onAccent),
                  ),
                ],
              ),
            ),
            const Expanded(child: _EmptyTasks()),
          ],
        ),
      ),
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.check_circle_outline_rounded, size: 36, color: AppColors.border3),
          SizedBox(height: 12),
          Text('Noch keine Aufgaben',
              style: TextStyle(fontSize: 15, color: AppColors.textMut)),
          SizedBox(height: 4),
          Text('Aufgaben aus deinen Einträgen landen hier.',
              style: TextStyle(fontSize: 13, color: AppColors.textFaint)),
        ],
      ),
    );
  }
}

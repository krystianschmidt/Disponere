import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/theme/app_colors.dart';
import 'features/shell/shell_screen.dart';

class DisponereApp extends ConsumerWidget {
  const DisponereApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Disponere',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      home: const ShellScreen(),
    );
  }

  ThemeData _buildTheme() {
    final base = GoogleFonts.hankenGroteskTextTheme(ThemeData.dark().textTheme)
        .apply(bodyColor: AppColors.text, displayColor: AppColors.text);

    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.accent,
        surface: AppColors.surface,
        onSurface: AppColors.text,
        onPrimary: AppColors.onAccent,
      ),
      textTheme: base,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        elevation: 0,
        titleTextStyle: GoogleFonts.hankenGrotesk(
          color: AppColors.text,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      useMaterial3: true,
    );
  }
}

/// تطبيق الثيمين الفاتح والداكن مع تتبع إعدادات النظام.
library;

import 'package:flutter/material.dart';

import 'tokens.dart';
import 'typography.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    final base = ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.terracotta,
        onPrimary: Colors.white,
        secondary: AppColors.teal,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        error: AppColors.tomato,
        outline: AppColors.line,
      ),
    );
    return _decorate(base, ink: AppColors.ink, secondary: AppColors.inkSecondary, line: AppColors.line);
  }

  static ThemeData dark() {
    final base = ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.terracotta,
        onPrimary: Colors.white,
        secondary: AppColors.mint,
        surface: AppColors.darkSurface,
        onSurface: AppColors.darkInk,
        error: AppColors.tomato,
        outline: AppColors.darkLine,
      ),
    );
    return _decorate(
      base,
      ink: AppColors.darkInk,
      secondary: AppColors.darkInkSecondary,
      line: AppColors.darkLine,
    );
  }

  static ThemeData _decorate(
    ThemeData base, {
    required Color ink,
    required Color secondary,
    required Color line,
  }) {
    final textTheme = base.textTheme.apply(
      bodyColor: ink,
      displayColor: ink,
    );
    return base.copyWith(
      textTheme: textTheme.copyWith(
        bodyMedium: AppText.body(size: 15, color: ink),
        bodySmall: AppText.label(size: 12, color: secondary),
        titleMedium: AppText.display(size: 22, color: ink),
        titleLarge: AppText.display(size: 28, color: ink),
        labelLarge: AppText.body(size: 15, color: ink, weight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppText.display(size: 24, color: ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: const BorderSide(color: AppColors.terracotta, width: 1.6),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      splashColor: AppColors.terracotta.withOpacity(0.12),
      highlightColor: AppColors.terracotta.withOpacity(0.08),
      visualDensity: VisualDensity.standard,
    );
  }

  static ThemeData forSettings(DisplaySettings settings, Brightness brightness) {
    final theme = brightness == Brightness.dark ? dark() : light();
    if (settings.textScale == 1.0) return theme;
    return theme.copyWith(
      textTheme: theme.textTheme.copyWith(
        bodyMedium: theme.textTheme.bodyMedium?.copyWith(fontSize: 15 * settings.textScale),
      ),
    );
  }
}

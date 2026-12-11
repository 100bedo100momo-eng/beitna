/// Design tokens: palette, typography, spacing and shape of the "بيت مصري دافي"
/// visual language. Every screen reads from here so the theme can be swapped
/// (light/dark, Arabic-Indic digits, larger text) in one place.
library;

import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  // --- فاتح (ورق كرافت) ---
  static const Color background = Color(0xFFF2E8D5);
  static const Color surface = Color(0xFFE8DCC3);
  static const Color surfaceRaised = Color(0xFFF8F0E2);
  static const Color ink = Color(0xFF2B2118);
  static const Color inkSecondary = Color(0xFF7A6A58);
  static const Color line = Color(0xFFD8C7AC);

  // --- داكن ---
  static const Color darkBackground = Color(0xFF1F1812);
  static const Color darkSurface = Color(0xFF2A2119);
  static const Color darkSurfaceRaised = Color(0xFF332A20);
  static const Color darkInk = Color(0xFFF3E9D8);
  static const Color darkInkSecondary = Color(0xFFB9A78F);
  static const Color darkLine = Color(0xFF4A3B2C);

  // --- الدلالات ---
  static const Color terracotta = Color(0xFFC4572F);
  static const Color teal = Color(0xFF1F6F6B);
  static const Color rose = Color(0xFFD9788A);
  static const Color olive = Color(0xFF6B7A3A);
  static const Color tomato = Color(0xFFB83A2E);
  static const Color honey = Color(0xFFD9A441);
  static const Color sand = Color(0xFFE4C89A);
  static const Color mint = Color(0xFF8FBFAB);

  /// لون الطرف الأول (التيراكوتا) والطرف الثاني (الأخضر المزرق).
  static const Color partnerOne = terracotta;
  static const Color partnerTwo = teal;
}

/// مسافات وأساسيات الشكل، بالنقاط.
class AppSpacing {
  const AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double page = 20;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusPill = 999;
  static const double tapTarget = 48;

  static const double radiusSm = 10;
  static const double radiusMd = 16;
  static const double radiusLg = 22;
  static const double radiusPill = 999;

  static const double tapTarget = 48;
}

enum AppRadius { sm, md, lg }

extension AppRadiusX on AppRadius {
  double get value {
    switch (this) {
      case AppRadius.sm:
        return AppSpacing.radiusSm;
      case AppRadius.md:
        return AppSpacing.radiusMd;
      case AppRadius.lg:
        return AppSpacing.radiusLg;
    }
  }
}

/// نموذج إعدادات العرض المحفوظة محليًا.
class DisplaySettings {
  const DisplaySettings({
    this.useArabicDigits = false,
    this.textScale = 1.0,
    this.reduceMotion = false,
    this.themeMode = ThemeMode.system,
  });

  final bool useArabicDigits;
  final double textScale;
  final bool reduceMotion;
  final ThemeMode themeMode;

  DisplaySettings copyWith({
    bool? useArabicDigits,
    double? textScale,
    bool? reduceMotion,
    ThemeMode? themeMode,
  }) {
    return DisplaySettings(
      useArabicDigits: useArabicDigits ?? this.useArabicDigits,
      textScale: textScale ?? this.textScale,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      themeMode: themeMode ?? this.themeMode,
    );
  }
}

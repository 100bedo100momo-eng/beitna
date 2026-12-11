/// Typography: Marhey is unavailable offline, so the display face is El Messiri
/// (the fallback named in the specification) and the reading face is Amiri.
/// Numbers use Plex Sans Arabic with tabular figures so columns never jitter.
library;

import 'package:flutter/material.dart';

import 'tokens.dart';

class AppText {
  const AppText._();

  static const String displayFamily = 'El Messiri';
  static const String bodyFamily = 'Amiri';
  static const String numberFamily = 'Plex Sans Arabic';

  /// عناوين الشاشة والشعار.
  static TextStyle display({
    double size = 30,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double height = 1.25,
  }) {
    return TextStyle(
      fontFamily: displayFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
      letterSpacing: 0.2,
    );
  }

  /// نصوص سردية دافية (رسائل توضيحية، خلاصات).
  static TextStyle roman({
    double size = 16,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double height = 1.6,
  }) {
    return TextStyle(
      fontFamily: bodyFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
    );
  }

  /// نصوص واجهة عادي.
  static TextStyle body({
    double size = 15,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double height = 1.45,
  }) {
    return TextStyle(
      fontFamily: numberFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
    );
  }

  static TextStyle label({
    double size = 12,
    Color? color,
    FontWeight weight = FontWeight.w500,
  }) {
    return body(size: size, color: color, weight: weight);
  }

  /// مبالغ: أرقام إنجليزية/عربية حسب الإعداد، وتباعد ثابت بين الأرقام.
  static TextStyle amount({
    double size = 18,
    Color? color,
    FontWeight weight = FontWeight.w600,
    bool useArabicDigits = false,
  }) {
    return TextStyle(
      fontFamily: numberFamily,
      fontSize: size,
      fontWeight: weight,
      height: 1.2,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
      // لا نضيف مسافة بين الأرقام: الأرقام العربية ضيقة ومتناسقة بطبيعتها.
      letterSpacing: useArabicDigits ? 0.2 : 0,
    );
  }

  /// رقم كبير في البطاقات (المبلغ الرئيسي).
  static TextStyle heroAmount({
    double size = 34,
    Color? color,
    bool useArabicDigits = false,
  }) {
    return amount(size: size, color: color, weight: FontWeight.w600, useArabicDigits: useArabicDigits);
  }
}

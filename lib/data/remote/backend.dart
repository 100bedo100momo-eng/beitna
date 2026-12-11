/// غلاف رقيق حول Supabase Auth وRealtime.
///
/// لا يحتوي هذا الملف على أي منطق أعمال: فقط تسجيل الدخول، تسجيل الخروج،
/// واستماع أحداث الجلسة. كل طلب بيانات يمرّ عبر `remote_household.dart`.
library;

import 'package:supabase_flutter/supabase_flutter.dart';

class Backend {
  Backend._(this.client);

  final SupabaseClient client;

  static Backend get instance {
    final client = Supabase.instance.client;
    if (!client.isInitialized) {
      throw StateError('لم يُهيّأ Supabase. اضبط --dart-define=SUPABASE_URL و SUPABASE_ANON_KEY.');
    }
    return Backend._(client);
  }

  Stream<AuthState> get authStateChanges => Supabase.instance.client.auth.onAuthStateChange;

  Session? get currentSession => Supabase.instance.client.auth.currentSession;

  User? get currentUser => Supabase.instance.client.auth.currentUser;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) {
    return Supabase.instance.client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
    Map<String, Object?>? data,
  }) {
    return Supabase.instance.client.auth.signUp(
      email: email.trim(),
      password: password,
      data: data,
    );
  }

  Future<void> signOut() => Supabase.instance.client.auth.signOut();

  Future<void> resetPasswordForEmail(String email) =>
      Supabase.instance.client.auth.resetPasswordForEmail(email.trim());

  /// تأكيد البريد بعد النقر على الرابط: يعيد تشغيل الجلسة.
  Future<AuthResponse?> confirmEmailOtp({required String tokenHash}) async {
    try {
      return await Supabase.instance.client.auth.verifyOtp(
        type: OtpType.emailChange,
        tokenHash: tokenHash,
      );
    } on AuthException {
      return null;
    }
  }

  /// استيراد جلسة من رابط إعادة التعيين / التأكيد (deep link).
  ///
  /// يعالج رابط `baytna://auth/callback` الذي يصلك من متصفح/بريد؛
  /// لو لم يتوفر معامل الرسالة نعود `null` ليتولى المتصفح معاودة تسجيل الدخول.
  Future<bool> importSessionFromCallbackUrl(Uri uri) async {
    final client = Supabase.instance.client;
    try {
      await client.auth.handleRedirectFromCustomUrl(uri.toString());
      return client.auth.currentSession != null;
    } on Object {
      final access = uri.queryParameters['access_token'];
      final refresh = uri.queryParameters['refresh_token'];
      if (access == null || refresh == null) return false;
      try {
        await client.auth.setSession(access, refresh);
        return client.auth.currentSession != null;
      } on Object {
        return false;
      }
    }
  }

  /// الطلبات التي ستُبثّ عبر Realtime.
  RealtimeChannel get householdChannel => Supabase.instance.client.channel('baytna-household');

  Future<void> disconnectRealtime() async {
    await Supabase.instance.client.removeAllChannels();
  }
}

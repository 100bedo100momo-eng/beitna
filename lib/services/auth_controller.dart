/// شاشة الدخول والتسجيل: تبسيط تدفق الإيميل + كلمة المرور.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/config.dart';
import '../app/providers.dart';

enum AuthMode { signIn, signUp }

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  AuthMode get mode => ref.read(authModeProvider);

  void switchMode() {
    ref.read(authModeProvider.notifier).state = mode == AuthMode.signIn
        ? AuthMode.signUp
        : AuthMode.signIn;
    state = const AuthState();
  }

  Future<void> submit(String email, String password) async {
    if (email.trim().isEmpty || password.length < 8) {
      state = state.copyWith(error: 'أدخل إيميلًا وكلمة سر من ثمانية أحرف على الأقل');
      return;
    }
    state = state.copyWith(busy: true, error: null);
    final backend = ref.read(backendProvider);
    try {
      if (mode == AuthMode.signUp) {
        await backend.signUpWithPassword(email: email, password: password);
        state = state.copyWith(busy: false, notice: 'تحقّق من بريدك ثم سجّل الدخول');
      } else {
        await backend.signInWithPassword(email: email, password: password);
        state = state.copyWith(busy: false);
        await ref.read(householdSelectionProvider.notifier).select(null);
      }
    } on AuthException catch (error) {
      state = state.copyWith(busy: false, error: _friendly(error));
    } on Object catch (error) {
      state = state.copyWith(busy: false, error: 'تعذّر الاتصال بالخادم');
    }
  }

  Future<void> resetPassword(String email) async {
    if (email.trim().isEmpty) {
      state = state.copyWith(error: 'أدخل الإيميل أولًا');
      return;
    }
    state = state.copyWith(busy: true, error: null);
    try {
      await backend.resetPasswordForEmail(email.trim());
      state = state.copyWith(busy: false, notice: 'أرسلنا رابط إعادة التعيين');
    } on AuthException catch (error) {
      state = state.copyWith(busy: false, error: _friendly(error));
    } on Object {
      state = state.copyWith(busy: false, error: 'تعذّر إرسال الرابط');
    }
  }

  String _friendly(AuthException error) {
    switch (error.message) {
      case 'Invalid login credentials':
        return 'الإيميل أو كلمة المرور غير صحيحة';
      case 'User already registered':
        return 'هذا الإيميل مسجّل — ادخل من صفحة الدخول';
      case 'Password should be at least 6 characters':
        return 'كلمة المرور قصيرة جدًا';
      default:
        return 'تعذّر إتمام العملية، حاول مرة أخرى';
    }
  }
}

class AuthState {
  const AuthState({
    this.busy = false,
    this.error,
    this.notice,
  });

  final bool busy;
  final String? error;
  final String? notice;

  AuthState copyWith({bool? busy, String? error, String? notice}) {
    return AuthState(
      busy: busy ?? this.busy,
      error: error ?? this.error,
      notice: notice ?? this.notice,
    );
  }
}

final authModeProvider = NotifierProvider<AuthModeController, AuthMode>(AuthModeController.new);

class AuthModeController extends Notifier<AuthMode> {
  @override
  AuthMode build() => AuthMode.signIn;

  void set(AuthMode mode) => state = mode;
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

/// حالة الجلسة الحالية (من `onAuthStateChange` + الجلسة المحفوظة).
final authStateProvider = StreamProvider<AuthState?>((ref) {
  final backend = ref.watch(backendProvider);
  final stream = backend.authStateChanges.map((state) => state.session?.user);
  final current = backend.currentUser;
  return current == null ? stream : Stream<User?>.multi([Stream.value(current), stream]);
});

/// إشارة «هل دخل المستخدم البيت» — تُستعمل لاختيار الصفحة الأولى.
final sessionReadyProvider = Provider<bool>((ref) {
  final auth = ref.watch(authStateProvider);
  return auth.hasValue && auth.valueOrNull != null;
});

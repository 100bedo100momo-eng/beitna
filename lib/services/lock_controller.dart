/// قفل الواجهة: PIN من ستّة أرقام + بصمة، ويُعدّ قفلًا للشاشة فقط
/// (لا يشفّر قاعدة البيانات ولا يمنع استمرار الجلسة).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../app/providers.dart';
import '../core/models/models.dart';

class LockController extends Notifier<bool> {
  static const String _pinHashKey = 'lock.pin_hash';
  static const String _saltKey = 'lock.salt';
  static const String _autoLockKey = 'lock.auto_lock_minutes';
  static const String _biometricKey = 'lock.biometric';

  @override
  bool build() => false;

  LocalStore get _store => ref.read(storeProvider);

  Future<void> lock() async {
    state = true;
  }

  Future<void> unlock() async {
    state = false;
  }

  Future<bool> hasPin() async {
    final hash = await _store.meta(_pinHashKey);
    return hash != null && hash.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    if (pin.length != 6 || !RegExp(r'^\d{6}$').hasMatch(pin)) {
      throw ArgumentError('القفل يجب أن يكون ستة أرقام');
    }
    final salt = _randomSalt();
    final digest = sha256.convert(utf8.encode('$salt:$pin'));
    await _store.setMeta(_saltKey, salt);
    await _store.setMeta(_pinHashKey, digest.convert().toString());
  }

  Future<bool> verifyPin(String pin) async {
    final hash = await _store.meta(_pinHashKey);
    final salt = await _store.meta(_saltKey);
    if (hash == null || salt == null) return false;
    final digest = sha256.convert(utf8.encode('$salt:$pin'));
    return digest.convert().toString() == hash;
  }

  Future<bool> biometricAvailable() async {
    try {
      final auth = LocalAuthentication();
      return await auth.canCheckBiometrics || await auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics() async {
    try {
      final auth = LocalAuthentication();
      final can = await auth.canCheckBiometrics || await auth.isDeviceSupported();
      if (!can) return false;
      return await auth.authenticate(
        localizedReason: 'افتح بيتنا لمواصلة تسجيل الدخول',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } on Object {
      return false;
    }
  }

  Future<int> autoLockMinutes() async {
    final raw = await _store.meta(_autoLockKey);
    return int.tryParse(raw ?? '') ?? 1;
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    await _store.setMeta(_autoLockKey, '$minutes');
  }

  Future<bool> biometricEnabled() async {
    final raw = await _store.meta(_biometricKey);
    return raw == '1';
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _store.setMeta(_biometricKey, enabled ? '1' : '0');
  }

  String _randomSalt() {
    final random = _Random();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(_digits[random.nextInt(10)]);
    }
    return buffer.toString();
  }

  static final _digits = '0123456789';
  static final _Random _random = _Random();

  /// مؤقت خفيف بدل `Random.secure` لتبسيط الاختبار.
  class _Random {
    int _state = 0x2545F491;
    int nextInt(int max) {
      _state = (_state * 1103515245 + 12345) & 0x7FFFFFFF;
      return _state % max;
    }
  }
}

/// قفل «بعد دقيقة في الخلفية» — يُدار من غلاف التطبيق.
class AutoLockTimer extends ChangeNotifier {
  AutoLockTimer({this.idleMinutes = 1});

  int idleMinutes;
  DateTime? _lastForeground;

  void markForeground() {
    _lastForeground = DateTime.now();
  }

  bool get shouldLock {
    final last = _lastForeground;
    if (last == null) return false;
    return DateTime.now().difference(last) >= Duration(minutes: idleMinutes);
  }
}

final lockControllerProvider =
    NotifierProvider<LockController, bool>(LockController.new);

final autoLockTimerProvider = Provider<AutoLockTimer>((ref) {
  final timer = AutoLockTimer();
  ref.onDispose(timer.dispose);
  return timer;
});

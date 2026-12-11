/// إشعارات محلية تُرسل بوقت Africa/Cairo وتعمل أوفلاين.
///
/// هذا الملف لا يقرأ الشبكة: هيكلة الرسم يمرّر الرسالة والوقت، وبقية
/// التطبيق تختار من يستدعى (فاتورة، ميزانية، تنبيه اقتران).
library;

import 'package:flutter/foundation.dart';

import '../core/models/models.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../core/money.dart';

class LocalNotifications {
  LocalNotifications._();

  static final LocalNotifications instance = LocalNotifications._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    try {
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
        onDidReceiveNotificationResponse: (response) {
          // فتح الإشعار: يمرّر التطبيق المسار عبر `payload` في الإصدار القادم.
          debugPrint('notification tapped: ${response.payload}');
        },
      );
      _ready = true;
    } on Object {
      _ready = false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        return granted ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final granted = await ios.requestPermissions(alert: true, badge: true, sound: true);
        return granted ?? false;
      }
    } on Object {
      return false;
    }
    return true;
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id,
        title,
        body,
        const NotificationDetails(
          android: const AndroidNotificationDetails(
            'baytna_activity',
            'تحديثات بيتنا',
            channelDescription: 'عمليات الدفتر والتذكيرات',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: payload,
      );
    } on Object {
      // تجاهل أخطاء عرض الإشعار؛ لا يجب أن يخرب تطبيق الدفتر.
    }
  }

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? payload,
  }) async {
    if (!_ready) return;
    try {
      final scheduled = tz.TZDateTime.from(when, tz.local);
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        const NotificationDetails(
          android: const AndroidNotificationDetails(
            'baytna_reminders',
            'تذكيرات بيتنا',
            channelDescription: 'فاتورة قادمة أو ميزانية',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
    } on Object {
      // بعض الأجهزة لا تدعم الجدولة الدقيقة؛ تجاهل بهدوء.
    }
  }

  Future<void> cancel(int id) async {
    try {
      await _plugin.cancel(id);
    } on Object {
      return;
    }
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } on Object {
      return;
    }
  }
}

/// ربط الإشعارات المحلية ببيانات الدفتر.
class NotificationPlanner {
  const NotificationPlanner();

  /// يعيد أزواج (معرّف، عنوان، نص) للتذكير بفاتورة قادمة.
  List<({int id, String title, String body})> billReminders(
    List<Bill> bills, {
    required int nowUtcMs,
  }) {
    final result = <({int id, String title, String body})>[];
    for (final bill in bills) {
      if (bill.status != BillStatus.pending) continue;
      final delta = bill.dueAtMs - nowUtcMs;
      if (delta < 0 || delta > 3 * 24 * 3600 * 1000) continue;
      final id = _stableId(bill.id);
      result.add((
        id: id,
        title: 'فاتورة مستحقة',
        body: '${bill.period} — ${formatMinor(bill.amountMinor)} جنيه',
      ));
    }
    return result;
  }

  /// تنبيه الميزانية عند ٨٠٪ و١٠٠٪.
  List<({int id, String title, String body})> budgetAlerts({
    required int spentMinor,
    required int limitMinor,
    required String label,
  }) {
    if (limitMinor <= 0 || spentMinor <= 0) return const [];
    final ratio = spentMinor / limitMinor;
    if (ratio < 0.8) return const [];
    final id = _stableId('budget:$label:${ratio >= 1 ? 1 : 0}');
    return [
      (
        id: id,
        title: ratio >= 1 ? 'وصلت الميزانية إلى الحد' : 'بدأت الميزانية',
        body: '$label — ${((ratio * 100).round())}٪',
      ),
    ];
  }

  int _stableId(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash % 100000000;
  }
}

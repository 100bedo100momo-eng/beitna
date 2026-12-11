/// دخول Firebase Cloud Messaging.
///
/// كل شيء هنا «اختياري بأمان»: إن لم يُضبط `USE_FIREBASE=true` أو لم يتوفّر
/// ملف `google-services.json`، يبقى التطبيق يعمل مع إشعارات محلية فقط.
library;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../app/config.dart';
import '../data/remote/remote_household.dart';
import 'notifications_service.dart';

/// يُعيد رمز الجهاز إن نجح، أو `null` إن مُنع ضرورته.
Future<String?> initPush() async {
  if (!AppConfig.firebaseEnabled) return;
  try {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (options == null) return;
    await Firebase.initializeApp(options: options);
  } on Object {
    return;
  }

  try {
    await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
  } on Object {
    return;
  }

  try {
    return await FirebaseMessaging.instance.getToken();
  } on Object {
    return null;
  }
}

Future<void> registerDeviceToken(
  String token,
  String householdId,
  RemoteHousehold remote,
) async {
  try {
    await remote.registerDevice({
      'id': _deviceId(),
      'household_id': householdId,
      'platform': 'android',
      'fcm_token': token,
    });
  } on Object {
    return;
  }
}

String _deviceId() {
  final seed = DateTime.now().microsecondsSinceEpoch;
  return 'dev-${seed.toRadixString(36)}';
}

/// يعرض إشعارًا محليًا عند وصول رسالة البوث في الخلفية.
Future<void> handleBackgroundMessage(RemoteMessage message) async {
  final title = message.notification?.title ?? 'بيتنا';
  final body = message.notification?.body ?? message.data['body'] ?? '';
  await LocalNotifications.instance.show(
    id: _stableId(message.messageId ?? body),
    title: title,
    body: body,
    payload: message.data['url'],
  );
}

int _stableId(String key) {
  var hash = 0;
  for (final unit in key.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash % 100000000;
}

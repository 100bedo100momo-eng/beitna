/// يُستدعى بعد الإعداد الأول: يطلب إذن الإشعارات المحلية فقط.
library;

import 'package:flutter/material.dart';

import '../../services/notifications_service.dart';

Future<void> setupNotifications(BuildContext context) async {
  await LocalNotifications.instance.init();
  final granted = await LocalNotifications.instance.requestPermission();
  if (!granted && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('الإشعارات مقفلة من إعدادات النظام — يمكنك تفعيلها لاحقًا'),
      ),
    );
  }
}

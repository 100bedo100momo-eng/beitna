/// يُستدعى بعد اختيار البيت: يطلب إذن الإشعارات ويُسجّل رمز الجهاز إن أُمكن.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/remote/remote_household.dart';
import '../../services/notifications_service.dart';
import '../../services/push_service.dart';

Future<void> setupNotifications(BuildContext context, WidgetRef ref) async {
  await LocalNotifications.instance.init();
  final granted = await LocalNotifications.instance.requestPermission();
  if (!granted && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('الإشعارات مقفلة من إعدادات النظام — يمكنك تفعيلها لاحقًا'),
      ),
    );
  }
  final token = await initPush();
  final household = ref.read(householdSelectionProvider);
  if (token != null && household != null) {
    await registerDeviceToken(token, household, ref.read(remoteProvider));
  }
}

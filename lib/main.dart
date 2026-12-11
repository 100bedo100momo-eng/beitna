import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/models/models.dart';
import 'app/database_holder.dart';
import 'app/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // القاعدة المحلية تُفتح قبل أي شاشة: كل كتابة تحدث على النسخة نفسها.
  await DatabaseHolder.open();

  final container = ProviderContainer();
  final store = container.read(storeProvider);
  if (await store.householdById(localHouseholdId) == null) {
    await store.upsertHousehold(Household(
      id: localHouseholdId,
      name: 'بيتنا',
      ownerId: 'local',
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  runApp(UncontrolledProviderScope(container: container, child: const BaytnaApp()));
}

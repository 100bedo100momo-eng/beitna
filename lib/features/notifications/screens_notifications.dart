/// الإشعارات وعمليات «بحاجة مراجعة».
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/models/models.dart';
import '../../data/sync/sync_engine.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';
import '../../ui/icons/app_icons.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notifications = ref.watch(notificationsProvider).valueOrNull ?? const <Notification>[];
    final unread = notifications.where((n) => !n.isRead).length;
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            if (unread > 0)
              ListRow(
                title: '$unread إشعارات جديدة',
                subtitle: 'الضغط على إشعار يفتح العملية نفسها',
                icon: AppIcon(kind: GlyphKind.bell, size: 20, color: AppColors.honey),
              ),
            if (notifications.isEmpty)
              const EmptyState(
                title: 'لا إشعارات',
                message: 'سيظهر هنا ما يفعله الطرف الآخر في الدفتر.',
              )
            else
              for (final notification in notifications)
                ListRow(
                  title: notification.title.isEmpty ? notification.body : notification.title,
                  subtitle: notification.body,
                  trailing: notification.isRead
                      ? null
                      : Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AppColors.terracotta,
                            shape: BoxShape.circle,
                          ),
                        ),
                  icon: AppIcon(
                    kind: notification.kind == NotificationKind.billDue
                        ? GlyphKind.calendar
                        : notification.kind == NotificationKind.pairingRequest
                            ? GlyphKind.user
                            : GlyphKind.bell,
                    size: 20,
                  ),
                  onTap: () => _markRead(context, ref, notification),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _markRead(BuildContext context, WidgetRef ref, Notification notification) async {
    final store = ref.read(storeProvider);
    await store.upsertNotifications([
      notification.copyWithRead(),
    ]);
    ref.invalidate(notificationsProvider);
  }
}

class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final store = ref.watch(storeProvider);
    final engine = ref.watch(syncEngineProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('عمليات محتاجة مراجعة')),
      body: SafeArea(
        child: StreamBuilder<List<OutboxItem>>(
          stream: store.watchOutbox(),
          builder: (context, snapshot) {
            final blocked = (snapshot.data ?? const <OutboxItem>[])
                .where((item) => item.state == 'needs_review')
                .toList();
            if (blocked.isEmpty) {
              return const EmptyState(
                title: 'لا شيء معلق',
                message: 'كل العمليات التي أضفتها مُزامنة مع البيت.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              itemCount: blocked.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = blocked[index];
                return SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.op, style: AppText.body(size: 13, color: theme.colorScheme.onSurface.withOpacity(0.6))),
                      const SizedBox(height: 6),
                      Text(
                        item.lastError ?? 'تعذّر إرسال العملية',
                        style: AppText.roman(size: 13, color: AppColors.tomato),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SoftButton(
                            label: 'إعادة المحاولة',
                            color: AppColors.teal,
                            onPressed: () async {
                              await store.requeueOutbox(item.id);
                              await engine.syncNow();
                            },
                          ),
                          const SizedBox(width: 8),
                          TextAction(
                            label: 'تجاهل',
                            color: AppColors.tomato,
                            onPressed: () async {
                              await store.deleteOutbox(item.id);
                              ref.invalidate(syncEngineProvider);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
DART
echo written
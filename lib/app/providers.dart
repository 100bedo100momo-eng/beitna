/// توحيد المزوّدات (Riverpod) التي تستخدمها كل الشاشات.
///
/// القاعدة: لا تُنشأ أي شاشة بيانات إلا بعد تحميل قاعدة محلية؛ وكل قراءة
/// تمرّ عبر Stream ما لم يكن لها معنى (مثل الإعدادات).
library;

import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ledger/ledger_math.dart';
import '../core/models/models.dart';
import '../core/time/billing_clock.dart';
import '../data/local/app_database.dart';
import '../data/local/local_store.dart';
import 'database_holder.dart';
import '../ui/design_system/tokens.dart' show DisplaySettings;
import '../data/remote/backend.dart';
import '../data/remote/remote_household.dart';
import '../data/sync/sync_engine.dart';

/// قاعدة البيانات تُفتَح مرة واحدة قبل تشغيل التطبيق، فتبقى كل المزوّدات
/// متزامنة ولا تُنشأ اتصالان متوازيان على الملف نفسه.
final storeProvider = Provider<LocalStore>((ref) {
  return LocalStore(DatabaseHolder.db);
});

final backendProvider = Provider<Backend>((ref) {
  return Backend.instance;
});

final remoteProvider = Provider<RemoteHousehold>((ref) {
  return RemoteHousehold(Backend.instance.client);
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    store: ref.watch(storeProvider),
    backend: ref.watch(backendProvider),
    remote: ref.watch(remoteProvider),
  );
  ref.listen<String?>(effectiveHouseholdIdProvider, (previous, next) {
    engine.attachHousehold(next);
  });
  ref.onDispose(() {
    engine.dispose();
  });
  return engine;
});

/// يُحدَّث بعد أن يختار المستخدم بيتًا أو يدخله للتو.
class HouseholdSelection extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final householdSelectionProvider =
    NotifierProvider<HouseholdSelection, String?>(HouseholdSelection.new);

final effectiveHouseholdIdProvider = Provider<String?>((ref) {
  return ref.watch(householdSelectionProvider);
});

/// يقرأ هوية المستخدم المحفوظة محليًا.
final appUserProvider = FutureProvider<AppUser?>((ref) async {
  final store = ref.watch(storeProvider);
  final raw = await store.meta('auth.user');
  if (raw == null) return null;
  try {
    return AppUser.fromJson(
      Map<String, Object?>.from(jsonDecode(raw) as Map),
    );
  } on Object {
    return null;
  }
});

/// إعدادات العرض المحفوظة.
class DisplaySettingsController extends Notifier<DisplaySettings> {
  @override
  DisplaySettings build() => const DisplaySettings();

  Future<void> load() async {
    final store = ref.read(storeProvider);
    final raw = await store.meta('settings.display');
    if (raw != null) {
      try {
        final map = Map<String, Object?>.from(jsonDecode(raw) as Map);
        state = DisplaySettings(
          useArabicDigits: map['arabic_digits'] as bool? ?? false,
          textScale: (map['text_scale'] as num?)?.toDouble() ?? 1.0,
          reduceMotion: map['reduce_motion'] as bool? ?? false,
          themeMode: switch (map['theme']) {
            'dark' => ThemeMode.dark,
            'light' => ThemeMode.light,
            _ => ThemeMode.system,
          },
        );
      } on Object {
        return;
      }
    }
    if (state.useArabicDigits || state.textScale != 1.0) return;
  }

  Future<void> update(DisplaySettings next) async {
    state = next;
    final store = ref.read(storeProvider);
    await store.setMeta(
      'settings.display',
      jsonEncode({
        'arabic_digits': next.useArabicDigits,
        'text_scale': next.textScale,
        'reduce_motion': next.reduceMotion,
        'theme': switch (next.themeMode) {
          ThemeMode.dark => 'dark',
          ThemeMode.light => 'light',
          _ => 'system',
        },
      }),
    );
  }
}

final displaySettingsProvider =
    NotifierProvider<DisplaySettingsController, DisplaySettings>(DisplaySettingsController.new);

/// مهلة «التأكيد» للمبالغ الكبيرة (قرش).
final largeAmountThresholdProvider = NotifierProvider<LargeAmountController, int>(
  LargeAmountController.new,
);

class LargeAmountController extends Notifier<int> {
  @override
  int build() => 500000;

  Future<void> load() async {
    final store = ref.read(storeProvider);
    final raw = await store.meta('settings.large_amount_minor');
    if (raw != null) state = int.tryParse(raw) ?? state;
  }

  Future<void> set(int value) async {
    state = value;
    final store = ref.read(storeProvider);
    await store.setMeta('settings.large_amount_minor', '$value');
  }
}

/// ثابتات الفئات الافتراضية.
final defaultCategoriesProvider = Provider<List<Category>>((ref) => const [
      Category(
        id: 'cat-electric',
        householdId: '',
        name: 'كهربا',
        iconKey: 'electric',
        colorKey: 'terracotta',
      ),
      Category(
        id: 'cat-water',
        householdId: '',
        name: 'مية',
        iconKey: 'water',
        colorKey: 'teal',
      ),
      Category(
        id: 'cat-gas',
        householdId: '',
        name: 'غاز',
        iconKey: 'gas',
        colorKey: 'honey',
      ),
      Category(
        id: 'cat-internet',
        householdId: '',
        name: 'نت',
        iconKey: 'internet',
        colorKey: 'teal',
      ),
      Category(
        id: 'cat-mobile',
        householdId: '',
        name: 'موبايل',
        iconKey: 'mobile',
        colorKey: 'rose',
      ),
      Category(
        id: 'cat-rent',
        householdId: '',
        name: 'إيجار',
        iconKey: 'rent',
        colorKey: 'terracotta',
      ),
      Category(
        id: 'cat-food',
        householdId: '',
        name: 'أكل',
        iconKey: 'cart',
        colorKey: 'tomato',
      ),
      Category(
        id: 'cat-produce',
        householdId: '',
        name: 'خضار وفاكهة',
        iconKey: 'vegetables',
        colorKey: 'olive',
      ),
      Category(
        id: 'cat-transport',
        householdId: '',
        name: 'مواصلات',
        iconKey: 'transport',
        colorKey: 'teal',
      ),
      Category(
        id: 'cat-fuel',
        householdId: '',
        name: 'بنزين',
        iconKey: 'fuel',
        colorKey: 'honey',
      ),
      Category(
        id: 'cat-health',
        householdId: '',
        name: 'علاج',
        iconKey: 'health',
        colorKey: 'tomato',
      ),
      Category(
        id: 'cat-school',
        householdId: '',
        name: 'مدارس ودروس',
        iconKey: 'school',
        colorKey: 'terracotta',
      ),
      Category(
        id: 'cat-clothes',
        householdId: '',
        name: 'ملابس',
        iconKey: 'clothes',
        colorKey: 'teal',
      ),
      Category(
        id: 'cat-gifts',
        householdId: '',
        name: 'هدايا',
        iconKey: 'gifts',
        colorKey: 'rose',
      ),
      Category(
        id: 'cat-fun',
        householdId: '',
        name: 'ترفيه',
        iconKey: 'entertainment',
        colorKey: 'honey',
      ),
      Category(
        id: 'cat-repairs',
        householdId: '',
        name: 'صيانة',
        iconKey: 'repairs',
        colorKey: 'terracotta',
      ),
      Category(
        id: 'cat-kids',
        householdId: '',
        name: 'أطفال',
        iconKey: 'children',
        colorKey: 'teal',
      ),
      Category(
        id: 'cat-installments',
        householdId: '',
        name: 'قسط',
        iconKey: 'installments',
        colorKey: 'olive',
      ),
      Category(
        id: 'cat-salary',
        householdId: '',
        name: 'مرتب',
        iconKey: 'salary',
        colorKey: 'olive',
        kind: CategoryKind.income,
      ),
      Category(
        id: 'cat-bonus',
        householdId: '',
        name: 'مكافأة',
        iconKey: 'bonus',
        colorKey: 'honey',
        kind: CategoryKind.income,
      ),
      Category(
        id: 'cat-goals',
        householdId: '',
        name: 'أهداف',
        iconKey: 'goal',
        colorKey: 'teal',
      ),
    ]);
final characterKeysProvider = Provider<List<String>>(
  (ref) => const ['member-a', 'member-b', 'member-c', 'member-d', 'member-e', 'member-f', 'member-g', 'member-h'],
);

/// يبني نافذة الشهر الحالية ودواميها.
final currentMonthProvider = Provider<MonthWindow>((ref) {
  return monthWindowFor(DateTime.now().millisecondsSinceEpoch);
});

/// عنصر أول يحقق شرطًا، أو `null`.
T? firstWhereOrNull<T>(Iterable<T> items, bool Function(T item) test) {
  for (final item in items) {
    if (test(item)) return item;
  }
  return null;
}

/// فئات البيت.
final categoriesProvider = StreamProvider.family<List<Category>, String>((ref, householdId) {
  return ref.watch(storeProvider).watchCategories(householdId);
});

final billsProvider = StreamProvider.family<List<Bill>, String>((ref, householdId) {
  return ref.watch(storeProvider).watchBills(householdId);
});

final templatesProvider = StreamProvider.family<List<BillTemplate>, String>((ref, householdId) {
  return ref.watch(storeProvider).watchTemplates(householdId);
});

final budgetsProvider = StreamProvider.family<List<Budget>, String>((ref, householdId) {
  return ref.watch(storeProvider).watchBudgets(householdId);
});

final goalsProvider = StreamProvider.family<List<Goal>, String>((ref, householdId) {
  return ref.watch(storeProvider).watchGoals(householdId);
});

final totalBudgetProvider = FutureProvider.family<Budget?, String>((ref, householdId) async {
  final budgets = await ref.watch(budgetsProvider(householdId).future);
  return firstWhereOrNull(budgets, (budget) => budget.scope == 'total');
});

/// وضع الحساب لكل طرف، محسوبًا من الدفتر (لا يُخزَّن).
final membersProvider = Provider<List<MemberBalance>>((ref) {
  final entries = ref.watch(ledgerProvider).valueOrNull ?? const <LedgerEntry>[];
  final currentUser = ref.watch(appUserProvider).valueOrNull?.userId;
  final ids = <String>{for (final entry in entries) entry.userId};
  if (currentUser != null && currentUser.isNotEmpty) ids.add(currentUser);
  final result = <MemberBalance>[];
  for (final id in ids) {
    if (id.isEmpty || id == 'local') continue;
    result.add(MemberBalance(
      userId: id,
      label: id == currentUser ? 'أنت' : 'الطرف الآخر',
      pocketSpent: pocketPaidExpenses(entries.where((entry) => entry.userId == id).toList()),
      entitlement: memberEntitlement(entries, id),
    ));
  }
  result.sort((a, b) => b.entitlement.compareTo(a.entitlement));
  return result;
});

/// الإدخالات الخاصة ببيت معيّن، مرتّبة زمنيًا، وتحديث فوري عند أي كتابة.
final ledgerProvider = StreamProvider.autoDispose<List<LedgerEntry>>((ref) {
  final hh = ref.watch(effectiveHouseholdIdProvider);
  final store = ref.watch(storeProvider);
  if (hh == null) return Stream.value(const <LedgerEntry>[]);
  return store.watchEntries(hh);
});

/// الإشعارات المفتوحة للمستخدم الحالي.
final notificationsProvider = StreamProvider.autoDispose<List<Notification>>((ref) {
  final store = ref.watch(storeProvider);
  final user = ref.watch(appUserProvider).valueOrNull;
  if (user == null) return Stream.value(const <Notification>[]);
  return store.watchNotifications(user.userId);
});

/// إقران البيت: من جهة يبدأ بيت وينشئ كودًا، ومن الجهة الأخرى يدخله.
///
/// الكود يُنشأ على السيرفر (Supabase) وينتهي بعد ٢٤ ساعة، ويُستهلك مرة واحدة.
/// الشاشة تعرض عدّادًا تنازليًا محليًا وتستمع إلى الطلبات دون انتظار الشبكة.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/models/models.dart';
import '../onboarding/notification_setup.dart';
import '../../ui/design_system/components.dart';
import '../../ui/design_system/theme.dart';
import '../../ui/design_system/typography.dart';

enum PairingTab { create, join, waiting }

class PairScreen extends ConsumerStatefulWidget {
  const PairScreen({super.key});

  @override
  ConsumerState<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends ConsumerState<PairScreen> {
  PairingTab _tab = PairingTab.create;
  final _codeController = TextEditingController();
  String? _householdId;
  String? _pairingCode;
  int _expiresInSeconds = 24 * 3600;
  int _pendingSeconds = 0;
  String? _message;
  bool _busy = false;
  bool _notificationsAsked = false;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  Timer? _timer;

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_expiresInSeconds > 0) _expiresInSeconds--;
        if (_pendingSeconds > 0) _pendingSeconds--;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _createHousehold() async {
    setState(() => _busy = true);
    final remote = ref.read(remoteProvider);
    try {
      final result = await remote.createHousehold('بيتنا');
      final code = result['pairing_code'] as String?;
      final householdId = result['household_id'] as String?;
      if (code == null || householdId == null) throw StateError('response');
      setState(() {
        _householdId = householdId;
        _pairingCode = code;
        _expiresInSeconds = 24 * 3600;
        _tab = PairingTab.waiting;
        _message = null;
      });
      await ref.read(householdSelectionProvider.notifier).select(householdId);
      final user = ref.read(appUserProvider).valueOrNull;
      await ref.read(storeProvider).upsertHousehold(Household(
            id: householdId,
            name: 'بيتنا',
            ownerId: user?.userId ?? '',
            createdAtMs: DateTime.now().millisecondsSinceEpoch,
          ));
      if (!mounted) return;
      await setupNotifications(context, ref);
    } on Object catch (error) {
      setState(() => _message = 'تعذّر إنشاء البيت: $error');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _requestJoin() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length < 8) {
      setState(() => _message = 'الكود مكون من ثمانية أحرف');
      return;
    }
    setState(() => _busy = true);
    final remote = ref.read(remoteProvider);
    try {
      final result = await remote.requestJoin(code, null);
      if (result['ok'] != true) {
        setState(() => _message = _humanError(result['error'] as String?));
        return;
      }
      setState(() {
        _tab = PairingTab.waiting;
        _pendingSeconds = 60;
        _message = 'تم إرسال الطلب، انتظر موافقة صاحب البيت';
      });
    } on Object catch (error) {
      setState(() => _message = 'تعذّر إرسال الطلب: $error');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _checkApproval() async {
    if (_pendingSeconds > 0) return;
    setState(() => _busy = true);
    try {
      final summary = await ref.read(remoteProvider).householdSummary(_householdId ?? '');
      final members = (summary['members'] as List?) ?? const [];
      final joined = members.any((item) => (item as Map)['user_id'] == (ref.read(appUserProvider).valueOrNull?.userId));
      if (joined && !_notificationsAsked) {
        _notificationsAsked = true;
        await setupNotifications(context, ref);
      }
      setState(() => _message = joined ? 'تم قبولك في البيت' : 'لم يتم الموافقة بعد');
    } on Object {
      setState(() => _message = 'تعذّر التحقق من الموافقة');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ربط البيت')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _SegmentedControl(
              index: _tab.index,
              onChanged: (index) => setState(() => _tab = PairingTab.values[index]),
            ),
            const SizedBox(height: 20),
            if (_tab == PairingTab.create) ...[
              Text(
                'ابدأ بإنشاء بيت جديد. يُنشأ رمز من ثمانية أحرف صالح لمدة ٢٤ ساعة وللمرّة الواحدة.',
                style: AppText.roman(size: 14, color: theme.colorScheme.onSurface.withOpacity(0.75)),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'أنشئ البيت وأرسل الرمز',
                icon: Icons.home_work_outlined,
                busy: _busy,
                onPressed: _busy ? null : _createHousehold,
              ),
            ],
            if (_tab == PairingTab.join) ...[
              Text('أدخل الرمز الذي يريكه صاحبه', style: AppText.roman(size: 14)),
              const SizedBox(height: 16),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  style: AppText.display(size: 20),
                  decoration: const InputDecoration(
                    hintText: 'ABC12345',
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'اطلب الانضمام',
                icon: Icons.hand_holding_outlined,
                busy: _busy,
                onPressed: _busy ? null : _requestJoin,
              ),
            ],
            if (_tab == PairingTab.waiting) ...[
              if (_pairingCode != null) ...[
                Text('رمز بيتك', style: AppText.display(size: 18)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.terracotta.withOpacity(0.5)),
                  ),
                  child: Row(
                    children: [
                      Text(
                        _pairingCode!,
                        style: AppText.display(size: 28, color: AppColors.terracotta),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: _pairingCode!));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ الرمز')),
                          );
                        },
                        icon: const Icon(Icons.copy_all_outlined),
                        tooltip: 'نسخ',
                      ),
                      IconButton(
                        onPressed: () => Share.share(_pairingCode!),
                        icon: const Icon(Icons.share_outlined),
                        tooltip: 'مشاركة',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'ينتهي بعد ${_formatCountdown(_expiresInSeconds)} — وللمرّة الواحدة',
                  style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                ),
              ],
              if (_pendingSeconds > 0) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(value: 1 - (_pendingSeconds / 60), color: AppColors.teal),
                const SizedBox(height: 8),
                Text(
                  'بانتظار الموافقة… يتحقق تلقائيًا كل دقيقة',
                  style: AppText.label(color: theme.colorScheme.onSurface.withOpacity(0.7)),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 16),
                SurfaceCard(
                  color: AppColors.teal.withOpacity(0.12),
                  child: Text(_message!, style: AppText.roman(size: 14, color: AppColors.teal)),
                ),
              ],
              if (_householdId != null && _pairingCode == null) ...[
                const SizedBox(height: 16),
                SoftButton(
                  label: 'تحقق من الموافقة',
                  color: AppColors.teal,
                  onPressed: _busy ? null : _checkApproval,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _formatCountdown(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0) return '$hours ساعات و $minutes دقيقة';
    return '$minutes دقيقة';
  }

  String _humanError(String? error) {
    switch (error) {
      case 'invalid_code':
        return 'هذا الرمز غير صحيح أو انتهى صلاحيته';
      case 'locked':
        return 'تم اقفال المحاولات مؤقتًا، جرّب بعد خمس عشرة دقيقة';
      case 'expired':
        return 'الرمز انتهى — اطلب رمزًا جديدًا من صاحبه';
      case 'already_used':
        return 'هذا الرمز استُهلك بالفعل';
      default:
        return 'تعذّر إرسال الطلب';
    }
  }
}

class _SegmentedControl extends StatelessWidget {
  const _SegmentedControl({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        children: [
          for (final entry in PairingTab.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(entry.index),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: index == entry.index ? AppColors.terracotta : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: Text(
                    entry == PairingTab.create
                        ? 'ابدأ بيت'
                        : entry == PairingTab.join
                            ? 'ادخل كود'
                            : 'بانتظار الموافقة',
                    style: AppText.body(
                      size: 13,
                      color: index == entry.index ? Colors.white : theme.colorScheme.onSurface.withOpacity(0.75),
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

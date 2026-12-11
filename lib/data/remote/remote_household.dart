/// كل استدعاءات RPC المطلوبة للميزات — بلا SQL مباشر داخل الواجهة.
library;

import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, Object?> asPayload(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.from(value);
  }
  return const {};
}

int asInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double asDouble(Object? value, {double fallback = 0}) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

class RemoteHousehold {
  RemoteHousehold(this._client);

  final SupabaseClient _client;

  Future<Map<String, Object?>> _call(String function, [Map<String, Object?> args = const {}]) async {
    final response = await _client.rpc(function, args);
    return asPayload(response.data);
  }

  Future<Map<String, Object?>> createHousehold(String name) =>
      _call('create_household', {'p_name': name});

  Future<Map<String, Object?>> regeneratePairingCode(String householdId) =>
      _call('regenerate_pairing_code', {'p_household': householdId});

  Future<Map<String, Object?>> previewPairingCode(String code) =>
      _call('preview_pairing_code', {'p_code': code});

  Future<Map<String, Object?>> requestJoin(String code, String? displayName) =>
      _call('request_join', {
        'p_code': code,
        if (displayName != null) 'p_display_name': displayName,
      });

  Future<Map<String, Object?>> decideJoin(String requestId, bool approve) =>
      _call('decide_join', {'p_request_id': requestId, 'p_approve': approve});

  Future<Map<String, Object?>> serverTime() => _call('server_time');

  Future<Map<String, Object?>> syncPull(
    String householdId, {
    DateTime? cursor,
    int limit = 200,
  }) =>
      _call('sync_pull', {
        'p_household': householdId,
        if (cursor != null) 'p_cursor': cursor.toUtc().toIso8601String(),
        'p_limit': limit,
      });

  Future<Map<String, Object?>> householdSummary(String householdId) =>
      _call('household_summary', {'p_household': householdId});

  Future<Map<String, Object?>> pushOperation(String op, Map<String, Object?> payload) =>
      _call('apply_operation', {'p_op': op, 'p_payload': payload});

  Future<Map<String, Object?>> reportMonth({
    required String householdId,
    required DateTime start,
    required DateTime end,
  }) =>
      _call('report_month', {
        'p_household': householdId,
        'p_start': start.toUtc().toIso8601String(),
        'p_end': end.toUtc().toIso8601String(),
      });

  Future<String> ledgerChecksum({
    required String householdId,
    required DateTime start,
    required DateTime end,
  }) async {
    final response = await _client.rpc('fn_ledger_checksum', {
      'p_household': householdId,
      'p_start': start.toUtc().toIso8601String(),
      'p_end': end.toUtc().toIso8601String(),
    });
    final value = response.data;
    return value is String ? value : '';
  }

  Future<Map<String, Object?>> previewSettlement(String householdId, String memberId) =>
      _call('preview_settlement', {
        'p_household': householdId,
        'p_member': memberId,
      });

  Future<Map<String, Object?>> markBillPaid(String billId, String entryId) =>
      _call('mark_bill_paid', {'p_bill_id': billId, 'p_entry_id': entryId});

  Future<Map<String, Object?>> registerDevice(Map<String, Object?> payload) =>
      _call('register_device', {'p_payload': payload});

  Future<Map<String, Object?>> requestUnlink(String householdId) =>
      _call('request_unlink', {'p_household': householdId});

  Future<Map<String, Object?>> approveUnlink(String requestId) =>
      _call('approve_unlink', {'p_request_id': requestId});
}

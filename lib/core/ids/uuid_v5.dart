/// RFC 4122 UUIDv5 (name-based, SHA-1) — used to make bill ids deterministic.
///
/// A bill for template [templateId] in period `YYYY-MM` must resolve to the
/// same id on both phones even when they generate it offline at the same time.
/// The namespace is fixed by the product specification
/// (`6f1c2a9e-3b7d-4c58-9a41-2d8e5b7c1f30`) and the name is exactly
/// `"{template_id}|{YYYY-MM}"`; the SQL function in `supabase/schema.sql`
/// (`fn_uuid_v5`) implements the identical algorithm.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'uuid.dart';

const String billNamespaceUuid = '6f1c2a9e-3b7d-4c58-9a41-2d8e5b7c1f30';

/// Deterministic bill id for [templateId] and period [periodKey] (`YYYY-MM`).
String deterministicBillId(String templateId, String periodKey) {
  return uuidV5(billNamespaceUuid, '$templateId|$periodKey');
}

/// Computes an RFC 4122 v5 UUID for [namespace] (a UUID string) and [name].
String uuidV5(String namespace, String name) {
  final namespaceBytes = parseUuidBytes(namespace);
  final input = <int>[...namespaceBytes, ...utf8.encode(name)];
  final digest = sha1.convert(input);
  // RFC 4122 v5 keeps the first 16 of the 20 SHA-1 octets.
  final bytes = List<int>.from(digest.bytes.take(16));
  bytes[6] = (bytes[6] & 0x0F) | 0x50; // version 5
  bytes[8] = (bytes[8] & 0x3F) | 0x80; // RFC 4122 variant
  return formatUuidBytes(bytes);
}

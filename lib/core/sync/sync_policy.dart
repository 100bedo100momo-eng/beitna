/// Pure-Dart rules that decide what the sync engine does with a failed write.
///
/// Keeping them free of I/O makes them testable: the same functions run in the
/// app, in the property tests and in the documentation.
library;

/// What the sync engine should do after an error.
enum SyncOutcome {
  /// The write is committed (or was already committed).
  success,

  /// Retry later with a delay (network error, 5xx, timeout).
  retry,

  /// Retry later, but never immediately: the server rejected the payload.
  needsReview,
}

/// Exponential backoff with full jitter.
///
/// Attempt 1 waits ~1s, attempt 2 ~2s, attempt 3 ~4s … capped at 15 minutes.
/// Jitter avoids the "every phone retries at the same second" thundering herd
/// when a mobile network comes back.
class SyncBackoff {
  const SyncBackoff._();

  static const int baseSeconds = 1;
  static const int maxSeconds = 900;
  static const int jitterPercent = 20;

  /// Delay before retry number [attempt] (1-based).
  static Duration delayForAttempt(int attempt) {
    if (attempt <= 1) return const Duration(seconds: baseSeconds);
    final exponent = attempt - 1;
    var seconds = baseSeconds << exponent;
    if (seconds > maxSeconds) seconds = maxSeconds;
    return Duration(seconds: seconds);
  }

  /// Jittered delay; tests use a deterministic jitter of 0.
  static Duration jittered(int attempt, {int? seed}) {
    final base = delayForAttempt(attempt);
    if (seed == null) return base;
    final seconds = base.inSeconds;
    final delta = ((seconds * jitterPercent) ~/ 100);
    final span = delta == 0 ? 1 : delta;
    final value = seconds + (seed % (span * 2 + 1)) - span;
    return Duration(seconds: value < 1 ? 1 : value);
  }
}

/// Postgres SQLSTATE `23505` — unique violation.
const String pgUniqueViolation = '23505';

/// Postgres SQLSTATE `40001` — serialization failure (retryable).
const String pgSerializationFailure = '40001';

/// Postgres SQLSTATE `42501` — insufficient privilege (never retryable).
const String pgInsufficientPrivilege = '42501';

/// Classifies an error returned by Supabase (or thrown by the network stack).
///
/// The ledger's write path treats a unique violation on `reverses_entry_id`
/// as success: it means the reversal was already applied (for example after a
/// lost response), so retrying would double-count.
SyncOutcome classifySyncError({int? httpStatus, String? sqlState, String? message}) {
  if (sqlState != null && sqlState.isNotEmpty) {
    if (sqlState == pgUniqueViolation) return SyncOutcome.success;
    if (sqlState == pgSerializationFailure) return SyncOutcome.retry;
    if (sqlState == pgInsufficientPrivilege) return SyncOutcome.needsReview;
    if (sqlState.startsWith('4')) return SyncOutcome.retry;
    if (sqlState.startsWith('2') || sqlState.startsWith('28')) {
      return SyncOutcome.needsReview;
    }
  }
  final status = httpStatus ?? 0;
  if (status == 409 || status == 422) return SyncOutcome.needsReview;
  if (status == 401 || status == 403) return SyncOutcome.needsReview;
  if (status >= 500 || status == 0) return SyncOutcome.retry;
  if (status >= 400) return SyncOutcome.needsReview;
  return SyncOutcome.success;
}

/// `true` when the error message is a duplicate-key error from a database
/// driver that reports it as a message instead of a SQLSTATE.
bool looksLikeUniqueViolation(String message) {
  final lower = message.toLowerCase();
  return lower.contains('duplicate key') ||
      lower.contains('unique constraint') ||
      lower.contains('23505');
}

/// Human readable, calm wording for a failed sync. Never shouts.
String syncErrorHint(SyncOutcome outcome) {
  switch (outcome) {
    case SyncOutcome.success:
      return '';
    case SyncOutcome.retry:
      return 'بانتظار الإنترنت، هنتابع تلقائيًا.';
    case SyncOutcome.needsReview:
      return 'هذه العملية محتاجه مراجعة في الإعدادات.';
  }
}

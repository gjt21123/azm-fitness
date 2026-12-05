import 'dart:math';

/// Client-generated idempotency keys.
///
/// Every user write the RPC contracts accept is keyed by a client UUID v4
/// (`client_enrollment_id`, `client_session_id`, `client_set_id`) so a retry
/// replays the same logical write instead of creating a second one
/// (ADR-0004). The key is generated once, persisted with the local state, and
/// never regenerated for a retry.
class ClientIds {
  const ClientIds._();

  static final Random _random = Random.secure();

  /// A random RFC 4122 version 4 UUID in the canonical lower-case form.
  static String newId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// The shape every contracted id must have; used by the fixture guard and
  /// by the persistence layer when it re-reads a stored session.
  static final RegExp canonicalUuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
}

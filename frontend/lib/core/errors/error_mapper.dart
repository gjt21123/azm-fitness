import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'azm_error.dart';

/// Turns transport and PostgREST failures into [AzmFailure].
///
/// The classification order is the one in `contracts/backend/error-codes.v1.md`,
/// "Transport mapping". Anything unrecognised becomes
/// [AzmErrorKind.unknown] instead of being guessed at.
class AzmErrorMapper {
  const AzmErrorMapper();

  AzmFailure map(Object error, [StackTrace? stackTrace]) {
    if (error is AzmFailure) return error;

    // 1. No connectivity or timeout.
    if (_isTransport(error)) {
      return AzmFailure(kind: AzmErrorKind.network, cause: error);
    }

    if (error is PostgrestException) {
      return mapPostgrest(
        code: error.code,
        message: error.message,
        details: error.details,
        hint: error.hint,
      );
    }

    if (error is AuthException) {
      return _mapAuth(error);
    }

    if (error is StorageException) {
      final status = int.tryParse(error.statusCode ?? '');
      if (status == 401 || status == 403) {
        return AzmFailure(
          kind: status == 401
              ? AzmErrorKind.authExpired
              : AzmErrorKind.forbidden,
          httpStatus: status,
          rawMessage: error.message,
          cause: error,
        );
      }
      if (status == 404) {
        return AzmFailure(
          kind: AzmErrorKind.notFound,
          httpStatus: status,
          rawMessage: error.message,
          cause: error,
        );
      }
      if (status != null && status >= 500) {
        return AzmFailure(
          kind: AzmErrorKind.server,
          httpStatus: status,
          rawMessage: error.message,
          cause: error,
        );
      }
      return AzmFailure(
        kind: AzmErrorKind.unknown,
        httpStatus: status,
        rawMessage: error.message,
        cause: error,
      );
    }

    return AzmFailure(
      kind: AzmErrorKind.unknown,
      rawMessage: '$error',
      cause: error,
    );
  }

  /// The PostgREST branch, callable without constructing a Supabase exception.
  ///
  /// [code] is the PostgREST `code` field: an AZM `PTnnn`, a PostgreSQL
  /// SQLSTATE, a `PGRSTnnn` code, or an HTTP status rendered as a string.
  AzmFailure mapPostgrest({
    String? code,
    String? message,
    Object? details,
    String? hint,
    int? httpStatus,
  }) {
    final parsedDetails = parseDetails(details);
    final status = httpStatus ?? int.tryParse(code ?? '');

    // 7. A `PTnnn` SQLSTATE with an AZM code in `message`. Checked before the
    // generic SQLSTATE rules, which all apply only "without an AZM code".
    final azmCode = AzmErrorCode.fromWire(message);
    if (azmCode != null) {
      return AzmFailure(
        kind: azmCode.kind,
        code: azmCode,
        details: parsedDetails,
        sqlState: code ?? azmCode.sqlState,
        httpStatus: status ?? azmCode.httpStatus,
        rawMessage: message,
      );
    }

    // 2. JWT expired or invalid.
    if (code == 'PGRST301' || status == 401) {
      return AzmFailure(
        kind: AzmErrorKind.authExpired,
        details: parsedDetails,
        sqlState: code,
        httpStatus: status ?? 401,
        rawMessage: message,
      );
    }

    // 3. Permission denied.
    if (code == '42501' || status == 403) {
      return AzmFailure(
        kind: AzmErrorKind.forbidden,
        details: parsedDetails,
        sqlState: code,
        httpStatus: status ?? 403,
        rawMessage: message,
      );
    }

    // 4. A single-row read returned no row.
    if (code == 'PGRST116' || status == 404) {
      return AzmFailure(
        kind: AzmErrorKind.notFound,
        details: parsedDetails,
        sqlState: code,
        httpStatus: status ?? 404,
        rawMessage: message,
      );
    }

    // 5. Unique or foreign key violation.
    if (code == '23505' || code == '23503') {
      return AzmFailure(
        kind: AzmErrorKind.conflict,
        details: parsedDetails,
        sqlState: code,
        httpStatus: status,
        rawMessage: message,
      );
    }

    // 6. Data exception or check violation.
    if (code == '23514' ||
        (code != null && code.length == 5 && code.startsWith('22'))) {
      return AzmFailure(
        kind: AzmErrorKind.validation,
        details: parsedDetails,
        sqlState: code,
        httpStatus: status,
        rawMessage: message,
      );
    }

    // 8. Server error. `57014` (statement timeout) arrives as a `500` with
    // the PostgreSQL code; a very large export can hit it (SB3a-F01), and a
    // replay is free, so it is retryable like any other `5xx`.
    if (code == '57014') {
      return AzmFailure(
        kind: AzmErrorKind.server,
        details: parsedDetails,
        sqlState: code,
        httpStatus: httpStatus ?? 500,
        rawMessage: message,
      );
    }
    if (status != null && status >= 500) {
      return AzmFailure(
        kind: AzmErrorKind.server,
        details: parsedDetails,
        sqlState: code,
        httpStatus: status,
        rawMessage: message,
      );
    }

    // An unknown `PTnnn` still carries the contract's status semantics.
    final ptStatus = _statusFromPtSqlState(code);
    if (ptStatus != null) {
      return AzmFailure(
        kind: _kindForStatus(ptStatus),
        details: parsedDetails,
        sqlState: code,
        httpStatus: ptStatus,
        rawMessage: message,
      );
    }

    return AzmFailure(
      kind: AzmErrorKind.unknown,
      details: parsedDetails,
      sqlState: code,
      httpStatus: status,
      rawMessage: message,
    );
  }

  AzmFailure _mapAuth(AuthException error) {
    final status = int.tryParse(error.statusCode ?? '');
    if (status == null || status == 401 || status == 403) {
      return AzmFailure(
        kind: AzmErrorKind.authExpired,
        httpStatus: status,
        rawMessage: error.message,
        cause: error,
      );
    }
    if (status >= 500) {
      return AzmFailure(
        kind: AzmErrorKind.server,
        httpStatus: status,
        rawMessage: error.message,
        cause: error,
      );
    }
    if (status == 422 || status == 400) {
      return AzmFailure(
        kind: AzmErrorKind.validation,
        httpStatus: status,
        rawMessage: error.message,
        cause: error,
      );
    }
    return AzmFailure(
      kind: AzmErrorKind.unknown,
      httpStatus: status,
      rawMessage: error.message,
      cause: error,
    );
  }

  /// `details` is documented as a JSON string holding ids or indexes only.
  static Map<String, Object?> parseDetails(Object? details) {
    if (details == null) return const <String, Object?>{};
    if (details is Map) {
      return details.map((key, value) => MapEntry('$key', value));
    }
    if (details is String && details.isNotEmpty) {
      try {
        final decoded = jsonDecode(details);
        if (decoded is Map) {
          return decoded.map((key, value) => MapEntry('$key', value));
        }
      } on FormatException {
        // A plain sentence, not a payload. Keep it out of the typed details.
        return const <String, Object?>{};
      }
    }
    return const <String, Object?>{};
  }

  static bool _isTransport(Object error) {
    return error is SocketException ||
        error is TimeoutException ||
        error is HttpException ||
        error is HandshakeException ||
        error is ClientException;
  }

  static int? _statusFromPtSqlState(String? code) {
    if (code == null || code.length != 5 || !code.startsWith('PT')) return null;
    return int.tryParse(code.substring(2));
  }

  static AzmErrorKind _kindForStatus(int status) {
    if (status == 401) return AzmErrorKind.authExpired;
    if (status == 403) return AzmErrorKind.forbidden;
    if (status == 404) return AzmErrorKind.notFound;
    if (status == 409) return AzmErrorKind.conflict;
    if (status == 412) return AzmErrorKind.precondition;
    if (status == 413 || status == 422 || status == 429) {
      return AzmErrorKind.validation;
    }
    if (status >= 500) return AzmErrorKind.server;
    return AzmErrorKind.unknown;
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The kinds of failure the app knows how to talk about.
enum FailureKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  validation,
  rateLimited,
  server,
  storage,
  permission,
  hardware,
  cancelled,
  unknown,
}

/// A failure that is safe to show to a person.
///
/// Every layer turns its own exceptions into an [AppFailure] before the
/// failure reaches the interface, so raw exception text, stack traces and
/// server payloads never surface to the user and never reach the logs.
@immutable
class AppFailure implements Exception {
  const AppFailure({
    required this.kind,
    required this.message,
    this.code,
    this.cause,
    this.retryAfter,
  });

  /// Maps an HTTP status code to a failure with a message a person can act on.
  factory AppFailure.fromHttpStatus(int statusCode, {String? serverMessage}) {
    final safeServerMessage = _usableServerMessage(serverMessage);
    switch (statusCode) {
      case 400:
      case 422:
        return AppFailure(
          kind: FailureKind.validation,
          message: safeServerMessage ?? 'That request was not accepted. Check the details and try again.',
          code: 'http_$statusCode',
        );
      case 401:
        return const AppFailure(
          kind: FailureKind.unauthorized,
          message: 'Your session has ended. Please sign in again.',
          code: 'http_401',
        );
      case 403:
        return const AppFailure(
          kind: FailureKind.forbidden,
          message: 'This account is not allowed to do that.',
          code: 'http_403',
        );
      case 404:
        return const AppFailure(
          kind: FailureKind.notFound,
          message: 'That item is no longer available.',
          code: 'http_404',
        );
      case 413:
        return const AppFailure(
          kind: FailureKind.validation,
          message: 'That file is too large to send.',
          code: 'http_413',
        );
      case 429:
        return const AppFailure(
          kind: FailureKind.rateLimited,
          message: 'Too many requests. Wait a moment and try again.',
          code: 'http_429',
        );
      default:
        if (statusCode >= 500) {
          return AppFailure(
            kind: FailureKind.server,
            message: 'Novum is having trouble right now. Try again in a moment.',
            code: 'http_$statusCode',
          );
        }
        return AppFailure(
          kind: FailureKind.unknown,
          message: 'Something went wrong. Try again.',
          code: 'http_$statusCode',
        );
    }
  }

  /// Maps an exception thrown by a platform channel, the file system or the
  /// network stack to a failure the interface can render.
  factory AppFailure.fromException(Object error) {
    if (error is AppFailure) {
      return error;
    }
    if (error is TimeoutException) {
      return AppFailure(
        kind: FailureKind.timeout,
        message: 'That took too long. Check your connection and try again.',
        cause: error,
      );
    }
    if (error is SocketException) {
      return AppFailure(
        kind: FailureKind.network,
        message: 'No connection. Check your network and try again.',
        cause: error,
      );
    }
    if (error is HttpException) {
      return AppFailure(
        kind: FailureKind.network,
        message: 'The connection dropped. Try again.',
        cause: error,
      );
    }
    if (error is FormatException) {
      return AppFailure(
        kind: FailureKind.server,
        message: 'The response could not be read. Try again.',
        cause: error,
      );
    }
    if (error is FileSystemException) {
      return AppFailure(
        kind: FailureKind.storage,
        message: 'The file could not be saved on this device.',
        cause: error,
      );
    }
    if (error is PlatformException) {
      return AppFailure(
        kind: FailureKind.hardware,
        message: 'The device could not complete that. Try again.',
        code: error.code,
        cause: error,
      );
    }
    return AppFailure(
      kind: FailureKind.unknown,
      message: 'Something went wrong. Try again.',
      cause: error,
    );
  }

  final FailureKind kind;

  /// User-facing text. Never contains payloads, identifiers or stack traces.
  final String message;

  /// Short machine code for logs and tests, such as `http_429`.
  final String? code;

  /// The original error, kept for diagnostics only and never rendered.
  final Object? cause;

  final Duration? retryAfter;

  bool get isRetryable =>
      kind == FailureKind.network ||
      kind == FailureKind.timeout ||
      kind == FailureKind.server ||
      kind == FailureKind.rateLimited;

  /// True when the person has to sign in again before anything else works.
  bool get requiresSignIn => kind == FailureKind.unauthorized;

  AppFailure withMessage(String newMessage) => AppFailure(
        kind: kind,
        message: newMessage,
        code: code,
        cause: cause,
        retryAfter: retryAfter,
      );

  @override
  String toString() => 'AppFailure(${kind.name}${code == null ? '' : ', $code'})';

  /// Only short, human, plain-text messages from the server are shown. A long
  /// or structured body is dropped rather than displayed.
  static String? _usableServerMessage(String? raw) {
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 160) {
      return null;
    }
    if (trimmed.startsWith('{') || trimmed.startsWith('[') || trimmed.contains('<')) {
      return null;
    }
    return trimmed;
  }
}

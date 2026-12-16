import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// The only way the app writes a log line.
///
/// Two rules hold everywhere: nothing personal is logged, and nothing is
/// logged in a release build below [LogLevel.warning]. [redact] is applied to
/// every message and every error string, so a token that slips into a message
/// is removed before it leaves the process.
class AppLogger {
  AppLogger({LogLevel? minimumLevel})
      : minimumLevel = minimumLevel ?? (kReleaseMode ? LogLevel.warning : LogLevel.debug);

  static final AppLogger instance = AppLogger();

  final LogLevel minimumLevel;

  static final RegExp _authorization = RegExp(r'(Bearer\s+)[A-Za-z0-9\-._~+/]+=*', caseSensitive: false);
  static final RegExp _jwt = RegExp(r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}');
  static final RegExp _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
  static final RegExp _secretish = RegExp(
    r'\b(sk|pk|rk|api|key|token|secret|password|passwd)[_-]?[A-Za-z0-9]{6,}\b',
    caseSensitive: false,
  );
  static final RegExp _longBase64 = RegExp(r'[A-Za-z0-9+/]{60,}={0,2}');
  static final RegExp _uuidish = RegExp(r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b', caseSensitive: false);

  /// Replaces anything that could identify a person or grant access.
  String redact(String input) {
    var output = input;
    output = output.replaceAllMapped(_authorization, (match) => '${match.group(1)}[redacted]');
    output = output.replaceAll(_jwt, '[redacted-jwt]');
    output = output.replaceAll(_secretish, '[redacted-secret]');
    output = output.replaceAll(_longBase64, '[redacted-blob]');
    output = output.replaceAll(_email, '[redacted-email]');
    output = output.replaceAll(_uuidish, '[redacted-id]');
    return output;
  }

  void debug(String message, {String name = 'app'}) => log(LogLevel.debug, message, name: name);

  void info(String message, {String name = 'app'}) => log(LogLevel.info, message, name: name);

  void warning(String message, {String name = 'app', Object? error}) =>
      log(LogLevel.warning, message, name: name, error: error);

  void error(String message, {String name = 'app', Object? error, StackTrace? stackTrace}) =>
      log(LogLevel.error, message, name: name, error: error, stackTrace: stackTrace);

  void log(
    LogLevel level,
    String message, {
    String name = 'app',
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (level.index < minimumLevel.index) {
      return;
    }
    developer.log(
      redact(message),
      name: 'novum.$name',
      level: _levelValue(level),
      error: error == null ? null : redact(error.toString()),
      stackTrace: level == LogLevel.error ? stackTrace : null,
    );
  }

  static int _levelValue(LogLevel level) {
    switch (level) {
      case LogLevel.debug:
        return 500;
      case LogLevel.info:
        return 800;
      case LogLevel.warning:
        return 900;
      case LogLevel.error:
        return 1000;
    }
  }
}

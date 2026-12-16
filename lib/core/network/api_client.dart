import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../errors/app_failure.dart';
import '../logging/app_logger.dart';
import '../security/token_manager.dart';
import 'retry_policy.dart';
import 'sse.dart';

/// The single door between the app and the Novum backend.
///
/// It attaches the session token, applies a timeout to every call, retries the
/// safe ones with backoff, refreshes an expired session once, maps every error
/// to an [AppFailure] and logs only redacted metadata. No screen talks to the
/// network directly.
class ApiClient {
  ApiClient({
    required AppConfig config,
    required http.Client client,
    required TokenManager tokenManager,
    RetryPolicy? retryPolicy,
    AppLogger? logger,
    Random? random,
  })  : _config = config,
        _client = client,
        _tokenManager = tokenManager,
        _retryPolicy = retryPolicy ?? RetryPolicy(maxAttempts: config.maxAttempts),
        _logger = logger ?? AppLogger.instance,
        _random = random ?? Random();

  final AppConfig _config;
  final http.Client _client;
  final TokenManager _tokenManager;
  final RetryPolicy _retryPolicy;
  final AppLogger _logger;
  final Random _random;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
    bool retry = true,
  }) {
    final uri = _config.endpoint(path).replace(queryParameters: query);
    return _run(
      () async => http.Request('GET', uri),
      authenticated: authenticated,
      retry: retry,
    );
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? body,
    bool authenticated = true,
    bool retry = false,
  }) {
    final uri = _config.endpoint(path);
    final encoded = body == null ? null : jsonEncode(body);
    return _run(
      () async => http.Request('POST', uri)
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..body = encoded ?? '',
      authenticated: authenticated,
      retry: retry,
    );
  }

  Future<Map<String, dynamic>> deleteJson(String path, {bool authenticated = true}) {
    final uri = _config.endpoint(path);
    return _run(
      () async => http.Request('DELETE', uri),
      authenticated: authenticated,
      retry: false,
    );
  }

  /// Uploads bytes as a multipart form. Used for audio, which is sent once and
  /// never retried automatically: a retry would bill a second transcription.
  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required String field,
    required List<int> bytes,
    required String fileName,
    Map<String, String> fields = const <String, String>{},
    bool authenticated = true,
  }) {
    final uri = _config.endpoint(path);
    return _run(
      () async {
        final request = http.MultipartRequest('POST', uri)
          ..fields.addAll(fields)
          ..files.add(http.MultipartFile.fromBytes(
            field,
            bytes,
            filename: fileName,
          ));
        return request;
      },
      authenticated: authenticated,
      retry: false,
    );
  }

  /// Opens a server-sent event stream. Errors after the stream has started are
  /// delivered as a single `error` event so the caller has one place to handle
  /// them, and an idle stream times out instead of hanging forever.
  Stream<SseEvent> postSse(String path, {Object? body, bool authenticated = true}) async* {
    final uri = _config.endpoint(path);
    final request = http.Request('POST', uri)
      ..headers['Content-Type'] = 'application/json; charset=utf-8'
      ..headers['Accept'] = 'text/event-stream'
      ..body = body == null ? '' : jsonEncode(body);

    if (authenticated) {
      final token = await _tokenManager.accessToken();
      if (token == null) {
        throw const AppFailure(
          kind: FailureKind.unauthorized,
          message: 'Please sign in to use the assistant.',
        );
      }
      request.headers['Authorization'] = 'Bearer $token';
    }

    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(_config.requestTimeout);
    } on TimeoutException catch (error) {
      throw AppFailure.fromException(error);
    } on SocketException catch (error) {
      throw AppFailure.fromException(error);
    } on http.ClientException catch (error) {
      throw AppFailure(
        kind: FailureKind.network,
        message: 'The connection dropped. Try again.',
        cause: error,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final bodyText = await response.stream.bytesToString().timeout(_config.requestTimeout);
      throw AppFailure.fromHttpStatus(response.statusCode, serverMessage: bodyText);
    }

    _logger.info('Stream opened: $path (${response.statusCode})', name: 'net');
    yield* decodeSse(response.stream).timeout(
      _config.streamIdleTimeout,
      onTimeout: (sink) {
        sink.addError(const AppFailure(
          kind: FailureKind.timeout,
          message: 'The assistant stopped responding. Try again.',
        ));
        sink.close();
      },
    );
  }

  void close() => _client.close();

  Future<Map<String, dynamic>> _run(
    Future<http.BaseRequest> Function() buildRequest, {
    required bool authenticated,
    required bool retry,
  }) async {
    var attempt = 0;
    var refreshed = false;
    while (true) {
      attempt++;
      final request = await buildRequest();
      if (authenticated) {
        final token = await _tokenManager.accessToken();
        if (token == null) {
          throw const AppFailure(
            kind: FailureKind.unauthorized,
            message: 'Please sign in again.',
          );
        }
        request.headers['Authorization'] = 'Bearer $token';
      }
      try {
        final response = await _perform(request);
        if (response.statusCode == 401 && authenticated && !refreshed) {
          refreshed = true;
          final tokens = await _tokenManager.refreshNow();
          if (tokens == null) {
            throw const AppFailure(
              kind: FailureKind.unauthorized,
              message: 'Your session has ended. Please sign in again.',
            );
          }
          attempt--;
          continue;
        }
        return _decode(response, request.url.path);
      } on AppFailure catch (failure) {
        if (!retry || !_retryPolicy.shouldRetry(failure, attempt)) {
          rethrow;
        }
        final wait = _retryPolicy.delayForAttempt(attempt, random: _random);
        _logger.warning(
          'Retrying ${request.method} ${request.url.path} after ${failure.kind.name} (attempt $attempt)',
          name: 'net',
        );
        await Future<void>.delayed(wait);
      }
    }
  }

  Future<http.Response> _perform(http.BaseRequest request) async {
    try {
      final streamed = await _client.send(request).timeout(_config.requestTimeout);
      return await http.Response.fromStream(streamed).timeout(_config.requestTimeout);
    } on TimeoutException catch (error) {
      throw AppFailure.fromException(error);
    } on SocketException catch (error) {
      throw AppFailure.fromException(error);
    } on http.ClientException catch (error) {
      throw AppFailure(
        kind: FailureKind.network,
        message: 'The connection dropped. Try again.',
        cause: error,
      );
    }
  }

  Map<String, dynamic> _decode(http.Response response, String path) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _logger.warning('Request failed: $path (${response.statusCode})', name: 'net');
      throw AppFailure.fromHttpStatus(response.statusCode, serverMessage: response.body);
    }
    if (response.body.isEmpty) {
      return const <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      throw const FormatException('Expected a JSON object.');
    } on FormatException catch (error) {
      throw AppFailure.fromException(error);
    }
  }
}

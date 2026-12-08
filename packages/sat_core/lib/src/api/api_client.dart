import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'gen/sat_api.dart';

/// An error the API reported on purpose (RFC 9457 "problem details").
///
/// [title] and [detail] are written by us for people and may be shown for
/// 4xx answers. [code] is stable and machine-readable, e.g.
/// `order.out_of_stock`.
class ApiException implements Exception {
  const ApiException({
    required this.status,
    required this.code,
    required this.title,
    this.detail,
    this.requestId,
    this.extra = const {},
  });

  final int status;
  final String code;
  final String title;
  final String? detail;
  final String? requestId;

  /// Anything else the API sent along, e.g. `item_id` for an out-of-stock item.
  final Map<String, Object?> extra;

  /// Reads the API's answer out of a failed request. Null when the failure is
  /// not an answer from the server at all (no connection, timeout).
  static ApiException? from(DioException e) {
    final response = e.response;
    if (response == null) return null;
    final status = response.statusCode ?? 0;
    Object? body = response.data;
    if (body is String) {
      try {
        body = jsonDecode(body);
      } catch (_) {
        body = null; // a proxy's HTML error page, for example
      }
    }
    final map =
        body is Map ? body.cast<String, Object?>() : const <String, Object?>{};
    String? text(String key) {
      final v = map[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    const known = {'type', 'title', 'status', 'code', 'detail', 'request_id'};
    return ApiException(
      status: status,
      code: text('code') ?? 'http.$status',
      title: text('title') ?? 'Something went wrong',
      detail: text('detail'),
      requestId: text('request_id'),
      extra: {
        for (final entry in map.entries)
          if (!known.contains(entry.key)) entry.key: entry.value,
      },
    );
  }

  @override
  String toString() =>
      'ApiException(status=$status code=$code title=$title detail=$detail request=$requestId)';
}

/// The current login token, or null when signed out.
typedef TokenSource = Future<String?> Function();

/// Builds the HTTP client every API call goes through: base address,
/// timeouts and the login token on each request.
Dio buildDio({
  required String baseUrl,
  required TokenSource token,
  HttpClientAdapter? adapter,
}) {
  final dio = Dio(BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 10),
    sendTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 20),
  ));
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final String? value;
      try {
        value = await token();
      } catch (_) {
        // Could not refresh the login (offline, say). Public calls still work;
        // private ones get the API's own "not signed in".
        return handler.next(options);
      }
      if (value != null) options.headers['Authorization'] = 'Bearer $value';
      handler.next(options);
    },
    // The generated client accepts one success status per call (the lowest
    // the API declares) and treats any other as a failure. Placing an order
    // has two: 201 for a new order, 200 when a retry finds the one already
    // made. Both carry the same body, so any 2xx is passed on as success.
    onError: (e, handler) {
      final response = e.response;
      final status = response?.statusCode ?? 0;
      if (e.type == DioExceptionType.badResponse &&
          response != null &&
          status >= 200 &&
          status < 300) {
        return handler.resolve(response);
      }
      handler.next(e);
    },
  ));
  return dio;
}

SatApi? _api;

/// The API. Set once at startup by `AppConfig.init`, or by a test.
SatApi get api =>
    _api ?? (throw StateError('The API is not set up. Call AppConfig.init().'));

void installApi(Dio dio) => _api = SatApi(dio);

@visibleForTesting
void resetApiForTest() => _api = null;

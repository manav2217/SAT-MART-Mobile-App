/// Helpers for tests: an API that answers from a script instead of a server.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'src/api/api_client.dart';
import 'src/config.dart';

/// One request the code under test made.
class SentRequest {
  SentRequest(this.method, this.uri, this.headers, this.body);
  final String method;
  final Uri uri;
  final Map<String, dynamic> headers;

  /// The decoded JSON body, or null when there was none.
  final Object? body;

  String get path => uri.path;
  @override
  String toString() => '$method $uri';
}

/// What the fake server answers: a status and a JSON body.
class Answer {
  const Answer(this.status, [this.body]);
  final int status;
  final Object? body;

  /// An error the way the API words them.
  factory Answer.problem(int status, String code, String title,
          {String? detail, Map<String, Object?> extra = const {}}) =>
      Answer(status, {
        'type': 'about:blank',
        'title': title,
        'status': status,
        'code': code,
        'request_id': 'req-test',
        if (detail != null) 'detail': detail,
        ...extra,
      });
}

/// Stands in for the network. [handler] sees each request and returns the
/// answer, or throws to play a dead connection.
class FakeServer implements HttpClientAdapter {
  FakeServer(this.handler);

  Answer Function(SentRequest request) handler;
  final List<SentRequest> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = <int>[];
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
      }
      if (bytes.isNotEmpty) body = jsonDecode(utf8.decode(bytes));
    }
    final request =
        SentRequest(options.method, options.uri, options.headers, body);
    requests.add(request);
    final answer = handler(request);
    final problem = answer.status >= 400;
    return ResponseBody.fromString(
      answer.body == null ? '' : jsonEncode(answer.body),
      answer.status,
      headers: {
        Headers.contentTypeHeader: [
          problem ? 'application/problem+json' : 'application/json'
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// A dead connection, as dio reports it.
DioException noConnection(RequestOptions options) => DioException(
    requestOptions: options, type: DioExceptionType.connectionError);

/// Points the app's API at [server] for the rest of the test.
void useFakeServer(FakeServer server, {String? token = 'token-1'}) {
  AppConfig.storeIdForTest = 'store-test';
  installApi(buildDio(
    baseUrl: 'https://api.test',
    token: () async => token,
    adapter: server,
  ));
}

/// For a [FakeServer] handler: `throw connectionLost();` plays a request that
/// never got an answer.
DioException connectionLost() => noConnection(RequestOptions(path: '/'));

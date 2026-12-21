import 'dart:convert';

import 'package:crest_ui/config/constants.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('ApiClient.uri', () {
    test('joins the base URL and path', () {
      expect(ApiClient.uri('/api/status').toString(), '${AppConstants.baseUrl}/api/status');
      expect(ApiClient.uri('api/status').toString(), '${AppConstants.baseUrl}/api/status');
    });

    test('drops null values and encodes the rest', () {
      final uri = ApiClient.uri('/api/logs', {
        'sensor_id': 'PH 1&x=#2',
        'limit': 50,
        'active_only': true,
        'severity': null,
      });
      expect(uri.queryParameters, {'sensor_id': 'PH 1&x=#2', 'limit': '50', 'active_only': 'true'});
      expect(uri.toString(), isNot(contains('PH 1&x=#2')));
      expect(uri.toString(), isNot(contains('severity')));
    });

    test('has no trailing "?" when every value is null', () {
      expect(ApiClient.uri('/api/logs', {'sensor_id': null}).hasQuery, isFalse);
    });
  });

  group('AppConstants.wsUri', () {
    test('derives the WebSocket URL from the base URL', () {
      final uri = AppConstants.wsUri();
      expect(uri.scheme, 'ws');
      expect(uri.path, '/ws');
      expect(uri.host, Uri.parse(AppConstants.baseUrl).host);
      expect(uri.hasQuery, isFalse);
    });

    test('carries the token as an encoded query parameter', () {
      final uri = AppConstants.wsUri(token: 'a.b+c/d=');
      expect(uri.queryParameters['token'], 'a.b+c/d=');
    });
  });

  group('error messages', () {
    test('uses a string detail', () {
      expect(ApiClient.errorMessage({'detail': 'Reading not stable'}, 409), 'Reading not stable');
    });

    test('flattens FastAPI validation errors', () {
      final body = {
        'detail': [
          {'loc': ['body', 'email'], 'msg': 'value is not a valid email address'},
          {'loc': ['body'], 'msg': 'field required'},
        ],
      };
      expect(
        ApiClient.errorMessage(body, 422),
        'email: value is not a valid email address; field required',
      );
    });

    test('falls back to a readable message per status', () {
      expect(ApiClient.errorMessage(null, 403), contains('permission'));
      expect(ApiClient.errorMessage(null, 500), contains('500'));
    });

    test('decodeBody never throws', () {
      expect(ApiClient.decodeBody(''), isNull);
      expect(ApiClient.decodeBody('<html>Bad Gateway</html>'), isNull);
      expect(ApiClient.decodeBody('{"a":1}'), {'a': 1});
    });
  });

  group('requests', () {
    tearDown(() {
      ApiClient.authToken = null;
      ApiClient.httpClient = http.Client();
    });

    test('refuses an authenticated call without a token', () async {
      ApiClient.httpClient = MockClient((_) async => fail('must not be sent'));
      await expectLater(
        ApiClient.get('/api/sensors'),
        throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'isUnauthorized', isTrue)),
      );
    });

    test('sends the bearer token and decodes JSON', () async {
      ApiClient.authToken = 'tok';
      late http.Request seen;
      ApiClient.httpClient = MockClient((request) async {
        seen = request;
        return http.Response(jsonEncode({'sensors': []}), 200);
      });

      final data = await ApiClient.getMap('/api/sensors', query: {'limit': 4});
      expect(data, {'sensors': []});
      expect(seen.headers['Authorization'], 'Bearer tok');
      expect(seen.url.queryParameters['limit'], '4');
    });

    test('turns an error response into an ApiException with the backend detail', () async {
      ApiClient.httpClient =
          MockClient((_) async => http.Response('{"detail":"Incorrect username or password"}', 401));

      await expectLater(
        ApiClient.post('/api/auth/login', auth: false, body: {'username': 'a', 'password': 'b'}),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.userMessage, 'userMessage', 'Incorrect username or password')),
      );
    });

    test('a non-JSON error body does not throw a FormatException', () async {
      ApiClient.authToken = 'tok';
      ApiClient.httpClient = MockClient((_) async => http.Response('Internal Server Error', 500));

      await expectLater(
        ApiClient.get('/api/sensors'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500)),
      );
    });

    test('a connection failure becomes a network ApiException', () async {
      ApiClient.authToken = 'tok';
      ApiClient.httpClient = MockClient((_) async => throw http.ClientException('refused'));

      await expectLater(
        ApiClient.get('/api/sensors'),
        throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', isTrue)),
      );
    });

    test('a slow backend becomes a timeout ApiException', () async {
      ApiClient.authToken = 'tok';
      ApiClient.httpClient = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response('{}', 200);
      });

      await expectLater(
        ApiClient.get('/api/sensors', timeout: const Duration(milliseconds: 20)),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', ApiException.timeout)),
      );
    });
  });
}

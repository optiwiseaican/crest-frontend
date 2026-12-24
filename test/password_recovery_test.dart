import 'dart:convert';

import 'package:crest_ui/screens/login_screen/login_screen.dart';
import 'package:crest_ui/services/api_client.dart';
import 'package:crest_ui/utils/kiosk_keyboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<http.Request> sent;
  late bool available;
  late http.Client instrument;
  http.Response Function()? onComplete;

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  setUp(() {
    sent = [];
    available = true;
    onComplete = null;
    ApiClient.httpClient = instrument = MockClient((request) async {
      sent.add(request);
      switch (request.url.path) {
        case '/api/auth/setup-status':
          return json({'setup_required': false, 'password_rules': ''});
        case '/api/auth/recovery/status':
          return json({
            'available': available,
            'instrument_id': 'CREST-AB12-CD34-EF567890',
            'password_rules': 'Password must have at least 8 characters.',
          });
        case '/api/auth/recovery/request':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['email'] != 'ada@lab.example') {
            return json({'detail': 'This is not the e-mail address of an active administrator.'}, 400);
          }
          return json({
            'request_code': body['replace'] == true ? 'NEWC-9999' : '7KM4-P9TX',
            'email': 'ada@lab.example',
            'instrument_id': 'CREST-AB12-CD34-EF567890',
            'expires_in_seconds': 3600,
            'attempts_left': 3,
            'resumed': false,
          });
        case '/api/auth/recovery/complete':
          return onComplete?.call() ??
              json({'message': 'Password changed. Log in with your new password.', 'username': 'ada'});
        case '/api/auth/recovery/cancel':
          return json({'message': 'Recovery request cancelled'});
      }
      return json({'detail': 'unexpected'}, 404);
    });
  });

  Finder field(String hint) =>
      find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Writes to the field's controller, as the on-screen keyboard does.
  Future<void> type(WidgetTester tester, String hint, String text) async {
    tester.widget<TextField>(field(hint)).controller!.text = text;
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, [Size size = const Size(1024, 600), bool appKeyboard = false]) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: !appKeyboard
          ? OnscreenKeyboard.builder()
          : OnscreenKeyboard.builder(
              layout: const MobileKeyboardLayout(),
              width: (context) => KioskKeyboard.width(MediaQuery.sizeOf(context).width),
              aspectRatio: KioskKeyboard.aspectRatio,
              showControlBar: false,
              theme: const OnscreenKeyboardThemeData(margin: EdgeInsets.all(KioskKeyboard.margin)),
            ),
      home: const LoginScreen(),
    ));
    await tester.pumpAndSettle();
    await tap(tester, 'Forgot password?');
  }

  Future<void> getCode(WidgetTester tester) async {
    await type(tester, 'Administrator e-mail', 'ada@lab.example');
    await tap(tester, 'Get Request Code');
  }

  Future<void> fill(WidgetTester tester, {String confirm = 'N3w!Passw0rd'}) async {
    await type(tester, 'Response Code', '2trd zavg zabw zgy3');
    await type(tester, 'New password', 'N3w!Passw0rd');
    await type(tester, 'Confirm new password', confirm);
    await tap(tester, 'Set new password');
  }

  List<http.Request> calls(String name) =>
      sent.where((r) => r.url.path == '/api/auth/recovery/$name').toList();

  for (final size in const [Size(800, 480), Size(1024, 600), Size(700, 380)]) {
    testWidgets('an administrator recovers the password at ${size.width}x${size.height}',
        (tester) async {
      await open(tester, size);
      expect(find.textContaining('Not an administrator?'), findsOneWidget);
      await getCode(tester);
      for (final text in ['7KM4-P9TX', 'CREST-AB12-CD34-EF567890', 'ada@lab.example']) {
        expect(find.text(text), findsWidgets);
      }
      await fill(tester);
      final request = calls('complete').single;
      expect(request.headers.containsKey('authorization'), isFalse);
      expect(jsonDecode(request.body), {
        'request_code': '7KM4-P9TX',
        'response_code': '2trd zavg zabw zgy3',
        'new_password': 'N3w!Passw0rd',
      });
      // Back on the login form, with the user name filled in.
      expect(find.text('Password changed. Log in with your new password.'), findsOneWidget);
      expect(find.text('Login'), findsOneWidget);
      expect(find.text('ada'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mistakes are caught before anything is sent', (tester) async {
    await open(tester);
    await tap(tester, 'Get Request Code');
    expect(find.text('Enter an email address.'), findsOneWidget);
    expect(calls('request'), isEmpty);

    await type(tester, 'Administrator e-mail', 'tech@lab.example');
    await tap(tester, 'Get Request Code');
    expect(find.textContaining('not the e-mail address of an active administrator'), findsOneWidget);

    await getCode(tester);
    await fill(tester, confirm: 'different');
    expect(find.text('The two passwords do not match.'), findsOneWidget);
    expect(calls('complete'), isEmpty);
  });

  testWidgets('a wrong code keeps the form; a locked request starts over', (tester) async {
    await open(tester);
    await getCode(tester);
    onComplete = () => json({'detail': 'Wrong Response Code. 2 tries left.'}, 400);
    await fill(tester);
    expect(find.text('Wrong Response Code. 2 tries left.'), findsOneWidget);
    expect(find.text('7KM4-P9TX'), findsOneWidget);

    onComplete = () => json({'detail': 'This request is now locked.'}, 410);
    await tap(tester, 'Set new password');
    expect(find.text('This request is now locked.'), findsOneWidget);
    expect(find.text('7KM4-P9TX'), findsNothing);
    expect(find.text('Get Request Code'), findsOneWidget);
  });

  testWidgets('back keeps the request; new code and cancel are explicit', (tester) async {
    await open(tester);
    await getCode(tester);
    await tap(tester, 'Back to login');
    expect(find.text('Login'), findsOneWidget);
    expect(calls('cancel'), isEmpty);

    await tap(tester, 'Forgot password?');
    await getCode(tester);
    await tap(tester, 'New Request Code');
    expect(find.text('NEWC-9999'), findsOneWidget);
    await tap(tester, 'Cancel request');
    expect(jsonDecode(calls('cancel').single.body), {'request_code': 'NEWC-9999'});
    expect(find.text('Login'), findsOneWidget);
  });

  for (final size in const [Size(800, 480), Size(1024, 600), Size(700, 380)]) {
    testWidgets('typing keeps each field above the keyboard at ${size.width}x${size.height}',
        (tester) async {
      await open(tester, size, true);
      final limit = size.height - KioskKeyboard.coveredHeight(size.width);

      Future<void> check(String hint) async {
        await tester.ensureVisible(field(hint));
        await tester.pumpAndSettle();
        await tester.tap(field(hint));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('a').first).top, greaterThanOrEqualTo(limit - 30),
            reason: 'the keyboard is where the app expects it');
        final box = tester.getRect(field(hint));
        expect(box.top, greaterThanOrEqualTo(0), reason: hint);
        expect(box.top + 48, lessThanOrEqualTo(limit), reason: hint);
      }

      await check('Administrator e-mail');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await getCode(tester);
      for (final hint in ['Response Code', 'New password', 'Confirm new password']) {
        await check(hint);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without a recovery secret only the instructions are shown', (tester) async {
    available = false;
    await open(tester);
    expect(find.textContaining('not set up on this instrument'), findsOneWidget);
    expect(find.text('Get Request Code'), findsNothing);
  });

  testWidgets('an unreachable instrument service can be retried', (tester) async {
    ApiClient.httpClient = MockClient((_) async => throw http.ClientException('refused'));
    await open(tester);
    expect(find.text('Try again'), findsOneWidget);
    ApiClient.httpClient = instrument;
    await tap(tester, 'Try again');
    expect(find.text('Get Request Code'), findsOneWidget);
  });
}

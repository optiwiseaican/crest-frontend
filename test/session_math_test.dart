import 'package:crest_ui/utils/session_manager.dart';
import 'package:crest_ui/widgets/change_password_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 20, 12, 0, 0);

  group('SessionMath.remainingSeconds', () {
    test('is derived from the expiry time', () {
      expect(SessionMath.remainingSeconds(now.add(const Duration(seconds: 90)), now), 90);
      expect(SessionMath.remainingSeconds(now.add(const Duration(milliseconds: 1500)), now), 2);
    });

    test('never goes negative', () {
      expect(SessionMath.remainingSeconds(now, now), 0);
      expect(SessionMath.remainingSeconds(now.subtract(const Duration(hours: 1)), now), 0);
    });
  });

  group('SessionMath.warningThreshold', () {
    test('is 30 s for normal sessions', () {
      expect(SessionMath.warningThreshold(3600), 30);
      expect(SessionMath.warningThreshold(300), 30);
    });

    test('is 20% for short sessions, at least 5 s', () {
      expect(SessionMath.warningThreshold(60), 12);
      expect(SessionMath.warningThreshold(30), 6);
      expect(SessionMath.warningThreshold(10), 5);
      expect(SessionMath.warningThreshold(3), 3);
      expect(SessionMath.warningThreshold(0), 0);
    });
  });

  test('activity refreshes only in the second half of the session', () {
    expect(SessionMath.shouldRefreshOnActivity(3000, 3600), isFalse);
    expect(SessionMath.shouldRefreshOnActivity(1800, 3600), isFalse);
    expect(SessionMath.shouldRefreshOnActivity(1799, 3600), isTrue);
    expect(SessionMath.shouldRefreshOnActivity(0, 3600), isFalse);
  });

  test('format shows hours only when needed', () {
    expect(SessionMath.format(0), '00:00');
    expect(SessionMath.format(75), '01:15');
    expect(SessionMath.format(3599), '59:59');
    expect(SessionMath.format(4512), '01:15:12');
    expect(SessionMath.format(-5), '00:00');
  });

  group('SessionManager', () {
    tearDown(() {
      SessionManager().stopSession();
      SessionManager.clock = DateTime.now;
    });

    test('counts down from the expiry timestamp without drift', () {
      var current = now;
      SessionManager.clock = () => current;
      final manager = SessionManager();

      manager.startSession(
        sessionTimeout: 600,
        expiresAt: now.add(const Duration(seconds: 600)).toIso8601String(),
      );
      expect(manager.remainingSeconds, 600);

      current = now.add(const Duration(seconds: 125));
      expect(manager.remainingSeconds, 475);
      expect(manager.getFormattedRemainingTime(), '07:55');
      expect(manager.loginElapsed.inSeconds, 125);

      // A refresh extends the session but keeps the login time.
      manager.startSession(
        sessionTimeout: 600,
        expiresAt: current.add(const Duration(seconds: 600)).toIso8601String(),
        isRefresh: true,
      );
      expect(manager.remainingSeconds, 600);
      expect(manager.loginElapsed.inSeconds, 125);
    });

    test('an unreadable expiry falls back to the timeout', () {
      SessionManager.clock = () => now;
      final manager = SessionManager()..startSession(sessionTimeout: 120, expiresAt: '');
      expect(manager.remainingSeconds, 120);
      expect(manager.warningThreshold, 24);
    });

    test('stopSession clears everything', () {
      SessionManager.clock = () => now;
      final manager = SessionManager()..startSession(sessionTimeout: 120, expiresAt: '');
      manager.stopSession();
      expect(manager.isActive, isFalse);
      expect(manager.remainingSeconds, 0);
      expect(manager.loginAt, isNull);
    });
  });

  group('ChangePasswordDialog.validate', () {
    String? check(String current, String next, String confirm) =>
        ChangePasswordDialog.validate(current: current, next: next, confirm: confirm);

    test('accepts a valid change', () {
      expect(check('oldpass1', 'newpass12', 'newpass12'), isNull);
    });

    test('rejects short, unchanged and mismatched passwords', () {
      expect(check('', 'newpass12', 'newpass12'), contains('current'));
      expect(check('oldpass1', 'short', 'short'), contains('8'));
      expect(check('samepass1', 'samepass1', 'samepass1'), contains('different'));
      expect(check('oldpass1', 'newpass12', 'newpass13'), contains('match'));
    });
  });
}

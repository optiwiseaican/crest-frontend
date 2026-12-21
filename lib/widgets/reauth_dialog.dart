import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../config/app_theme.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import 'app_feedback.dart';

/// Raised by [Reauth.run] when the user closed the password dialog instead of
/// confirming. Callers usually stay silent for it:
///
/// ```dart
/// } on ApiException catch (e) {
///   if (e is! ReauthCancelled) AppSnack.error(context, e.userMessage);
/// }
/// ```
class ReauthCancelled extends ApiException {
  const ReauthCancelled() : super(403, 'Password confirmation was cancelled.');
}

/// Password confirmation before a sensitive action.
///
/// Some endpoints answer 403 with `X-Reason: REAUTHENTICATION_REQUIRED` until
/// the user confirmed their password (valid for 5 minutes on the backend).
class Reauth {
  const Reauth._();

  /// Runs [call]. When the backend asks for a password confirmation, shows
  /// the password dialog and then runs [call] once more.
  ///
  /// Throws what [call] throws, or [ReauthCancelled] when the dialog was
  /// cancelled.
  static Future<T> run<T>(BuildContext context, Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (!e.needsReauthentication || !context.mounted) rethrow;
    }
    final confirmed = await ReauthDialog.show(context);
    if (!confirmed) throw const ReauthCancelled();
    return call();
  }
}

/// Asks for the logged-in user's password and confirms it with the backend.
/// A wrong password is shown in the dialog and can be retried.
class ReauthDialog extends StatefulWidget {
  const ReauthDialog({super.key});

  /// True when the password was confirmed, false when the user cancelled.
  static Future<bool> show(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ReauthDialog(),
    );
    return confirmed ?? false;
  }

  @override
  State<ReauthDialog> createState() => _ReauthDialogState();
}

class _ReauthDialogState extends State<ReauthDialog> {
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final password = _password.text;
    if (password.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.reauthenticate(password);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      // The session ended (401): the app is already going to the login page.
      if (e.isUnauthorized) {
        Navigator.of(context).pop(false);
        return;
      }
      _password.clear();
      setState(() {
        _busy = false;
        _error = e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = AuthService.currentUser?['username']?.toString();
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        // Upper part of the screen, so the on-screen keyboard has room.
        alignment: const Alignment(0, -0.7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Confirm Your Password',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  username == null || username.isEmpty
                      ? 'Enter your password to continue with this action.'
                      : 'Enter the password of $username to continue with this action.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                ),
                const SizedBox(height: 16),
                OnscreenKeyboardTextField(
                  controller: _password,
                  obscureText: _obscure,
                  enabled: !_busy,
                  onSubmitted: (_) => _submit(),
                  style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                  decoration: appInputDecoration(
                    'Password',
                    icon: Icons.lock_outline_rounded,
                    errorText: _error,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        size: 18,
                      ),
                      tooltip: _obscure ? 'Show' : 'Hide',
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _busy ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Confirm'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

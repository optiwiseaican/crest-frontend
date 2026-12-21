import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../utils/validators.dart';

/// Look of the inputs on the login card.
InputDecoration loginInputDecoration({
  required String hint,
  required IconData icon,
  String? errorText,
  String? helperText,
  Widget? suffixIcon,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    prefixIcon: Icon(icon, color: AppColors.loginAccent, size: 20),
    suffixIcon: suffixIcon,
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF8B94A8), fontSize: 14),
    errorText: errorText,
    errorMaxLines: 2,
    helperText: helperText,
    helperMaxLines: 4,
    filled: true,
    fillColor: Colors.white,
    border: border(const Color(0xFFC3CAD8)),
    enabledBorder: border(const Color(0xFFC3CAD8)),
    focusedBorder: border(AppColors.loginAccent, 1.5),
    errorBorder: border(AppColors.error),
    focusedErrorBorder: border(AppColors.error, 1.5),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    isDense: true,
  );
}

/// Checks of the first-run form (unit tested). The backend applies the
/// password rules itself and explains a refusal.
class FirstRunSetupValidation {
  const FirstRunSetupValidation._();

  static const int minUsernameLength = 3;
  static const int maxUsernameLength = 50;
  static const int maxFullNameLength = 100;

  static String? username(String value) {
    final text = value.trim();
    if (text.length < minUsernameLength) {
      return 'Enter a user name of at least $minUsernameLength characters.';
    }
    if (text.length > maxUsernameLength) return 'Use at most $maxUsernameLength characters.';
    return null;
  }

  static String? fullName(String value) {
    final text = value.trim();
    if (text.isEmpty) return 'Enter the full name.';
    if (text.length > maxFullNameLength) return 'Use at most $maxFullNameLength characters.';
    return null;
  }

  static String? password(String value) => value.isEmpty ? 'Enter a password.' : null;
}

/// "Create administrator account": shown on the login card while the
/// instrument has no accounts at all (`GET /api/auth/setup-status`).
class FirstRunSetupForm extends StatefulWidget {
  /// The sentence describing the password rules; may be empty.
  final String passwordRules;

  /// Called with the new user name and the backend's message.
  final void Function(String username, String message) onCreated;

  /// Called when the backend says the system is already set up (409).
  final void Function(String message) onAlreadySetUp;

  const FirstRunSetupForm({
    super.key,
    required this.passwordRules,
    required this.onCreated,
    required this.onAlreadySetUp,
  });

  @override
  State<FirstRunSetupForm> createState() => _FirstRunSetupFormState();
}

class _FirstRunSetupFormState extends State<FirstRunSetupForm> {
  final _username = TextEditingController();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  final Map<String, String?> _errors = {};
  bool _obscure = true;
  bool _saving = false;
  String? _submitError;

  @override
  void dispose() {
    for (final c in [_username, _fullName, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final errors = <String, String?>{
      'username': FirstRunSetupValidation.username(_username.text),
      'full_name': FirstRunSetupValidation.fullName(_fullName.text),
      'email': Validators.email(_email.text),
      'password': FirstRunSetupValidation.password(_password.text),
      'confirm': Validators.passwordConfirmation(_password.text, _confirm.text),
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _submitError = null;
    });
    if (errors.values.any((e) => e != null)) return;

    setState(() => _saving = true);
    try {
      final answer = await AuthService.createFirstAdministrator(
        username: _username.text,
        fullName: _fullName.text,
        email: _email.text,
        password: _password.text,
      );
      if (!mounted) return;
      widget.onCreated(
        answer['username']?.toString() ?? _username.text.trim(),
        answer['message']?.toString() ?? 'Administrator account created. You can now log in.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isConflict) {
        widget.onAlreadySetUp(e.userMessage);
        return;
      }
      setState(() {
        _saving = false;
        _submitError = e.userMessage;
      });
    }
  }

  Widget _field(
    TextEditingController controller,
    String key,
    String hint,
    IconData icon, {
    bool secret = false,
    String? helper,
    Widget? suffixIcon,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OnscreenKeyboardTextField(
          controller: controller,
          enabled: !_saving,
          obscureText: secret && _obscure,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(color: AppColors.textDark, fontSize: 14),
          decoration: loginInputDecoration(
            hint: hint,
            icon: icon,
            errorText: _errors[key],
            helperText: helper,
            suffixIcon: suffixIcon,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final rules = widget.passwordRules.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Create administrator account',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textDark),
        ),
        const SizedBox(height: 4),
        const Text(
          'This instrument has no accounts yet. The first account is the administrator, '
          'who creates all other users.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        _field(_username, 'username', 'User name', Icons.person_outline_rounded),
        _field(_fullName, 'full_name', 'Full name', Icons.badge_outlined),
        _field(_email, 'email', 'E-mail', Icons.alternate_email_rounded),
        _field(
          _password,
          'password',
          'Password',
          Icons.lock_outline_rounded,
          secret: true,
          helper: rules.isEmpty ? null : rules,
          suffixIcon: IconButton(
            tooltip: _obscure ? 'Show password' : 'Hide password',
            icon: Icon(
              _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              color: AppColors.textMedium,
              size: 18,
            ),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
        _field(_confirm, 'confirm', 'Confirm password', Icons.lock_outline_rounded, secret: true),
        if (_submitError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _submitError!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
          ),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _saving ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.loginAccent,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppColors.loginAccent.withValues(alpha: 0.6),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text(
                    'Create account',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
          ),
        ),
      ],
    );
  }
}

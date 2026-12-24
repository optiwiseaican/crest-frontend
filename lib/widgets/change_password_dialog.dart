import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../config/app_theme.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';

/// Dialog for changing the logged-in user's password.
///
/// ```dart
/// // Optional change (e.g. from the sidebar):
/// await ChangePasswordDialog.show(context);
///
/// // Forced change right after login, when AuthService.mustChangePassword:
/// final changed = await ChangePasswordDialog.show(context, forced: true);
/// if (!changed) { /* the user chose "Log out": AuthService.logout() was called */ }
/// ```
class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key, this.forced = false});

  /// When true the dialog cannot be dismissed; the only way out besides
  /// changing the password is "Log out".
  final bool forced;

  static const int minPasswordLength = 8;

  /// Returns true when the password was changed. With [forced], false means
  /// the user logged out instead (already done by the dialog).
  static Future<bool> show(BuildContext context, {bool forced = false}) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: !forced,
      builder: (_) => ChangePasswordDialog(forced: forced),
    );
    return changed == true;
  }

  /// Validation shared with tests. Returns an error message or null.
  static String? validate({
    required String current,
    required String next,
    required String confirm,
  }) {
    if (current.isEmpty) return 'Enter your current password.';
    if (next.length < minPasswordLength) {
      return 'The new password must be at least $minPasswordLength characters.';
    }
    if (next == current) return 'The new password must be different from the current one.';
    if (next != confirm) return 'The two new passwords do not match.';
    return null;
  }

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  /// The password rules in force, shown under the new-password field.
  String? _passwordRules;

  @override
  void initState() {
    super.initState();
    _loadPasswordRules();
  }

  Future<void> _loadPasswordRules() async {
    final rules = await AuthService.getPasswordPolicyDescription();
    if (mounted && rules != null) setState(() => _passwordRules = rules);
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final error = ChangePasswordDialog.validate(
      current: _current.text,
      next: _next.text,
      confirm: _confirm.text,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await AuthService.changePassword(currentPassword: _current.text, newPassword: _next.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.userMessage;
      });
    }
  }

  Future<void> _logout() async {
    if (_saving) return;
    setState(() => _saving = true);
    await AuthService.logout();
    if (!mounted) return;
    Navigator.of(context).pop(false);
  }

  InputDecoration _decoration(String label, {String? helper}) => InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 4,
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceVariant,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        suffixIcon: IconButton(
          icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
          tooltip: _obscure ? 'Show' : 'Hide',
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      );

  Widget _field(TextEditingController controller, String label, {String? helper}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OnscreenKeyboardTextField(
          controller: controller,
          obscureText: _obscure,
          enabled: !_saving,
          style: const TextStyle(fontSize: 14, color: AppColors.textDark),
          decoration: _decoration(label, helper: helper),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.forced && !_saving,
      child: Dialog(
        // Sit in the upper part of the screen so the on-screen keyboard does
        // not cover the fields.
        alignment: const Alignment(0, -0.6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.forced ? 'Set a New Password' : 'Change Password',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.forced
                      ? 'You must choose a new password before using the instrument.'
                      : 'Other devices logged in with this account will be signed out.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                ),
                const SizedBox(height: 16),
                _field(_current, 'Current password'),
                _field(
                  _next,
                  // The rules from the backend replace the built-in hint.
                  _passwordRules == null
                      ? 'New password (min ${ChangePasswordDialog.minPasswordLength} characters)'
                      : 'New password',
                  helper: _passwordRules,
                ),
                _field(_confirm, 'Confirm new password'),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving
                            ? null
                            : (widget.forced ? _logout : () => Navigator.of(context).pop(false)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(widget.forced ? 'Log out' : 'Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Save Password'),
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

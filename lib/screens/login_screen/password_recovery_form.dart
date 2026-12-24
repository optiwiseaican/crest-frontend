import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../utils/validators.dart';
import 'first_run_setup_form.dart' show loginInputDecoration;

/// "Forgot password?" on the login card.
///
/// An administrator gets a Request Code, reads it to Support and types the
/// Response Code with a new password. Every other user is told to ask an
/// administrator. Leaving the form keeps the request: the same e-mail address
/// shows the same Request Code again until it expires.
class PasswordRecoveryForm extends StatefulWidget {
  final VoidCallback onBack;

  /// Called with the user name to log in with and the backend's message.
  final void Function(String username, String message) onDone;

  const PasswordRecoveryForm({super.key, required this.onBack, required this.onDone});

  @override
  State<PasswordRecoveryForm> createState() => _PasswordRecoveryFormState();
}

class _PasswordRecoveryFormState extends State<PasswordRecoveryForm> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  final Map<String, String?> _errors = {};

  RecoveryStatus? _status;
  RecoveryRequest? _request;

  /// The local time at which [_request] ends.
  DateTime? _validUntil;

  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadStatus() => _run(() async {
        final status = await AuthService.getRecoveryStatus();
        if (mounted) setState(() => _status = status);
      });

  /// Runs [action] with the form disabled and shows a refusal.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.userMessage;
        if (e.statusCode == 410) _clearRequest(); // locked, expired or replaced
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearRequest() {
    _request = null;
    _validUntil = null;
    _errors.clear();
    for (final c in [_code, _password, _confirm]) {
      c.clear();
    }
  }

  Future<void> _start({bool replace = false}) async {
    final emailError = Validators.email(_email.text);
    setState(() => _errors['email'] = emailError);
    if (emailError != null) return;
    await _run(() async {
      final request = await AuthService.startRecovery(_email.text, replace: replace);
      if (!mounted) return;
      setState(() {
        _clearRequest();
        _request = request;
        _validUntil = DateTime.now().add(Duration(seconds: request.expiresInSeconds));
      });
    });
  }

  Future<void> _complete() async {
    final request = _request;
    if (request == null || _busy) return;
    final errors = <String, String?>{
      'code': _code.text.trim().isEmpty ? 'Enter the Response Code from Support.' : null,
      'password': Validators.password(_password.text),
      'confirm': Validators.passwordConfirmation(_password.text, _confirm.text),
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _error = null;
    });
    if (errors.values.any((e) => e != null)) return;
    await _run(() async {
      final (username, message) = await AuthService.completeRecovery(
        requestCode: request.requestCode,
        responseCode: _code.text,
        newPassword: _password.text,
      );
      if (mounted) widget.onDone(username, message);
    });
  }

  Future<void> _cancel() => _run(() async {
        await AuthService.cancelRecovery(_request!.requestCode);
        if (mounted) widget.onBack();
      });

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
          enabled: !_busy,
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

  Widget _text(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF334155),
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _primaryButton(String label, VoidCallback onPressed) => SizedBox(
        height: 48,
        child: ElevatedButton(
          onPressed: _busy ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.loginAccent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppColors.loginAccent.withValues(alpha: 0.6),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
      );

  Widget _detail(String label, String value, {bool large = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMedium)),
            SelectableText(
              value,
              style: TextStyle(
                fontSize: large ? 24 : 14,
                letterSpacing: large ? 2 : 0,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
      );

  List<Widget> _startStep(RecoveryStatus status) => [
        _text('Not an administrator? Ask an administrator to reset your password '
            '(Users > Reset password).'),
        if (!status.available)
          _text('Administrators: recovery through Support is not set up on this instrument. '
              'Ask another administrator, or contact your service representative.')
        else ...[
          _text('Administrators: enter your registered e-mail address to get a Request Code '
              'for Support.'),
          _field(_email, 'email', 'Administrator e-mail', Icons.alternate_email_rounded),
          _primaryButton('Get Request Code', _start),
        ],
      ];

  List<Widget> _codeStep(RecoveryRequest request) {
    final until = TimeOfDay.fromDateTime(_validUntil!).format(context);
    final rules = _status?.passwordRules.trim() ?? '';
    return [
      _text('1. Read these details to Support.'),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F6FB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFC3CAD8)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _detail('Request Code', request.requestCode, large: true),
            _detail('Instrument ID (Tablet ID)', request.instrumentId),
            _detail('Administrator e-mail', request.email),
            _detail('Valid until', until),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _text('2. Enter the Response Code from Support and choose a new password.'),
      _field(_code, 'code', 'Response Code', Icons.key_rounded,
          helper: '16 characters. Three wrong codes lock the request.'),
      _field(
        _password,
        'password',
        'New password',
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
      _field(_confirm, 'confirm', 'Confirm new password', Icons.lock_outline_rounded, secret: true),
      if (_error != null) _errorBox(),
      _primaryButton('Set new password', _complete),
      const SizedBox(height: 4),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: _busy ? null : () => _start(replace: true),
            child: const Text('New Request Code'),
          ),
          TextButton(
            onPressed: _busy ? null : _cancel,
            child: const Text('Cancel request'),
          ),
        ],
      ),
    ];
  }

  Widget _errorBox() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.error,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final request = _request;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null && request == null) _errorBox(),
        if (request != null)
          ..._codeStep(request)
        else if (status != null)
          ..._startStep(status)
        else if (_busy)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          _primaryButton('Try again', _loadStatus),
        TextButton.icon(
          onPressed: _busy ? null : widget.onBack,
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: const Text('Back to login', style: TextStyle(fontWeight: FontWeight.w800)),
          style: TextButton.styleFrom(foregroundColor: AppColors.loginBlue),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../config/constants.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../utils/app_navigator.dart';
import '../../utils/kiosk_keyboard.dart';
import '../../widgets/change_password_dialog.dart';
import 'first_run_setup_form.dart';
import 'login_brand_panel.dart';
import 'password_recovery_form.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _usernameError;
  String? _passwordError;

  /// Result of the last attempt (wrong credentials, locked out, unreachable).
  String? _loginError;

  /// True while the instrument has no accounts: the card then shows the
  /// "Create administrator account" form instead of the login form.
  bool _setupRequired = false;
  String _passwordRules = '';

  /// True while the card shows the "Forgot password" form.
  bool _recovering = false;

  /// True while a field on the card has the focus, i.e. the keyboard is open.
  bool _typing = false;

  /// Shown above the login form after the administrator was created.
  String? _notice;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChanged);
    _checkSetup();
  }

  /// Keeps the field being typed in above the on-screen keyboard.
  void _onFocusChanged() {
    if (!mounted) return;
    final focused = FocusManager.instance.primaryFocus?.context;
    final typing = focused != null &&
        focused.mounted &&
        focused.findAncestorWidgetOfExactType<EditableText>() != null &&
        focused.findAncestorStateOfType<_LoginScreenState>() == this;
    if (typing != _typing) setState(() => _typing = typing);
    if (!typing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = FocusManager.instance.primaryFocus?.context;
      if (!mounted || !_typing || field == null || !field.mounted) return;
      final box = field.findRenderObject();
      if (box is! RenderBox || !box.hasSize || Scrollable.maybeOf(field) == null) return;
      final screen = MediaQuery.sizeOf(context);
      final bottom = box.localToGlobal(Offset(0, box.size.height)).dy + 24;
      if (bottom > screen.height - KioskKeyboard.coveredHeight(screen.width)) {
        Scrollable.ensureVisible(field,
            alignment: 0.2, duration: const Duration(milliseconds: 150));
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// When the instrument cannot be asked, the normal login form stays.
  Future<void> _checkSetup() async {
    try {
      final status = await AuthService.getSetupStatus();
      if (!mounted || status['setup_required'] != true) return;
      setState(() {
        _setupRequired = true;
        _passwordRules = status['password_rules']?.toString() ?? '';
      });
    } on ApiException {
      // Unreachable: log in as usual; the login attempt explains the problem.
    }
  }

  void _showLogin({String? username, required String message}) {
    setState(() {
      _setupRequired = false;
      _recovering = false;
      _notice = message;
      _loginError = null;
      if (username != null) _usernameController.text = username;
      _passwordController.clear();
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChanged);
    _usernameController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool _validate() {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    setState(() {
      _usernameError = username.isEmpty ? 'Enter your user ID.' : null;
      _passwordError = password.isEmpty ? 'Enter your password.' : null;
      _loginError = null;
    });
    return _usernameError == null && _passwordError == null;
  }

  Future<void> _handleLogin() async {
    if (_isLoading || !_validate()) return;

    setState(() => _isLoading = true);
    final result = await AuthService.login(
      _usernameController.text.trim(),
      _passwordController.text,
    );
    if (!mounted) return;

    if (result['success'] != true) {
      setState(() {
        _isLoading = false;
        _loginError = _messageFor(result);
      });
      return;
    }

    // A default or administrator-set password must be replaced before the
    // instrument can be used. Declining logs the user out again.
    if (AuthService.mustChangePassword) {
      final changed = await ChangePasswordDialog.show(context, forced: true);
      if (!mounted) return;
      if (!changed) {
        _passwordController.clear();
        setState(() => _isLoading = false);
        return;
      }
    } else {
      // "Your password will expire in 3 days" - shown once, right after login.
      final warning = result['password_expiry_warning']?.toString().trim() ?? '';
      if (warning.isNotEmpty) {
        await _showExpiryWarning(warning);
        if (!mounted) return;
      }
    }

    Navigator.of(context).pushReplacementNamed(kHomeRoute);
  }

  Future<void> _showExpiryWarning(String warning) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Password expiring soon'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              '$warning\n\nYou can change it from the sidebar after logging in.',
              style: const TextStyle(fontSize: 13, color: AppColors.textDark),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK')),
          ],
        ),
      );

  String _messageFor(Map<String, dynamic> result) {
    final message = result['error']?.toString().trim() ?? '';
    if (message.isNotEmpty) return message;
    return result['status'] == 401
        ? 'Wrong user ID or password.'
        : 'Login failed. Please try again.';
  }

  void _forgotPassword() => setState(() {
        _recovering = true;
        _notice = null;
        _loginError = null;
        _passwordController.clear();
      });

  void _showHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(AppConstants.helpTitle),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in AppConstants.helpLines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6, right: 8),
                          child: Icon(Icons.circle, size: 6, color: AppColors.textMedium),
                        ),
                        Expanded(
                          child: Text(
                            line,
                            style: const TextStyle(fontSize: 13, color: AppColors.textDark),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/login_background.jpg'),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          const Positioned.fill(child: ColoredBox(color: Color(0x160A58A6))),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // On a short panel (480 px) the card is laid out tighter so
                // the form fits without scrolling under the keyboard.
                final compact = constraints.maxHeight < 560;
                // With room beside the card the brand moves to the left.
                final wide = constraints.maxWidth >= 1000 && !compact;
                final card = Align(
                  // Sit above centre so the on-screen keyboard has room.
                  alignment: const Alignment(0, -0.4),
                  child: SingleChildScrollView(
                    // Room to scroll the last field above the keyboard.
                    padding: const EdgeInsets.all(16).copyWith(
                      bottom: _typing
                          ? KioskKeyboard.coveredHeight(MediaQuery.sizeOf(context).width) + 16
                          : 16,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 400 : 440),
                      child: _buildCard(compact, showLogo: !wide),
                    ),
                  ),
                );
                if (!wide) return card;
                return Row(
                  children: [
                    const Expanded(child: LoginBrandPanel()),
                    SizedBox(width: 464, child: card),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(bool compact, {required bool showLogo}) {
    final gap = compact ? 10.0 : 16.0;
    return Container(
      padding: EdgeInsets.all(compact ? 18 : 28),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.loginText.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showLogo) ...[
            Image.asset('assets/crest_logo.png', height: compact ? 40 : 72, fit: BoxFit.contain),
            SizedBox(height: gap),
          ],
          if (!_setupRequired && !_recovering) ...[
            const Text(
              'Welcome back!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.loginBlue,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            _setupRequired
                ? 'Set up CREST NXGen'
                : _recovering
                    ? 'Forgot password'
                    : 'Sign in to CREST NXGen',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 21 : 25,
              fontWeight: FontWeight.w800,
              color: AppColors.loginText,
            ),
          ),
          SizedBox(height: compact ? 8 : 16),
          Center(
            child: Container(
              width: 48,
              height: 3,
              decoration: BoxDecoration(
                color: AppColors.loginAccent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          SizedBox(height: compact ? 12 : 22),
          if (_setupRequired)
            FirstRunSetupForm(
              passwordRules: _passwordRules,
              onCreated: (username, message) => _showLogin(username: username, message: message),
              onAlreadySetUp: (message) => _showLogin(message: message),
            )
          else if (_recovering)
            PasswordRecoveryForm(
              onBack: () => setState(() => _recovering = false),
              onDone: (username, message) => _showLogin(username: username, message: message),
            )
          else
            ..._buildLoginForm(compact, gap),
        ],
      ),
    );
  }

  List<Widget> _buildLoginForm(bool compact, double gap) => [
          if (_notice != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded,
                      size: 18, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _notice!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          OnscreenKeyboardTextField(
            controller: _usernameController,
            enabled: !_isLoading,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            style: const TextStyle(color: AppColors.textDark, fontSize: 14),
            decoration: loginInputDecoration(
              hint: 'User ID',
              icon: Icons.person_outline_rounded,
              errorText: _usernameError,
            ),
            onSubmitted: (_) => _passwordFocus.requestFocus(),
          ),
          const SizedBox(height: 12),
          OnscreenKeyboardTextField(
            controller: _passwordController,
            focusNode: _passwordFocus,
            enabled: !_isLoading,
            obscureText: _obscurePassword,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            style: const TextStyle(color: AppColors.textDark, fontSize: 14),
            decoration: loginInputDecoration(
              hint: 'Password',
              icon: Icons.lock_outline_rounded,
              errorText: _passwordError,
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: AppColors.textMedium,
                  size: 18,
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            onSubmitted: (_) => _handleLogin(),
          ),
          if (_loginError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _loginError!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: compact ? 14 : 22),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.loginAccent,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.loginAccent.withValues(alpha: 0.6),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text(
                      'Login',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
            ),
          ),
          SizedBox(height: gap),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: _isLoading ? null : _forgotPassword,
                icon: const Icon(Icons.lock_reset_rounded, size: 16),
                label: const Text(
                  'Forgot password?',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(foregroundColor: AppColors.loginBlue),
              ),
              TextButton.icon(
                onPressed: _showHelp,
                icon: const Icon(Icons.help_outline_rounded, size: 16),
                label: const Text(
                  'Need help signing in?',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(foregroundColor: AppColors.loginBlue),
              ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Column(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 12, color: AppColors.textMedium),
                  SizedBox(height: 4),
                  Text(
                    'All access is audited. Use your assigned lab credentials only.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ];
}

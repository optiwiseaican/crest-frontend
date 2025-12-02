import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../utils/session_manager.dart';

// If you have a specific math import issue, keep your helper.
// Otherwise 'dart:math' is standard. I kept yours at the bottom.
import 'dart:math' as math_lib;

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final result = await AuthService.login(
        _emailController.text,
        _passwordController.text,
      );

      if (mounted) {
        if (result['success'] == true) {
          final sessionTimeout = result['session_timeout'] as int? ?? 3600;
          final expiresAt = result['expires_at'] as String? ?? '';

          SessionManager().startSession(
            sessionTimeout: sessionTimeout,
            expiresAt: expiresAt,
          );

          Navigator.of(context).pushReplacementNamed('/home');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['error'] ?? 'Login failed'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating, // Better for small screens
              margin: EdgeInsets.only(bottom: 20, left: 10, right: 10),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Media query to ensure we fit even on very small screens
    final size = MediaQuery.of(context).size;

    return Scaffold(
      // resizeToAvoidBottomInset: false helps prevent "overflow" errors
      // when the keyboard opens on small screens, though it might cover inputs.
      resizeToAvoidBottomInset: false,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF0F4FF),
              Colors.white,
            ],
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            // Max width for small screens, but ensures it doesn't stretch too wide on desktops
            constraints: const BoxConstraints(maxWidth: 380, maxHeight: 460),
            child: Card(
              elevation: 2,
              color: Colors.white,
              margin: const EdgeInsets.all(8), // Reduced margin
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200, width: 1),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16), // Reduced padding
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // 1. Compact Header (Row instead of Column)
                      Row(
                        children: [
                          _buildSmallLogo(),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'CREST Nxgen',
                                  style: TextStyle(
                                    fontSize: 16, // Smaller font
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0B469C),
                                  ),
                                ),
                                Text(
                                  'Electrochemistry Platform',
                                  style: TextStyle(
                                    fontSize: 10, // Smaller font
                                    color: Colors.grey.shade600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16), // Reduced spacing

                      // 2. Input Fields (Dense)
                      _buildCompactTextField(
                        icon: Icons.email_outlined,
                        hint: 'User ID / Email',
                        controller: _emailController,
                        validator: (value) =>
                        (value?.isEmpty ?? true) ? 'Required' : null,
                      ),

                      const SizedBox(height: 10), // Reduced spacing

                      _buildCompactTextField(
                        icon: Icons.lock_outline,
                        hint: 'Password',
                        controller: _passwordController,
                        isPassword: true,
                        validator: (value) =>
                        (value?.isEmpty ?? true) ? 'Required' : null,
                      ),

                      const SizedBox(height: 16),

                      // 3. Action Row: Login Button + Compact Biometric
                      Row(
                        children: [
                          Expanded(child: _buildLoginButton()),
                          const SizedBox(width: 10),
                          _buildCompactBiometricButton(),
                        ],
                      ),

                      const Spacer(),

                      // 4. Compact Footer
                      _buildFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- COMPACT WIDGETS ---

  Widget _buildSmallLogo() {
    return Container(
      width: 40, // Much smaller (was 64)
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B82F6), Color(0xFF2563EB)],
        ),
      ),
      child: const Icon(
        Icons.flash_on,
        size: 24, // Smaller icon
        color: Colors.white,
      ),
    );
  }

  Widget _buildCompactTextField({
    required IconData icon,
    required String hint,
    required TextEditingController controller,
    bool isPassword = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      style: const TextStyle(fontSize: 12), // Small text
      decoration: InputDecoration(
        isDense: true, // Crucial for small screens
        prefixIcon: Icon(icon, size: 16, color: Colors.grey.shade600),
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 12),
        suffixIcon: isPassword
            ? IconButton(
          iconSize: 16,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            color: Colors.grey.shade500,
          ),
          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
        )
            : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        filled: true,
        fillColor: Colors.grey.shade100,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      obscureText: isPassword ? _obscurePassword : false,
      validator: validator,
      enabled: !_isLoading,
      onFieldSubmitted: isPassword ? (_) => _handleLogin() : null,
    );
  }

  Widget _buildLoginButton() {
    return SizedBox(
      height: 40, // Fixed small height
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleLogin,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2563EB),
          foregroundColor: Colors.white,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          elevation: 0,
        ),
        child: _isLoading
            ? const SizedBox(
          height: 16,
          width: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
          ),
        )
            : const Text(
          'Login',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  // A compact version of the Biometric box that fits in a button row
  Widget _buildCompactBiometricButton() {
    return Tooltip(
      message: "Login with Fingerprint",
      child: InkWell(
        onTap: () {
          // Add biometric logic here
        },
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: Colors.grey.shade400,
            strokeWidth: 1.5,
            radius: 8,
          ),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            child: Icon(Icons.fingerprint, size: 22, color: Colors.blue.shade700),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('Help: ', style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
        GestureDetector(
          onTap: () {
            // Contact support logic
          },
          child: Text(
            'Contact Support',
            style: TextStyle(
                color: Colors.blue.shade700,
                fontWeight: FontWeight.bold,
                fontSize: 10),
          ),
        ),
      ],
    );
  }
}

// Custom painter (Kept same logic, just imported math properly)
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double radius;
  final double dashWidth;
  final double dashSpace;

  _DashedBorderPainter({
    this.color = Colors.grey,
    this.strokeWidth = 1.0,
    this.radius = 8.0,
    this.dashWidth = 4.0, // Smaller dash
    this.dashSpace = 3.0, // Smaller space
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final path = Path();

    // Top border
    for (double i = radius; i < size.width - radius; i += dashWidth + dashSpace) {
      path.moveTo(i, 0);
      path.lineTo(i + dashWidth, 0);
    }
    // Bottom border
    for (double i = radius; i < size.width - radius; i += dashWidth + dashSpace) {
      path.moveTo(i, size.height);
      path.lineTo(i + dashWidth, size.height);
    }
    // Left border
    for (double i = radius; i < size.height - radius; i += dashWidth + dashSpace) {
      path.moveTo(0, i);
      path.lineTo(0, i + dashWidth);
    }
    // Right border
    for (double i = radius; i < size.height - radius; i += dashWidth + dashSpace) {
      path.moveTo(size.width, i);
      path.lineTo(size.width, i + dashWidth);
    }

    // Draw corners
    path.addArc(
      Rect.fromCircle(center: Offset(radius, radius), radius: radius),
      -math_lib.pi, math_lib.pi / 2,
    );
    path.addArc(
      Rect.fromCircle(center: Offset(size.width - radius, radius), radius: radius),
      -math_lib.pi / 2, math_lib.pi / 2,
    );
    path.addArc(
      Rect.fromCircle(center: Offset(size.width - radius, size.height - radius), radius: radius),
      0, math_lib.pi / 2,
    );
    path.addArc(
      Rect.fromCircle(center: Offset(radius, size.height - radius), radius: radius),
      math_lib.pi / 2, math_lib.pi / 2,
    );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

// Helper to use Math.pi (Kept for compatibility with your existing code structure)
abstract class Math {
  static double get pi => 3.1415926535897932;
}
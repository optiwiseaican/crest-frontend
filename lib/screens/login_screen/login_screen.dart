import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../utils/session_manager.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  // UPDATED: Changed from _usernameController to match the UI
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
      // UPDATED: Using _emailController.text for the username/email field
      final result = await AuthService.login(
        _emailController.text,
        _passwordController.text,
      );

      if (mounted) {
        if (result['success'] == true) {
          // Start session timer
          final sessionTimeout = result['session_timeout'] as int? ?? 3600;
          final expiresAt = result['expires_at'] as String? ?? '';

          SessionManager().startSession(
            sessionTimeout: sessionTimeout,
            expiresAt: expiresAt,
          );

          // Navigate to dashboard
          Navigator.of(context).pushReplacementNamed('/home');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['error'] ?? 'Login failed'),
              backgroundColor: Colors.red,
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
    return Scaffold(
      // New gradient background
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF0F4FF), // Lighter blue
              Colors.white,
            ],
          ),
        ),
        child: Center(
          // Ensures no scrolling on larger screens, but allows it on small ones
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: Colors.grey.shade200, width: 1),
                ),
                child: Padding(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      // --- THIS IS THE FIX ---
                      // Changed from .center to .stretch to make children fill the width
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      // --- END OF FIX ---
                      children: [
                        // Logo
                        _buildLogo(), // Wrapped in Center inside the function
                        const SizedBox(height: 24),

                        // Title
                        const Text(
                          'Welcome to ElectroLab',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0B469C),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Professional Electrochemistry Platform',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),

                        // User ID / Email
                        _buildTextFieldWithLabel(
                          icon: Icons.email_outlined,
                          label: 'User ID / Email',
                          hint: 'Enter your email',
                          controller: _emailController,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your User ID or Email';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),

                        // Password
                        _buildTextFieldWithLabel(
                          icon: Icons.lock_outline,
                          label: 'Password',
                          hint: 'Enter your password',
                          controller: _passwordController,
                          isPassword: true,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your password';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 32),

                        // Login Button
                        _buildLoginButton(), // This will now be full width
                        const SizedBox(height: 24),

                        // "or" Divider
                        _buildDividerWithText('or'),
                        const SizedBox(height: 24),

                        // Biometric Box
                        _buildBiometricBox(),
                        const SizedBox(height: 32),

                        // Footer Link
                        _buildFooter(), // Wrapped in Center inside the function
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- NEW HELPER WIDGETS ---

  Widget _buildLogo() {
    // This widget is a child of a Column with stretch alignment,
    // so we wrap it in a Center to keep it from stretching.
    return Center(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF3B82F6), // Blue
              Color(0xFF2563EB), // Darker Blue
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(
          Icons.flash_on, // Lightning bolt icon
          size: 40,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildTextFieldWithLabel({
    required IconData icon,
    required String label,
    required String hint,
    required TextEditingController controller,
    bool isPassword = false,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.grey.shade700),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade400),
            suffixIcon: isPassword
                ? IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: Colors.grey.shade500,
              ),
              onPressed: () {
                setState(() => _obscurePassword = !_obscurePassword);
              },
            )
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            filled: true,
            fillColor: Colors.grey.shade100,
            contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          obscureText: isPassword ? _obscurePassword : false,
          validator: validator,
          enabled: !_isLoading,
          onFieldSubmitted: isPassword ? (_) => _handleLogin() : null,
        ),
      ],
    );
  }

  Widget _buildLoginButton() {
    return ElevatedButton(
      onPressed: _isLoading ? null : _handleLogin,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF2563EB), // Blue
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 0,
      ),
      child: _isLoading
          ? const SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      )
          : const Text(
        'Login',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildDividerWithText(String text) {
    return Row(
      children: [
        Expanded(child: Divider(color: Colors.grey.shade300, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            text,
            style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
          ),
        ),
        Expanded(child: Divider(color: Colors.grey.shade300, height: 1)),
      ],
    );
  }

  Widget _buildBiometricBox() {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: Colors.grey.shade300,
        strokeWidth: 1.5,
        radius: 16,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          children: [
            Icon(Icons.fingerprint, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            const Text(
              'Login with Fingerprint',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Touch the sensor to continue',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    // This widget is a child of a Column with stretch alignment,
    // so we wrap it in a Center to keep it from stretching.
    return Center(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min, // prevent Row from stretching
        children: [
          Icon(Icons.help_outline, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Text(
            'Need help? ',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          Text(
            'Contact support',
            style: TextStyle(
                color: Colors.blue.shade700,
                fontWeight: FontWeight.w600,
                fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// Custom painter for the dashed border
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
    this.dashWidth = 5.0,
    this.dashSpace = 5.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final path = Path();
    final RRect rrect =
    RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));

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
      Rect.fromCircle(
          center: Offset(radius, radius), radius: radius),
      -Math.pi, // 180 deg
      Math.pi / 2, // 90 deg
    );
    path.addArc(
      Rect.fromCircle(
          center: Offset(size.width - radius, radius), radius: radius),
      -Math.pi / 2, // 270 deg
      Math.pi / 2, // 90 deg
    );
    path.addArc(
      Rect.fromCircle(
          center: Offset(size.width - radius, size.height - radius),
          radius: radius),
      0, // 0 deg
      Math.pi / 2, // 90 deg
    );
    path.addArc(
      Rect.fromCircle(
          center: Offset(radius, size.height - radius), radius: radius),
      Math.pi / 2, // 90 deg
      Math.pi / 2, // 90 deg
    );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

// Helper to use Math.pi
abstract class Math {
  static double get pi => 3.1415926535897932;
}
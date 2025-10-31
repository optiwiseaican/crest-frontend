import 'package:flutter/material.dart';
import '../services/auth_service.dart';

/// Widget that checks authentication before showing content
class AuthGuard extends StatefulWidget {
  final Widget child;
  final String? requiredRole; // null = any authenticated user

  const AuthGuard({
    Key? key,
    required this.child,
    this.requiredRole,
  }) : super(key: key);

  @override
  State<AuthGuard> createState() => _AuthGuardState();
}

class _AuthGuardState extends State<AuthGuard> {
  bool _isChecking = true;
  bool _isAuthorized = false;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    final isLoggedIn = await AuthService.isLoggedIn();

    if (!isLoggedIn) {
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/login');
      }
      return;
    }

    // Check role if required
    if (widget.requiredRole != null) {
      final user = await AuthService.getUser();
      final hasPermission = user != null &&
          AuthService.hasPermission(user['role'], widget.requiredRole!);

      if (mounted) {
        setState(() {
          _isAuthorized = hasPermission;
          _isChecking = false;
        });

        if (!hasPermission) {
          _showAccessDenied();
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _isAuthorized = true;
          _isChecking = false;
        });
      }
    }
  }

  void _showAccessDenied() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.block, color: Colors.red),
            SizedBox(width: 8),
            Text('Access Denied'),
          ],
        ),
        content: Text(
          'You need ${AuthService.getRoleDisplayName(widget.requiredRole!)} '
              'role to access this feature.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pop(); // Go back to previous screen
            },
            child: const Text('Go Back'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (!_isAuthorized) {
      return const Scaffold(
        body: Center(
          child: Text('Access Denied'),
        ),
      );
    }

    return widget.child;
  }
}
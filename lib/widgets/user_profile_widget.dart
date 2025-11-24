import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class UserProfileWidget extends StatefulWidget {
  const UserProfileWidget({Key? key}) : super(key: key);

  @override
  State<UserProfileWidget> createState() => _UserProfileWidgetState();
}

class _UserProfileWidgetState extends State<UserProfileWidget> {
  Map<String, dynamic>? _user;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = await AuthService.getUser();
    if (mounted) {
      setState(() {
        _user = user;
        _isLoading = false;
      });
    }
  }

  Future<void> _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await AuthService.logout();
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/login');
      }
    }
  }

  Color _getRoleColor(String role) {
    final colorHex = AuthService.getRoleColor(role);
    return Color(int.parse(colorHex.substring(1), radix: 16) + 0xFF000000);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(6.0),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (_user == null) {
      return IconButton(
        icon: const Icon(Icons.account_circle, size: 20),
        onPressed: _handleLogout,
      );
    }

    return PopupMenuButton<String>(
      offset: const Offset(0, 40),
      child: Container(
        // Padding adjusted slightly to reduce vertical space
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          // Ensure vertical contents are centered in the available AppBar height
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: _getRoleColor(_user!['role']),
              child: Text(
                (_user!['username'] as String).substring(0, 1).toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              // Crucial change: Minimize the Column's vertical space
              mainAxisSize: MainAxisSize.min,
              // Crucial change: Vertically center the text within the Column's min space
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _user!['username'],
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                    height: 1.0, // Set height to 1.0 to minimize line height
                  ),
                ),
                Text(
                  AuthService.getRoleDisplayName(_user!['role']),
                  style: TextStyle(
                    fontSize: 9,
                    color: _getRoleColor(_user!['role']),
                    fontWeight: FontWeight.w500,
                    height: 1.0, // Set height to 1.0 to minimize line height
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            const Icon(Icons.arrow_drop_down, size: 16),
          ],
        ),
      ),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _user!['full_name'] ?? _user!['username'],
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _user!['email'],
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: _getRoleColor(_user!['role']).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _getRoleColor(_user!['role'])),
                ),
                child: Text(
                  AuthService.getRoleDisplayName(_user!['role']),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: _getRoleColor(_user!['role']),
                  ),
                ),
              ),
              const Divider(height: 18),
            ],
          ),
        ),
        if (AuthService.hasPermission(_user!['role'], 'admin'))
          const PopupMenuItem<String>(
            value: 'users',
            child: Row(
              children: [
                Icon(Icons.people, size: 16),
                SizedBox(width: 10),
                Text('Manage Users', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        if (AuthService.hasPermission(_user!['role'], 'admin'))
          const PopupMenuItem<String>(
            value: 'admin_activity',
            child: Row(
              children: [
                Icon(Icons.admin_panel_settings, size: 16),
                SizedBox(width: 10),
                Text('All Users Activity', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        const PopupMenuItem<String>(
          value: 'activity',
          child: Row(
            children: [
              Icon(Icons.history, size: 16),
              SizedBox(width: 10),
              Text('My Activity', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'settings',
          child: Row(
            children: [
              Icon(Icons.settings, size: 16),
              SizedBox(width: 10),
              Text('Settings', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, size: 16, color: Colors.red),
              SizedBox(width: 10),
              Text('Logout', style: TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ),
        ),
      ],
      onSelected: (value) {
        switch (value) {
          case 'users':
            Navigator.pushNamed(context, '/users');
            break;
          case 'admin_activity':
            Navigator.pushNamed(context, '/admin_activity');
            break;
          case 'activity':
            Navigator.pushNamed(context, '/activity');
            break;
          case 'settings':
            Navigator.pushNamed(context, '/settings');
            break;
          case 'logout':
            _handleLogout();
            break;
        }
      },
    );
  }
}
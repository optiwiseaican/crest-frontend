import 'package:flutter/material.dart';
import '../../services/auth_service.dart';
import '../../services/api_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  bool _useDummyData = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final user = await AuthService.getUser();
    final sensorMode = await ApiService.getSensorMode();

    if (mounted) {
      setState(() {
        _user = user;
        _useDummyData = true;
        // here need to change
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleSensorMode(bool value) async {
    try {
      await ApiService.setSensorMode(value);
      setState(() => _useDummyData = value);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sensor mode: ${value ? "Dummy" : "Real"}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to change mode: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Colors.grey.shade800,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        children: [
          // User Profile Section
          Container(
            color: Colors.grey.shade100,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 50,
                  backgroundColor: _user != null
                      ? _getRoleColor(_user!['role'])
                      : Colors.grey,
                  child: Text(
                    _user != null
                        ? (_user!['username'] as String).substring(0, 1).toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _user?['full_name'] ?? _user?['username'] ?? 'Unknown',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _user?['email'] ?? '',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: _user != null
                        ? _getRoleColor(_user!['role']).withOpacity(0.1)
                        : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _user != null
                          ? _getRoleColor(_user!['role'])
                          : Colors.grey,
                    ),
                  ),
                  child: Text(
                    _user != null
                        ? AuthService.getRoleDisplayName(_user!['role'])
                        : 'Unknown Role',
                    style: TextStyle(
                      color: _user != null
                          ? _getRoleColor(_user!['role'])
                          : Colors.grey.shade700,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Settings sections
          _buildSection(
            'Device Information',
            [
              SwitchListTile(
                title: const Text('Use Dummy Data'),
                subtitle: Text(
                  _useDummyData
                      ? 'Using simulated sensor data'
                      : 'Using real sensor hardware',
                ),
                value: _useDummyData,
                onChanged: _toggleSensorMode,
                secondary: Icon(
                  _useDummyData ? Icons.memory : Icons.cable,
                  color: Colors.blue.shade700,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          if (_user != null && AuthService.hasPermission(_user!['role'], 'admin'))
            _buildSection(
              'Administration',
              [
                ListTile(
                  leading: Icon(Icons.people, color: Colors.purple.shade700),
                  title: const Text('Manage Users'),
                  subtitle: const Text('Create and manage user accounts'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pushNamed(context, '/users'),
                ),
                ListTile(
                  leading: Icon(Icons.history, color: Colors.green.shade700),
                  title: const Text('Calibration History'),
                  subtitle: const Text('View all calibrations'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pushNamed(context, '/history'),
                ),
              ],
            ),

          const SizedBox(height: 8),

          _buildSection(
            'Account',
            [
              ListTile(
                leading: Icon(Icons.timeline, color: Colors.blue.shade700),
                title: const Text('My Activity'),
                subtitle: const Text('View your recent actions'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, '/activity'),
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('Logout'),
                subtitle: const Text('Sign out of your account'),
                onTap: _handleLogout,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // App version
          Center(
            child: Text(
              'CREST pH System v2.0.0',
              style: TextStyle(
                color: Colors.grey.shade500,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade600,
              letterSpacing: 1.2,
            ),
          ),
        ),
        Container(
          color: Colors.white,
          child: Column(children: children),
        ),
      ],
    );
  }
}
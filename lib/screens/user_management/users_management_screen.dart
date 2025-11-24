import 'package:flutter/material.dart';
import '../../services/auth_service.dart';

class UsersManagementScreen extends StatefulWidget {
  const UsersManagementScreen({Key? key}) : super(key: key);

  @override
  State<UsersManagementScreen> createState() => _UsersManagementScreenState();
}

class _UsersManagementScreenState extends State<UsersManagementScreen> {
  List<Map<String, dynamic>> _users = [];
  Map<String, dynamic>? _currentUser;
  Map<String, int> _stats = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  bool _toBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    return false;
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final currentUser = await AuthService.getCurrentUser();
    final users = await AuthService.getAllUsers();
    final stats = await AuthService.getUserStats();

    if (mounted) {
      setState(() {
        _currentUser = currentUser;
        _users = users;
        _stats = stats;
        _isLoading = false;
      });
    }
  }

  Future<void> _showCreateUserDialog() async {
    final formKey = GlobalKey<FormState>();
    final usernameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final fullNameController = TextEditingController();
    String selectedRole = 'lab_tech';
    int sessionTimeout = 3600;
    bool enableBiometric = false;

    const primaryColor = Color(0xFF1E40AF); // Deeper blue for professionalism
    const accentColor = Color(0xFF3B82F6);
    const inputBorderRadius = 8.0;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 480,
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header with close button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Add New User',
                          style: TextStyle(
                            fontSize: 20, // Slightly reduced
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context, false),
                          icon: const Icon(Icons.close, size: 20),
                          color: Colors.grey.shade600,
                        ),
                      ],
                    ),
                    const Divider(height: 24, thickness: 1.0), // Professional divider

                    // Full Name
                    TextFormField(
                      controller: fullNameController,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Full Name', // Using labelText
                        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                        hintText: 'e.g., Jane Doe',
                        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: const BorderSide(color: accentColor, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14), // Reduced spacing

                    // Email
                    TextFormField(
                      controller: emailController,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                        hintText: 'Enter email',
                        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: const BorderSide(color: accentColor, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) {
                        if (v?.isEmpty ?? true) return 'Email is required';
                        if (!v!.contains('@')) return 'Invalid email format';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    // Username
                    TextFormField(
                      controller: usernameController,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Username',
                        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                        hintText: 'Enter username',
                        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: const BorderSide(color: accentColor, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Username is required' : null,
                    ),
                    const SizedBox(height: 14),

                    // Password
                    TextFormField(
                      controller: passwordController,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                        hintText: 'Enter password',
                        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: const BorderSide(color: accentColor, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      obscureText: true,
                      validator: (v) {
                        if (v?.isEmpty ?? true) return 'Password is required';
                        if (v!.length < 6) return 'Password must be at least 6 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    // Role
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Role',
                        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: const BorderSide(color: accentColor, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Admin', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 'lab_tech', child: Text('Lab Tech', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 'viewer', child: Text('Viewer', style: TextStyle(fontSize: 13))),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedRole = value);
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // Session Timeout
                    DropdownButtonFormField<int>(
                      value: sessionTimeout,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Session Timeout',
                        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(inputBorderRadius),
                          borderSide: const BorderSide(color: accentColor, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: const [
                        DropdownMenuItem(value: 1800, child: Text('30 minutes', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 3600, child: Text('1 hour', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 7200, child: Text('2 hours', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 14400, child: Text('4 hours', style: TextStyle(fontSize: 13))),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => sessionTimeout = value);
                        }
                      },
                    ),
                    const SizedBox(height: 20),

                    // Enable Biometric
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Enable Biometric Access',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: primaryColor,
                          ),
                        ),
                        Switch(
                          value: enableBiometric,
                          onChanged: (value) {
                            setDialogState(() => enableBiometric = value);
                          },
                          activeColor: accentColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Buttons
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              if (formKey.currentState!.validate()) {
                                Navigator.pop(context, true);

                                final result = await AuthService.createUser(
                                  username: usernameController.text,
                                  email: emailController.text,
                                  password: passwordController.text,
                                  role: selectedRole,
                                  fullName: fullNameController.text.isEmpty ? null : fullNameController.text,
                                  sessionTimeout: sessionTimeout,
                                  enableBiometric: enableBiometric,
                                );

                                if (mounted) {
                                  if (result['success'] == true) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('User created successfully'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                    _loadData();
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(result['error'] ?? 'Failed to create user'),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12), // Reduced padding
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8), // Reduced border radius
                              ),
                              elevation: 0,
                            ),
                            child: const Text(
                              'Create User',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryColor, // Consistent color
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.grey.shade300),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


  Future<void> _toggleUserStatus(int userId, bool currentStatus) async {
    setState(() {
      final userIndex = _users.indexWhere((u) => u['id'] == userId);
      if (userIndex != -1) {
        _users[userIndex]['is_active'] = !currentStatus;
      }
    });

    final result = await AuthService.updateUserStatus(userId, !currentStatus);

    if (mounted) {
      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('User ${!currentStatus ? "activated" : "deactivated"}'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      } else {
        setState(() {
          final userIndex = _users.indexWhere((u) => u['id'] == userId);
          if (userIndex != -1) {
            _users[userIndex]['is_active'] = currentStatus;
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] ?? 'Failed to update user'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Color _getRoleColor(String role) {
    final colorHex = AuthService.getRoleColor(role);
    return Color(int.parse(colorHex.substring(1), radix: 16) + 0xFF000000);
  }

  String _formatSessionTimeout(int seconds) {
    if (seconds < 3600) {
      return '${(seconds / 60).round()} min';
    } else {
      final hours = (seconds / 3600).floor();
      final mins = ((seconds % 3600) / 60).round();
      if (mins == 0) return '$hours hr';
      return '${hours}hr ${mins}min';
    }
  }

  String _formatLastLogin(String? lastLogin) {
    if (lastLogin == null) return 'Never';
    try {
      final dt = DateTime.parse(lastLogin);
      final now = DateTime.now();
      final diff = now.difference(dt);

      if (diff.inMinutes < 5) return 'Now';
      if (diff.inHours < 1) return '${diff.inMinutes} min ago';
      if (diff.inHours < 24) return '${diff.inHours} hour${diff.inHours > 1 ? "s" : ""} ago';
      if (diff.inDays < 7) return '${diff.inDays} day${diff.inDays > 1 ? "s" : ""} ago';

      // Changed to a shorter format for table cell
      return '${dt.day}/${dt.month}/${dt.year.toString().substring(2)}';
    } catch (e) {
      return lastLogin;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: _loadData,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16), // Reduced outer padding from 24
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'User Management',
                        style: TextStyle(
                          fontSize: 24, // Reduced font size from 28
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 2), // Reduced spacing
                      Text(
                        'Manage users, roles, and access control',
                        style: TextStyle(
                          fontSize: 13, // Reduced font size
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: _showCreateUserDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3B82F6),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), // Reduced padding
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 18), // Reduced icon size
                    label: const Text(
                      'Add New User',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600), // Reduced font size
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16), // Reduced spacing from 24

              // Stats Cards
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      'Total Users',
                      _stats['total_users']?.toString() ?? '0',
                      Colors.blue,
                      Icons.people,
                    ),
                  ),
                  const SizedBox(width: 12), // Reduced spacing
                  Expanded(
                    child: _buildStatCard(
                      'Active Users',
                      _stats['active_users']?.toString() ?? '0',
                      Colors.green,
                      Icons.check_circle,
                    ),
                  ),
                  const SizedBox(width: 12), // Reduced spacing
                  Expanded(
                    child: _buildStatCard(
                      'Biometric Enrolled',
                      _stats['biometric_enrolled']?.toString() ?? '0',
                      Colors.purple,
                      Icons.fingerprint,
                    ),
                  ),
                  const SizedBox(width: 12), // Reduced spacing
                  Expanded(
                    child: _buildStatCard(
                      'Admins',
                      _stats['admins']?.toString() ?? '0',
                      Colors.orange,
                      Icons.admin_panel_settings,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16), // Reduced spacing from 24

              // Users Table
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10), // Reduced border radius
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    // Table Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), // Reduced vertical padding
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(10),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Expanded(flex: 2, child: Text('Name', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced font size
                          const Expanded(flex: 3, child: Text('Email', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced font size
                          const Expanded(flex: 2, child: Text('Role', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced font size
                          const Expanded(flex: 2, child: Text('Status', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced font size
                          const Expanded(flex: 2, child: Text('Bio', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced text and font size
                          const Expanded(flex: 2, child: Text('Last Login', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced font size
                          const Expanded(flex: 2, child: Text('Session', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))), // Reduced text and font size
                          const Expanded(flex: 1, child: Text('Actions', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12), textAlign: TextAlign.center)), // Reduced font size
                        ],
                      ),
                    ),

                    // Table Rows
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _users.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
                      itemBuilder: (context, index) {
                        final user = _users[index];
                        final isCurrentUser = user['id'] == _currentUser?['id'];
                        final isActive = _toBool(user['is_active']);
                        final biometricEnrolled = _toBool(user['biometric_enrolled']);

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), // Reduced padding
                          child: Row(
                            children: [
                              // Name
                              Expanded(
                                flex: 2,
                                child: Text(
                                  user['full_name'] ?? user['username'] ?? 'Unknown',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500), // Reduced font size
                                ),
                              ),

                              // Email
                              Expanded(
                                flex: 3,
                                child: Text(
                                  user['email'] ?? '',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700), // Reduced font size
                                ),
                              ),

                              // Role
                              Expanded(
                                flex: 2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), // Reduced padding
                                  decoration: BoxDecoration(
                                    color: _getRoleColor(user['role'] ?? 'viewer').withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(16), // Reduced border radius
                                    border: Border.all(color: _getRoleColor(user['role'] ?? 'viewer'), width: 1), // Reduced border width
                                  ),
                                  child: Text(
                                    AuthService.getRoleDisplayName(user['role'] ?? 'viewer'),
                                    style: TextStyle(
                                      fontSize: 10, // Reduced font size
                                      fontWeight: FontWeight.w600,
                                      color: _getRoleColor(user['role'] ?? 'viewer'),
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),

                              // Status
                              Expanded(
                                flex: 2,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), // Reduced padding
                                  decoration: BoxDecoration(
                                    color: isActive ? Colors.green.shade50 : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    isActive ? 'Active' : 'Inactive',
                                    style: TextStyle(
                                      fontSize: 10, // Reduced font size
                                      fontWeight: FontWeight.w600,
                                      color: isActive ? Colors.green.shade700 : Colors.grey.shade700,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),

                              // Biometric
                              Expanded(
                                flex: 2,
                                child: Row(
                                  children: [
                                    Icon(
                                      biometricEnrolled ? Icons.fingerprint : Icons.fingerprint_outlined,
                                      size: 16, // Reduced icon size
                                      color: biometricEnrolled ? Colors.green : Colors.grey.shade400,
                                    ),
                                    const SizedBox(width: 4), // Reduced spacing
                                    Text(
                                      biometricEnrolled ? 'Enrolled' : 'Not enrolled',
                                      style: TextStyle(
                                        fontSize: 11, // Reduced font size
                                        color: biometricEnrolled ? Colors.green.shade700 : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Last Login
                              Expanded(
                                flex: 2,
                                child: Text(
                                  _formatLastLogin(user['last_login']),
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700), // Reduced font size
                                ),
                              ),

                              // Session Timeout
                              Expanded(
                                flex: 2,
                                child: Text(
                                  _formatSessionTimeout(user['session_timeout'] ?? 3600),
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700), // Reduced font size
                                ),
                              ),

                              // Actions
                              Expanded(
                                flex: 1,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 16), // Reduced icon size
                                      onPressed: () {
                                        // TODO: Edit user
                                      },
                                      color: Colors.blue.shade700,
                                      tooltip: 'Edit',
                                    ),
                                    if (!isCurrentUser)
                                      IconButton(
                                        icon: const Icon(Icons.delete, size: 16), // Reduced icon size
                                        onPressed: () {
                                          // TODO: Delete user
                                        },
                                        color: Colors.red.shade700,
                                        tooltip: 'Delete',
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16), // Reduced padding from 20
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10), // Reduced border radius
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6), // Reduced padding
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6), // Reduced border radius
                ),
                child: Icon(icon, color: color, size: 18), // Reduced icon size
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12), // Reduced spacing
          Text(
            value,
            style: const TextStyle(
              fontSize: 24, // Reduced font size from 28
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 2), // Reduced spacing
          Text(
            title,
            style: TextStyle(
              fontSize: 12, // Reduced font size from 13
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}
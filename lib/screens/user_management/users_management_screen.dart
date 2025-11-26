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

  // Design constants
  static const primaryColor = Color(0xFF1E40AF);
  static const accentColor = Color(0xFF3B82F6);
  static const inputBorderRadius = 8.0;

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

    try {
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
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading data: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Wrapper to handle the dialog result and refresh list
  Future<void> _handleCreateUser() async {
    final success = await _showCreateUserDialog();
    if (success == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User created successfully'), backgroundColor: Colors.green),
        );
        _loadData(); // This ensures the list updates immediately
      }
    }
  }

  // Wrapper to handle the edit dialog result and refresh list
  Future<void> _handleEditUser(Map<String, dynamic> user) async {
    final success = await _showEditUserDialog(user);
    if (success == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User updated successfully'), backgroundColor: Colors.green),
        );
        _loadData(); // This ensures the list updates immediately
      }
    }
  }

  Future<bool?> _showCreateUserDialog() async {
    final formKey = GlobalKey<FormState>();
    final usernameController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final fullNameController = TextEditingController();
    String selectedRole = 'lab_tech';
    int sessionTimeout = 3600;
    bool enableBiometric = false;
    bool isSubmitting = false;

    return await showDialog<bool>(
      context: context,
      barrierDismissible: false,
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
                    _buildDialogHeader(context, 'Add New User'),
                    const Divider(height: 24, thickness: 1.0),
                    _buildTextField(fullNameController, 'Full Name', 'e.g., Jane Doe'),
                    const SizedBox(height: 14),
                    _buildTextField(emailController, 'Email Address', 'Enter email', isEmail: true),
                    const SizedBox(height: 14),
                    _buildTextField(usernameController, 'Username', 'Enter username'),
                    const SizedBox(height: 14),
                    _buildTextField(passwordController, 'Password', 'Enter password', isPassword: true),
                    const SizedBox(height: 14),
                    _buildRoleDropdown(selectedRole, (val) => setDialogState(() => selectedRole = val!)),
                    const SizedBox(height: 14),
                    _buildTimeoutDropdown(sessionTimeout, (val) => setDialogState(() => sessionTimeout = val!)),
                    const SizedBox(height: 20),
                    _buildSwitch('Enable Biometric Access', enableBiometric, (val) => setDialogState(() => enableBiometric = val)),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                              if (formKey.currentState!.validate()) {
                                setDialogState(() => isSubmitting = true);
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
                                  setDialogState(() => isSubmitting = false);
                                  if (result['success'] == true) {
                                    Navigator.pop(context, true); // Return success
                                  } else {
                                    _showErrorInDialog(context, result['error'] ?? 'Failed to create user');
                                  }
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: isSubmitting
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : const Text('Create User', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryColor,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.grey.shade300),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Cancel', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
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

  // ✅ NEW: Edit User Dialog Implementation
  Future<bool?> _showEditUserDialog(Map<String, dynamic> user) async {
    final formKey = GlobalKey<FormState>();
    final userId = user['id'];
    final usernameController = TextEditingController(text: user['username']);
    final emailController = TextEditingController(text: user['email']);
    final fullNameController = TextEditingController(text: user['full_name']);

    String selectedRole = user['role'] ?? 'viewer';
    int sessionTimeout = user['session_timeout'] ?? 3600;
    bool enableBiometric = _toBool(user['biometric_enrolled']);
    bool isSubmitting = false;

    return await showDialog<bool>(
      context: context,
      barrierDismissible: false,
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
                    _buildDialogHeader(context, 'Edit User: ${user['username']}'),
                    const Divider(height: 24, thickness: 1.0),

                    // Full Name
                    _buildTextField(fullNameController, 'Full Name', 'e.g., Jane Doe'),
                    const SizedBox(height: 14),

                    // Email
                    _buildTextField(emailController, 'Email Address', 'Enter email', isEmail: true),
                    const SizedBox(height: 14),

                    // Username (Read Only)
                    TextField(
                      controller: usernameController,
                      enabled: false, // Cannot change username
                      style: const TextStyle(fontSize: 14, color: Colors.grey),
                      decoration: InputDecoration(
                        labelText: 'Username (Cannot be changed)',
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(inputBorderRadius)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Role
                    _buildRoleDropdown(selectedRole, (val) => setDialogState(() => selectedRole = val!)),
                    const SizedBox(height: 14),

                    // Session Timeout
                    _buildTimeoutDropdown(sessionTimeout, (val) => setDialogState(() => sessionTimeout = val!)),
                    const SizedBox(height: 20),

                    // Biometric
                    _buildSwitch('Biometric Access Enrolled', enableBiometric, (val) => setDialogState(() => enableBiometric = val)),
                    const SizedBox(height: 24),

                    // Buttons
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                              if (formKey.currentState!.validate()) {
                                setDialogState(() => isSubmitting = true);

                                // Call Update API
                                final result = await AuthService.updateUser(
                                  userId: userId,
                                  email: emailController.text,
                                  role: selectedRole,
                                  fullName: fullNameController.text.isEmpty ? null : fullNameController.text,
                                  sessionTimeout: sessionTimeout,
                                  biometricEnrolled: enableBiometric,
                                );

                                if (mounted) {
                                  setDialogState(() => isSubmitting = false);
                                  if (result['success'] == true) {
                                    Navigator.pop(context, true); // Return success
                                  } else {
                                    _showErrorInDialog(context, result['error'] ?? 'Failed to update user');
                                  }
                                }
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: isSubmitting
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : const Text('Save Changes', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryColor,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.grey.shade300),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Cancel', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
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

  // --- Helper Methods for Dialog Widgets to reduce code duplication ---

  Widget _buildDialogHeader(BuildContext context, String title) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: primaryColor)),
        IconButton(
          onPressed: () => Navigator.pop(context, false),
          icon: const Icon(Icons.close, size: 20),
          color: Colors.grey.shade600,
        ),
      ],
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, String hint, {bool isEmail = false, bool isPassword = false}) {
    return TextFormField(
      controller: controller,
      style: const TextStyle(fontSize: 14),
      obscureText: isPassword,
      keyboardType: isEmail ? TextInputType.emailAddress : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        hintText: hint,
        hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
        filled: true,
        fillColor: Colors.grey.shade50,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(inputBorderRadius), borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(inputBorderRadius), borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(inputBorderRadius), borderSide: const BorderSide(color: accentColor, width: 2)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      validator: (v) {
        if (v?.isEmpty ?? true) return '$label is required';
        if (isEmail && !v!.contains('@')) return 'Invalid email format';
        if (isPassword && v!.length < 6) return 'Password must be at least 6 chars';
        return null;
      },
    );
  }

  Widget _buildRoleDropdown(String value, void Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
      style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Role',
        filled: true,
        fillColor: Colors.grey.shade50,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(inputBorderRadius)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      items: const [
        DropdownMenuItem(value: 'admin', child: Text('Admin')),
        DropdownMenuItem(value: 'lab_tech', child: Text('Lab Tech')),
        DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
      ],
      onChanged: onChanged,
    );
  }

  Widget _buildTimeoutDropdown(int value, void Function(int?) onChanged) {
    return DropdownButtonFormField<int>(
      value: value,
      style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Session Timeout',
        filled: true,
        fillColor: Colors.grey.shade50,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(inputBorderRadius)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      items: const [
        DropdownMenuItem(value: 1800, child: Text('30 minutes')),
        DropdownMenuItem(value: 3600, child: Text('1 hour')),
        DropdownMenuItem(value: 7200, child: Text('2 hours')),
        DropdownMenuItem(value: 14400, child: Text('4 hours')),
      ],
      onChanged: onChanged,
    );
  }

  Widget _buildSwitch(String label, bool value, void Function(bool) onChanged) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: primaryColor)),
        Switch(value: value, onChanged: onChanged, activeColor: accentColor),
      ],
    );
  }

  void _showErrorInDialog(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.red));
  }

  // --- End Helper Methods ---

  Future<void> _toggleUserStatus(int userId, bool currentStatus) async {
    // Optimistic UI update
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
            duration: const Duration(seconds: 1),
          ),
        );
        _loadData(); // Re-fetch to ensure sync with stats
      } else {
        // Revert on failure
        setState(() {
          final userIndex = _users.indexWhere((u) => u['id'] == userId);
          if (userIndex != -1) {
            _users[userIndex]['is_active'] = currentStatus;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result['error'] ?? 'Failed to update user'), backgroundColor: Colors.red),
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
          padding: const EdgeInsets.all(16),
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
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Manage users, roles, and access control',
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: _handleCreateUser, // ✅ Calls the wrapper
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF3B82F6),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add New User', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Stats Cards
              Row(
                children: [
                  Expanded(child: _buildStatCard('Total Users', _stats['total_users']?.toString() ?? '0', Colors.blue, Icons.people)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildStatCard('Active Users', _stats['active_users']?.toString() ?? '0', Colors.green, Icons.check_circle)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildStatCard('Biometric Enrolled', _stats['biometric_enrolled']?.toString() ?? '0', Colors.purple, Icons.fingerprint)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildStatCard('Admins', _stats['admins']?.toString() ?? '0', Colors.orange, Icons.admin_panel_settings)),
                ],
              ),
              const SizedBox(height: 16),

              // Users Table
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    // Table Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                      ),
                      child: Row(
                        children: [
                          const Expanded(flex: 2, child: Text('Name', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 3, child: Text('Email', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 2, child: Text('Role', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 2, child: Text('Status', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 2, child: Text('Bio', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 2, child: Text('Last Login', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 2, child: Text('Session', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                          const Expanded(flex: 1, child: Text('Actions', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12), textAlign: TextAlign.center)),
                        ],
                      ),
                    ),

                    // Table Rows
                    _users.isEmpty
                        ? Padding(padding: const EdgeInsets.all(20), child: Text("No users found.", style: TextStyle(color: Colors.grey.shade500)))
                        : ListView.separated(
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
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              // Name
                              Expanded(
                                flex: 2,
                                child: Text(
                                  user['full_name'] ?? user['username'] ?? 'Unknown',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                                ),
                              ),

                              // Email
                              Expanded(
                                flex: 3,
                                child: Text(user['email'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                              ),

                              // Role
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _getRoleColor(user['role'] ?? 'viewer').withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: _getRoleColor(user['role'] ?? 'viewer'), width: 1),
                                    ),
                                    child: Text(
                                      AuthService.getRoleDisplayName(user['role'] ?? 'viewer'),
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _getRoleColor(user['role'] ?? 'viewer')),
                                    ),
                                  ),
                                ),
                              ),

                              // Status
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: GestureDetector(
                                    onTap: isCurrentUser ? null : () => _toggleUserStatus(user['id'], isActive),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isActive ? Colors.green.shade50 : Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: isActive ? Colors.green.shade200 : Colors.grey.shade300),
                                      ),
                                      child: Text(
                                        isActive ? 'Active' : 'Inactive',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: isActive ? Colors.green.shade700 : Colors.grey.shade700),
                                      ),
                                    ),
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
                                      size: 16,
                                      color: biometricEnrolled ? Colors.green : Colors.grey.shade400,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      biometricEnrolled ? 'Enrolled' : 'Not enrolled',
                                      style: TextStyle(fontSize: 11, color: biometricEnrolled ? Colors.green.shade700 : Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),

                              // Last Login
                              Expanded(
                                flex: 2,
                                child: Text(_formatLastLogin(user['last_login']), style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                              ),

                              // Session Timeout
                              Expanded(
                                flex: 2,
                                child: Text(_formatSessionTimeout(user['session_timeout'] ?? 3600), style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                              ),

                              // Actions
                              Expanded(
                                flex: 1,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 16),
                                      onPressed: () => _handleEditUser(user), // ✅ Trigger Edit
                                      color: Colors.blue.shade700,
                                      tooltip: 'Edit',
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                    if (!isCurrentUser) ...[
                                      const SizedBox(width: 12),
                                      IconButton(
                                        icon: const Icon(Icons.delete, size: 16),
                                        onPressed: () async {
                                          // Simple delete confirmation
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: const Text('Delete User'),
                                              content: Text('Are you sure you want to delete ${user['username']}?'),
                                              actions: [
                                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            final res = await AuthService.deleteUser(user['id']);
                                            if (res['success'] == true) {
                                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User deleted'), backgroundColor: Colors.green));
                                              _loadData();
                                            } else {
                                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Delete failed'), backgroundColor: Colors.red));
                                            }
                                          }
                                        },
                                        color: Colors.red.shade700,
                                        tooltip: 'Delete',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                      ),
                                    ]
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                child: Icon(icon, color: color, size: 18),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
          const SizedBox(height: 2),
          Text(title, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ],
      ),
    );
  }
}
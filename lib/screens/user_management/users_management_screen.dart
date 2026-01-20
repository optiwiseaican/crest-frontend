import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import '../../services/auth_service.dart';

const Color kLiquidPrimary = Color(0xFF2563EB);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF334155);

class MeshGradientBackground extends StatelessWidget {
  const MeshGradientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Color(0xFFF8FAFC)),
      child: Stack(
        children: [
          _buildOrb(
            top: -100,
            left: -100,
            color: Colors.blue.shade200,
            size: 600,
            opacity: 0.12,
          ),
          _buildOrb(
            bottom: -100,
            right: -100,
            color: Colors.purple.shade200,
            size: 700,
            opacity: 0.12,
          ),
          _buildOrb(
            top: MediaQuery.of(context).size.height * 0.4,
            left: MediaQuery.of(context).size.width * 0.3,
            color: Colors.cyan.shade100,
            size: 400,
            opacity: 0.15,
          ),
        ],
      ),
    );
  }

  Widget _buildOrb({
    double? top,
    double? bottom,
    double? left,
    double? right,
    required Color color,
    required double size,
    required double opacity,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(opacity), Colors.transparent],
            radius: 0.6,
          ),
        ),
      ),
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double surfaceOpacity;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 16,
    this.surfaceOpacity = 0.65,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.85),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: Colors.white.withOpacity(0.6), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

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

  Color _getRoleColor(String role) {
    final colorHex = AuthService.getRoleColor(role);
    try {
      return Color(int.parse(colorHex.substring(1), radix: 16) + 0xFF000000);
    } catch (e) {
      return Colors.grey;
    }
  }

  String _formatSessionTimeout(int seconds) {
    if (seconds < 3600) return '${(seconds / 60).round()} min';
    final hours = (seconds / 3600).floor();
    final mins = ((seconds % 3600) / 60).round();
    return mins == 0 ? '$hours hr' : '${hours}hr ${mins}min';
  }

  String _formatLastLogin(String? lastLogin) {
    if (lastLogin == null) return 'Never';
    try {
      final dt = DateTime.parse(lastLogin);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 5) return 'Now';
      if (diff.inHours < 1) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      return '${dt.day}/${dt.month}/${dt.year.toString().substring(2)}';
    } catch (e) {
      return 'Unknown';
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        AuthService.getCurrentUser(),
        AuthService.getAllUsers(),
        AuthService.getUserStats(),
      ]);

      if (mounted) {
        setState(() {
          _currentUser = results[0] as Map<String, dynamic>?;
          _users = results[1] as List<Map<String, dynamic>>;
          _stats = results[2] as Map<String, int>;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleUserStatus(int userId, bool currentStatus) async {
    final result = await AuthService.updateUserStatus(userId, !currentStatus);
    if (mounted && result['success'] == true) {
      _loadData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('User ${!currentStatus ? "activated" : "deactivated"}'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          width: 300,
        ),
      );
    }
  }

  Future<void> _handleCreateUser() async {
    final success = await _showCreateUserDialog();
    if (success == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('User created'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            width: 200,
          ),
        );
        _loadData();
      }
    }
  }

  Future<void> _handleEditUser(Map<String, dynamic> user) async {
    final success = await _showEditUserDialog(user);
    if (success == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('User updated'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            width: 200,
          ),
        );
        _loadData();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: MeshGradientBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'User Management',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: kTextDark,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Manage access, roles and security',
                            style: TextStyle(fontSize: 13, color: kTextLight),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        onPressed: _handleCreateUser,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text(
                          'Add User',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kLiquidPrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 4,
                          shadowColor: kLiquidPrimary.withOpacity(0.4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 90,
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildStatCard(
                            'Total Users',
                            _stats['total_users']?.toString() ?? '0',
                            Colors.blue,
                            Icons.group_rounded,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildStatCard(
                            'Active',
                            _stats['active_users']?.toString() ?? '0',
                            Colors.green,
                            Icons.check_circle_rounded,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildStatCard(
                            'Biometric',
                            _stats['biometric_enrolled']?.toString() ?? '0',
                            Colors.purple,
                            Icons.fingerprint_rounded,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildStatCard(
                            'Admins',
                            _stats['admins']?.toString() ?? '0',
                            Colors.orange,
                            Icons.admin_panel_settings_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: GlassContainer(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: kTextLight.withOpacity(0.2),
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: _buildHeaderText('User Profile'),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: _buildHeaderText('Email'),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: _buildHeaderText('Role'),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: _buildHeaderText('Status'),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: _buildHeaderText('Session'),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: _buildHeaderText('Last Login'),
                                ),
                                Expanded(
                                  flex: 1,
                                  child: Center(
                                    child: _buildHeaderText('Action'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _isLoading
                                ? const Center(
                              child: CircularProgressIndicator(),
                            )
                                : _users.isEmpty
                                ? Center(
                              child: Text(
                                "No users found",
                                style: TextStyle(
                                  color: kTextLight.withOpacity(0.6),
                                ),
                              ),
                            )
                                : ListView.separated(
                              padding: EdgeInsets.zero,
                              itemCount: _users.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                color: kTextLight.withOpacity(0.1),
                              ),
                              itemBuilder: (context, index) =>
                                  _buildUserRow(_users[index]),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderText(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: kTextDark.withOpacity(0.6),
      ),
    );
  }

  Widget _buildStatCard(
      String title,
      String value,
      Color color,
      IconData icon,
      ) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      surfaceOpacity: 0.7,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kTextDark,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  color: kTextLight,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUserRow(Map<String, dynamic> user) {
    final isActive = _toBool(user['is_active']);
    final isCurrentUser = user['id'] == _currentUser?['id'];
    final biometricEnrolled = _toBool(user['biometric_enrolled']);
    final roleColor = _getRoleColor(user['role'] ?? 'viewer');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.grey.shade200,
                  child: Text(
                    (user['username']?[0] ?? 'U').toUpperCase(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: kTextDark,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    user['full_name'] ?? user['username'],
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: kTextDark,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              user['email'] ?? '-',
              style: const TextStyle(fontSize: 12, color: kTextLight),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: roleColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: roleColor.withOpacity(0.3)),
                ),
                child: Text(
                  AuthService.getRoleDisplayName(user['role'] ?? 'viewer'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: roleColor,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: isCurrentUser
                    ? null
                    : () => _toggleUserStatus(user['id'], isActive),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.green.withOpacity(0.1)
                        : Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isActive
                          ? Colors.green.withOpacity(0.3)
                          : Colors.red.withOpacity(0.3),
                    ),
                  ),
                  child: Text(
                    isActive ? 'Active' : 'Inactive',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isActive ? Colors.green : Colors.red,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _formatSessionTimeout(user['session_timeout'] ?? 3600),
              style: const TextStyle(fontSize: 12, color: kTextLight),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _formatLastLogin(user['last_login']),
              style: const TextStyle(fontSize: 12, color: kTextLight),
            ),
          ),
          Expanded(
            flex: 1,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                InkWell(
                  onTap: () => _handleEditUser(user),
                  child: Icon(
                    Icons.edit_rounded,
                    size: 16,
                    color: kLiquidPrimary.withOpacity(0.8),
                  ),
                ),
                if (!isCurrentUser) ...[
                  const SizedBox(width: 12),
                  InkWell(
                    onTap: () => _confirmDelete(user),
                    child: Icon(
                      Icons.delete_rounded,
                      size: 16,
                      color: Colors.red.withOpacity(0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(Map<String, dynamic> user) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete User'),
        content: Text('Are you sure you want to delete ${user['username']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final res = await AuthService.deleteUser(user['id']);
      if (res['success'] == true) {
        _loadData();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('User deleted'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            width: 200,
          ),
        );
      }
    }
  }

  Future<bool?> _showCreateUserDialog() async {
    final usernameC = TextEditingController();
    final emailC = TextEditingController();
    final passC = TextEditingController();
    final nameC = TextEditingController();
    String role = 'lab_tech';
    int timeout = 3600;
    bool bio = false;
    final formKey = GlobalKey<FormState>();

    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            'Add New User',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OnscreenKeyboardTextFormField(
                      controller: nameC,
                      decoration: _buildInputDecoration('Full Name', Icons.person_outline),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    OnscreenKeyboardTextFormField(
                      controller: emailC,
                      keyboardType: TextInputType.emailAddress,
                      decoration: _buildInputDecoration('Email', Icons.email_outlined),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    OnscreenKeyboardTextFormField(
                      controller: usernameC,
                      decoration: _buildInputDecoration('Username', Icons.badge_outlined),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    OnscreenKeyboardTextFormField(
                      controller: passC,
                      obscureText: true,
                      decoration: _buildInputDecoration('Password', Icons.lock_outline),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: role,
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Admin')),
                        DropdownMenuItem(value: 'lab_tech', child: Text('Lab Tech')),
                        DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
                      ],
                      onChanged: (v) => setState(() => role = v!),
                      decoration: InputDecoration(
                        labelText: 'Role',
                        prefixIcon: const Icon(Icons.security, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300, width: 1),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: timeout,
                      items: const [
                        // UPDATED: Added 2 minutes (120 seconds) option
                        DropdownMenuItem(value: 120, child: Text('2 minutes')),
                        DropdownMenuItem(value: 900, child: Text('15 minutes')),
                        DropdownMenuItem(value: 1800, child: Text('30 minutes')),
                        DropdownMenuItem(value: 3600, child: Text('1 hour')),
                        DropdownMenuItem(value: 7200, child: Text('2 hours')),
                        DropdownMenuItem(value: 14400, child: Text('4 hours')),
                        DropdownMenuItem(value: 28800, child: Text('8 hours')),
                      ],
                      onChanged: (v) => setState(() => timeout = v!),
                      decoration: InputDecoration(
                        labelText: 'Session Timeout',
                        prefixIcon: const Icon(Icons.timer, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300, width: 1),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Enable Biometric'),
                      value: bio,
                      onChanged: (v) => setState(() => bio = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: kTextLight)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final res = await AuthService.createUser(
                    username: usernameC.text,
                    email: emailC.text,
                    password: passC.text,
                    role: role,
                    fullName: nameC.text,
                    sessionTimeout: timeout,
                    enableBiometric: bio,
                  );
                  if (res['success'] == true) Navigator.pop(ctx, true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: kLiquidPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _showEditUserDialog(Map<String, dynamic> user) async {
    final nameC = TextEditingController(text: user['full_name']);
    String role = user['role'] ?? 'viewer';
    int timeout = user['session_timeout'] ?? 3600;
    bool bio = _toBool(user['biometric_enrolled']);
    bool isActive = _toBool(user['is_active']);
    final formKey = GlobalKey<FormState>();

    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Edit ${user['username']}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Read-only Username field
                    TextFormField(
                      initialValue: user['username'],
                      enabled: false,
                      decoration: _buildInputDecoration('Username', Icons.badge_outlined).copyWith(
                        filled: true,
                        fillColor: Colors.grey.shade100,
                      ),
                      style: TextStyle(
                        color: kTextLight.withOpacity(0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OnscreenKeyboardTextFormField(
                      controller: nameC,
                      decoration: _buildInputDecoration('Full Name', Icons.person_outline),
                      validator: (v) => v!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    // Read-only Email field
                    TextFormField(
                      initialValue: user['email'],
                      enabled: false,
                      decoration: _buildInputDecoration('Email', Icons.email_outlined).copyWith(
                        filled: true,
                        fillColor: Colors.grey.shade100,
                      ),
                      style: TextStyle(
                        color: kTextLight.withOpacity(0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: role,
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Admin')),
                        DropdownMenuItem(value: 'lab_tech', child: Text('Lab Tech')),
                        DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
                      ],
                      onChanged: (v) => setState(() => role = v!),
                      decoration: InputDecoration(
                        labelText: 'Role',
                        prefixIcon: const Icon(Icons.security, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300, width: 1),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: timeout,
                      items: const [
                        // UPDATED: Added 2 minutes (120 seconds) option
                        DropdownMenuItem(value: 120, child: Text('2 minutes')),
                        DropdownMenuItem(value: 900, child: Text('15 minutes')),
                        DropdownMenuItem(value: 1800, child: Text('30 minutes')),
                        DropdownMenuItem(value: 3600, child: Text('1 hour')),
                        DropdownMenuItem(value: 7200, child: Text('2 hours')),
                        DropdownMenuItem(value: 14400, child: Text('4 hours')),
                        DropdownMenuItem(value: 28800, child: Text('8 hours')),
                      ],
                      onChanged: (v) => setState(() => timeout = v!),
                      decoration: InputDecoration(
                        labelText: 'Session Timeout',
                        prefixIcon: const Icon(Icons.timer, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300, width: 1),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // User Status Toggle
                    SwitchListTile(
                      title: Row(
                        children: [
                          const Text('User Status'),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isActive 
                                  ? Colors.green.withOpacity(0.1) 
                                  : Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: isActive 
                                    ? Colors.green.withOpacity(0.3) 
                                    : Colors.red.withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              isActive ? 'Active' : 'Inactive',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isActive ? Colors.green : Colors.red,
                              ),
                            ),
                          ),
                        ],
                      ),
                      value: isActive,
                      onChanged: (v) => setState(() => isActive = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      title: const Text('Enable Biometric'),
                      value: bio,
                      onChanged: (v) => setState(() => bio = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: kTextLight)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final res = await AuthService.updateUser(
                    userId: user['id'],
                    role: role,
                    fullName: nameC.text,
                    sessionTimeout: timeout,
                    biometricEnrolled: bio,
                    isActive: isActive,
                  );
                  if (res['success'] == true) Navigator.pop(ctx, true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: kLiquidPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20, color: kTextLight),
      filled: true,
      fillColor: Colors.grey.shade50,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kLiquidPrimary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }
}
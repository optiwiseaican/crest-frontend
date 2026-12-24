import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/role_service.dart';
import '../../utils/app_log.dart';
import '../../utils/json_parse.dart';
import '../../utils/validators.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';

/// A role the user form can assign.
class RoleOption {
  final String name;
  final String label;

  const RoleOption(this.name, this.label);
}

/// Width of the actions column: edit, reset password, delete, account lock.
const double _kActionsWidth = 172;

const String kBadgeLocked = 'Locked';
const String kBadgePasswordExpired = 'Password expired';
const String kBadgeMustChangePassword = 'Must change password';

/// Account-state badges of a user from the users API, in display order.
List<String> userAccountBadges(Map<String, dynamic> user) => [
      if (parseBool(user['is_locked'])) kBadgeLocked,
      if (parseBool(user['password_expired'])) kBadgePasswordExpired,
      if (parseBool(user['must_change_password'])) kBadgeMustChangePassword,
    ];

/// What a badge means for this user, shown as its tooltip.
String userBadgeTooltip(String badge, Map<String, dynamic> user) {
  switch (badge) {
    case kBadgeLocked:
      final attempts = parseInt(user['failed_login_attempts']);
      final until = parseDateTime(user['locked_until']);
      final parts = [
        if (attempts > 0) '$attempts failed login ${attempts == 1 ? 'attempt' : 'attempts'}',
        if (until != null) 'locked until ${formatLockTime(until)}',
      ];
      return parts.isEmpty ? 'This account is locked' : 'Locked: ${parts.join(', ')}';
    case kBadgePasswordExpired:
      return 'The password has expired and must be changed or reset';
    case kBadgeMustChangePassword:
      return 'A new password must be chosen at next login';
    default:
      return badge;
  }
}

/// "31/01/2026 14:05".
String formatLockTime(DateTime at) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(at.day)}/${two(at.month)}/${at.year} ${two(at.hour)}:${two(at.minute)}';
}

/// "account_locked" -> "Account locked".
String lockEventLabel(String eventType) {
  final words = eventType.trim().replaceAll('_', ' ');
  if (words.isEmpty) return 'Event';
  return words[0].toUpperCase() + words.substring(1);
}

/// Session timeouts offered in the user form, in seconds.
const List<int> kSessionTimeoutChoices = [120, 900, 1800, 3600, 7200, 14400, 28800];

String formatSessionTimeout(int seconds) {
  if (seconds < 60) return '$seconds s';
  if (seconds < 3600) return '${(seconds / 60).round()} min';
  final hours = seconds ~/ 3600;
  final minutes = ((seconds % 3600) / 60).round();
  return minutes == 0 ? '$hours hr' : '$hours hr $minutes min';
}

/// User administration. Needs `manage_users`; the backend enforces it.
/// Shown inside the dashboard shell, so it builds no Scaffold of its own.
class UsersManagementScreen extends StatefulWidget {
  const UsersManagementScreen({super.key});

  @override
  State<UsersManagementScreen> createState() => _UsersManagementScreenState();
}

class _UsersManagementScreenState extends State<UsersManagementScreen> {
  List<Map<String, dynamic>> _users = const [];
  Map<String, int> _stats = const {};
  List<RoleOption> _roles = const [];
  bool _isLoading = true;
  String? _loadError;
  final Set<int> _busyUserIds = {};

  int? get _currentUserId => AuthService.currentUserId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final users = await AuthService.getAllUsers();
      final stats = await AuthService.getUserStats();
      final roles = await _loadRoles(users);
      if (!mounted) return;
      setState(() {
        _users = users;
        _stats = stats;
        _roles = roles;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.userMessage;
      });
    }
  }

  /// Roles from the roles API. A user who may manage users but not roles gets
  /// 403 there; they can still assign the roles already in use plus the
  /// built-in ones.
  Future<List<RoleOption>> _loadRoles(List<Map<String, dynamic>> users) async {
    try {
      final roles = await RoleService.getAllRoles();
      final active = [
        for (final role in roles)
          if (role.isActive) RoleOption(role.name, role.displayName),
      ];
      if (active.isNotEmpty) return active;
    } on ApiException catch (e) {
      if (!e.isForbidden) AppLog.w('Could not load roles', e.statusCode);
    }

    final names = <String>{'admin', 'lab_manager', 'viewer'};
    for (final user in users) {
      final role = parseStringOrNull(user['role']);
      if (role != null) names.add(role);
    }
    return [for (final name in names) RoleOption(name, AuthService.getRoleDisplayName(name))];
  }

  String _roleLabel(Map<String, dynamic> user) =>
      parseStringOrNull(user['role_display_name']) ??
      AuthService.getRoleDisplayName(parseStringOrNull(user['role']));

  Color _roleColor(String? role) {
    final hex = AuthService.getRoleColor(role);
    final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return value == null ? AppColors.textMedium : Color(0xFF000000 | value);
  }

  String _formatLastLogin(dynamic lastLogin) {
    final at = parseDateTime(lastLogin);
    if (at == null) return 'Never';
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 5) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)}/${at.year}';
  }

  String _displayName(Map<String, dynamic> user) =>
      parseStringOrNull(user['full_name']) ?? parseStringOrNull(user['username']) ?? 'User';

  Future<void> _setUserActive(Map<String, dynamic> user, bool active) async {
    final id = parseIntOrNull(user['id']);
    if (id == null || _busyUserIds.contains(id)) return;

    final name = _displayName(user);
    final reason = await ReasonDialog.show(
      context,
      title: active ? 'Reactivate $name' : 'Deactivate $name',
      message: active
          ? '$name will be able to log in again. Explain why.'
          : '$name will be signed out and can no longer log in. Explain why.',
      confirmLabel: active ? 'Reactivate' : 'Deactivate',
    );
    if (reason == null || !mounted) return;

    setState(() => _busyUserIds.add(id));
    final result = await AuthService.updateUserStatus(id, active, reason: reason);
    if (!mounted) return;
    setState(() => _busyUserIds.remove(id));

    if (result['success'] == true) {
      AppSnack.success(context, '${_displayName(user)} ${active ? 'activated' : 'deactivated'}');
      await _loadData();
    } else {
      AppSnack.error(context, _errorOf(result, 'The status could not be changed.'));
    }
  }

  String _errorOf(Map<String, dynamic> result, String fallback) {
    final message = result['error']?.toString().trim() ?? '';
    return message.isEmpty ? fallback : message;
  }

  Future<void> _createUser() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UserFormDialog(roles: _roles),
    );
    if (created == true && mounted) {
      AppSnack.success(context, 'User created. They must set a new password at first login.');
      await _loadData();
    }
  }

  Future<void> _editUser(Map<String, dynamic> user) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UserFormDialog(
        roles: _roles,
        user: user,
        isSelf: parseIntOrNull(user['id']) == _currentUserId,
      ),
    );
    if (updated == true && mounted) {
      AppSnack.success(context, 'User updated');
      await _loadData();
    }
  }

  Future<void> _resetPassword(Map<String, dynamic> user) async {
    final id = parseIntOrNull(user['id']);
    if (id == null) return;
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ResetPasswordDialog(userId: id, userName: _displayName(user)),
    );
    if (done == true && mounted) {
      AppSnack.success(
        context,
        'Password reset. ${_displayName(user)} must choose a new one at next login.',
      );
      await _loadData();
    }
  }

  Future<void> _unlockUser(Map<String, dynamic> user) async {
    final id = parseIntOrNull(user['id']);
    if (id == null || _busyUserIds.contains(id)) return;
    final name = _displayName(user);

    final reason = await ReasonDialog.show(
      context,
      title: 'Unlock $name',
      message: 'The lock is removed and the failed-login counter is reset. '
          'Explain why this account is being unlocked.',
      confirmLabel: 'Unlock',
    );
    if (reason == null || !mounted) return;

    setState(() => _busyUserIds.add(id));
    try {
      await AuthService.unlockUser(id, reason);
      if (!mounted) return;
      AppSnack.success(context, '$name unlocked');
    } on ApiException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _busyUserIds.remove(id));
    }
    // Also after a failure: 409 means the lock is already gone.
    if (mounted) await _loadData();
  }

  Future<void> _showLockHistory(Map<String, dynamic> user) async {
    final id = parseIntOrNull(user['id']);
    if (id == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _LockHistoryDialog(userId: id, userName: _displayName(user)),
    );
  }

  Future<void> _deleteUser(Map<String, dynamic> user) async {
    final id = parseIntOrNull(user['id']);
    if (id == null) return;
    final name = _displayName(user);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete user'),
        content: Text('Delete $name? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final result = await AuthService.deleteUser(id);
    if (!mounted) return;

    if (result['success'] == true) {
      AppSnack.success(context, '$name deleted');
      await _loadData();
      return;
    }

    final message = _errorOf(result, 'The user could not be deleted.');
    // A user with recorded activity must be kept for the audit trail.
    if (result['status'] == 409 && parseBool(user['is_active'])) {
      final deactivate = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cannot delete this user'),
          content: Text('$message\n\nDeactivate $name now? They will no longer be able to log in.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Deactivate')),
          ],
        ),
      );
      if (deactivate == true && mounted) await _setUserActive(user, false);
    } else {
      AppSnack.error(context, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 420 || constraints.maxWidth < 700;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(compact),
            SizedBox(height: compact ? 8 : 16),
            if (!compact) ...[
              SizedBox(height: 72, child: _buildStats()),
              const SizedBox(height: 16),
            ],
            Expanded(child: _buildTable(compact)),
          ],
        );
      },
    );
  }

  Widget _buildHeader(bool compact) {
    return Row(
      children: [
        Expanded(
          child: Text(
            compact
                ? '${_stats['total_users'] ?? 0} users, ${_stats['active_users'] ?? 0} active, '
                    '${_stats['admins'] ?? 0} admins'
                : 'Manage access, roles and security',
            style: const TextStyle(fontSize: 13, color: AppColors.textMedium),
          ),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _isLoading ? null : _loadData,
          icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
        ),
        const SizedBox(width: 4),
        ElevatedButton.icon(
          onPressed: _isLoading || _loadError != null ? null : _createUser,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add User', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: 0,
          ),
        ),
      ],
    );
  }

  Widget _buildStats() {
    return Row(
      children: [
        Expanded(
          child: _statCard('Total Users', _stats['total_users'], AppColors.primary, Icons.group_rounded),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _statCard(
              'Active', _stats['active_users'], AppColors.success, Icons.check_circle_rounded),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _statCard(
              'Admins', _stats['admins'], AppColors.warning, Icons.admin_panel_settings_rounded),
        ),
      ],
    );
  }

  Widget _statCard(String title, int? value, Color color, IconData icon) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 16,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value?.toString() ?? '--',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMedium,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTable(bool compact) {
    final Widget body;
    if (_isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_loadError != null) {
      body = ErrorRetry(message: _loadError!, onRetry: _loadData);
    } else if (_users.isEmpty) {
      body = const EmptyState(icon: Icons.group_off_rounded, message: 'No users found');
    } else {
      body = ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: _users.length,
        separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
        itemBuilder: (context, index) => _buildUserRow(_users[index], compact),
      );
    }

    return GlassContainer(
      padding: EdgeInsets.zero,
      borderRadius: 16,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(flex: 3, child: _headerText('User')),
                if (!compact) Expanded(flex: 3, child: _headerText('Email')),
                Expanded(flex: 2, child: _headerText('Role')),
                Expanded(flex: 2, child: _headerText('Status')),
                Expanded(flex: 2, child: _headerText('Session')),
                if (!compact) Expanded(flex: 2, child: _headerText('Last Login')),
                const SizedBox(
                    width: _kActionsWidth, child: Center(child: _HeaderLabel('Actions'))),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _headerText(String text) => _HeaderLabel(text);

  Widget _buildUserRow(Map<String, dynamic> user, bool compact) {
    final id = parseIntOrNull(user['id']);
    final isActive = parseBool(user['is_active']);
    final isSelf = id != null && id == _currentUserId;
    final busy = id != null && _busyUserIds.contains(id);
    final name = _displayName(user);
    final roleColor = _roleColor(parseStringOrNull(user['role']));
    final statusColor = isActive ? AppColors.success : AppColors.error;
    final timeout = parseIntOrNull(user['session_timeout']);
    final isLocked = parseBool(user['is_locked']);
    final badges = userAccountBadges(user);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: AppColors.selected,
                  child: Text(
                    name.characters.first.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isSelf ? '$name (you)' : name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        parseString(user['username']),
                        style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!compact)
            Expanded(
              flex: 3,
              child: Text(
                parseStringOrNull(user['email']) ?? '-',
                style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Expanded(
            flex: 2,
            child: Align(alignment: Alignment.centerLeft, child: _chip(_roleLabel(user), roleColor)),
          ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: isSelf
                      ? 'You cannot change your own status'
                      : (isActive ? 'Tap to deactivate' : 'Tap to activate'),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: isSelf || busy ? null : () => _setUserActive(user, !isActive),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : _chip(isActive ? 'Active' : 'Inactive', statusColor),
                    ),
                  ),
                ),
                if (badges.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final badge in badges)
                          Tooltip(
                            message: userBadgeTooltip(badge, user),
                            child: _chip(
                              badge,
                              badge == kBadgeMustChangePassword
                                  ? AppColors.warning
                                  : AppColors.error,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              timeout == null ? '-' : formatSessionTimeout(timeout),
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          ),
          if (!compact)
            Expanded(
              flex: 2,
              child: Text(
                _formatLastLogin(user['last_login']),
                style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
            ),
          SizedBox(
            width: _kActionsWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _actionIcon(Icons.edit_rounded, 'Edit', AppColors.accent, () => _editUser(user)),
                _actionIcon(
                  Icons.key_rounded,
                  'Reset password',
                  AppColors.warning,
                  isSelf ? null : () => _resetPassword(user),
                ),
                _actionIcon(
                  Icons.delete_rounded,
                  'Delete',
                  AppColors.error,
                  isSelf ? null : () => _deleteUser(user),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Account lock',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 180),
                  icon: Icon(
                    isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 18,
                    color: isLocked ? AppColors.error : AppColors.textMedium,
                  ),
                  onSelected: (choice) =>
                      choice == 'unlock' ? _unlockUser(user) : _showLockHistory(user),
                  itemBuilder: (_) => [
                    if (isLocked)
                      const PopupMenuItem(value: 'unlock', child: Text('Unlock')),
                    const PopupMenuItem(value: 'history', child: Text('Lock history')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Widget _actionIcon(IconData icon, String tooltip, Color color, VoidCallback? onTap) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      icon: Icon(icon, size: 18, color: onTap == null ? AppColors.textLight : color),
    );
  }
}

class _HeaderLabel extends StatelessWidget {
  final String text;

  const _HeaderLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textMedium,
        ),
      );
}

/// Create (no [user]) or edit a user. Pops `true` when something was saved.
class UserFormDialog extends StatefulWidget {
  final List<RoleOption> roles;
  final Map<String, dynamic>? user;

  /// Editing your own account: role and status cannot be changed.
  final bool isSelf;

  const UserFormDialog({super.key, required this.roles, this.user, this.isSelf = false});

  @override
  State<UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<UserFormDialog> {
  late final TextEditingController _username;
  late final TextEditingController _fullName;
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _reason = TextEditingController();

  /// The password rules in force, shown under the password field.
  String? _passwordRules;

  late String? _role;
  late int _timeout;
  late bool _isActive;

  late final String _initialFullName;
  late final String _initialEmail;
  late final String? _initialRole;
  late final int _initialTimeout;
  late final bool _initialActive;

  final Map<String, String?> _errors = {};
  String? _submitError;
  bool _saving = false;
  bool _obscure = true;

  bool get _isEdit => widget.user != null;

  @override
  void initState() {
    super.initState();
    final user = widget.user ?? const <String, dynamic>{};
    _initialFullName = parseString(user['full_name']);
    _initialEmail = parseString(user['email']);
    _initialRole = parseStringOrNull(user['role']) ?? (_isEdit ? null : _defaultRole());
    _initialTimeout = parseInt(user['session_timeout'], fallback: 3600);
    _initialActive = parseBool(user['is_active'], fallback: true);

    _username = TextEditingController(text: parseString(user['username']));
    _fullName = TextEditingController(text: _initialFullName);
    _email = TextEditingController(text: _initialEmail);
    _role = _initialRole;
    _timeout = _initialTimeout;
    _isActive = _initialActive;
    if (!_isEdit) _loadPasswordRules();
  }

  Future<void> _loadPasswordRules() async {
    final rules = await AuthService.getPasswordPolicyDescription();
    if (mounted && rules != null) setState(() => _passwordRules = rules);
  }

  String? _defaultRole() {
    for (final role in widget.roles) {
      if (role.name == 'viewer') return role.name;
    }
    return widget.roles.isEmpty ? null : widget.roles.last.name;
  }

  @override
  void dispose() {
    _username.dispose();
    _fullName.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _reason.dispose();
    super.dispose();
  }

  /// The assignable roles, plus the stored one if it is no longer in the list
  /// (so an old or deleted role name never breaks the dropdown).
  List<RoleOption> get _roleOptions {
    final options = [...widget.roles];
    final current = _role;
    if (current != null && !options.any((o) => o.name == current)) {
      options.add(RoleOption(current, '${AuthService.getRoleDisplayName(current)} (unavailable)'));
    }
    return options;
  }

  List<int> get _timeoutOptions {
    final options = [...kSessionTimeoutChoices];
    if (!options.contains(_timeout)) options.add(_timeout);
    options.sort();
    return options;
  }

  bool _validate() {
    final errors = <String, String?>{
      'email': Validators.email(_email.text),
      'role': _role == null ? 'Choose a role.' : null,
      'timeout': Validators.sessionTimeout(_timeout),
    };
    if (_isEdit) {
      errors['reason'] = ReasonRules.validate(_reason.text, required: false);
    } else {
      errors['username'] = Validators.username(_username.text);
      errors['password'] = Validators.password(_password.text);
      errors['confirm'] = Validators.passwordConfirmation(_password.text, _confirm.text);
    }
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _submitError = null;
    });
    return errors.values.every((e) => e == null);
  }

  Future<void> _submit() async {
    if (_saving || !_validate()) return;

    final fullName = _fullName.text.trim();
    final email = _email.text.trim();
    final Map<String, dynamic> result;

    if (_isEdit) {
      final id = parseIntOrNull(widget.user!['id']);
      if (id == null) return;
      // Send only what changed: the backend ends the user's sessions when the
      // role, status or timeout is part of the request.
      final nameChanged = fullName != _initialFullName;
      final emailChanged = email != _initialEmail;
      final roleChanged = !widget.isSelf && _role != _initialRole;
      final timeoutChanged = _timeout != _initialTimeout;
      final activeChanged = !widget.isSelf && _isActive != _initialActive;
      if (!nameChanged && !emailChanged && !roleChanged && !timeoutChanged && !activeChanged) {
        Navigator.of(context).pop(false);
        return;
      }
      // A change to an account must say why; the backend refuses it otherwise.
      final reasonError = ReasonRules.validate(_reason.text);
      if (reasonError != null) {
        setState(() => _errors['reason'] = reasonError);
        return;
      }
      setState(() => _saving = true);
      result = await AuthService.updateUser(
        userId: id,
        fullName: nameChanged ? fullName : null,
        email: emailChanged ? email : null,
        role: roleChanged ? _role : null,
        sessionTimeout: timeoutChanged ? _timeout : null,
        isActive: activeChanged ? _isActive : null,
        reason: ReasonRules.clean(_reason.text),
      );
    } else {
      setState(() => _saving = true);
      result = await AuthService.createUser(
        username: _username.text.trim(),
        email: email,
        password: _password.text,
        role: _role,
        fullName: fullName.isEmpty ? null : fullName,
        sessionTimeout: _timeout,
      );
    }

    if (!mounted) return;
    if (result['success'] == true) {
      Navigator.of(context).pop(true);
      return;
    }
    final message = result['error']?.toString().trim() ?? '';
    setState(() {
      _saving = false;
      _submitError = message.isEmpty ? 'The user could not be saved.' : message;
    });
  }

  Widget _text(
    TextEditingController controller,
    String label,
    IconData icon,
    String key, {
    bool obscure = false,
    bool enabled = true,
    String? helper,
    int helperMaxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OnscreenKeyboardTextField(
        controller: controller,
        enabled: enabled && !_saving,
        obscureText: obscure && _obscure,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(fontSize: 14, color: AppColors.textDark),
        decoration: appInputDecoration(
          label,
          icon: icon,
          errorText: _errors[key],
          helperText: helper,
          suffixIcon: obscure
              ? IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                )
              : null,
        ).copyWith(helperMaxLines: helperMaxLines),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roleOptions = _roleOptions;
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        // Upper part of the screen, so the on-screen keyboard has room.
        alignment: const Alignment(0, -0.8),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEdit ? 'Edit User' : 'Create User',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 16),
                _text(_username, 'Username', Icons.person_outline_rounded, 'username',
                    enabled: !_isEdit, helper: _isEdit ? 'The username cannot be changed' : null),
                _text(_fullName, 'Full name', Icons.badge_outlined, 'full_name'),
                _text(_email, 'Email', Icons.email_outlined, 'email'),
                if (!_isEdit) ...[
                  _text(
                    _password,
                    // The rules from the backend replace the built-in hint.
                    _passwordRules == null
                        ? 'Password (min ${Validators.minPasswordLength} characters)'
                        : 'Password',
                    Icons.lock_outline_rounded,
                    'password',
                    obscure: true,
                    helper: _passwordRules,
                    helperMaxLines: 4,
                  ),
                  _text(_confirm, 'Confirm password', Icons.lock_outline_rounded, 'confirm',
                      obscure: true),
                ],
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<String>(
                    initialValue: roleOptions.any((o) => o.name == _role) ? _role : null,
                    isExpanded: true,
                    items: [
                      for (final option in roleOptions)
                        DropdownMenuItem(value: option.name, child: Text(option.label)),
                    ],
                    onChanged: widget.isSelf || _saving ? null : (v) => setState(() => _role = v),
                    decoration: appInputDecoration(
                      'Role',
                      icon: Icons.security_rounded,
                      errorText: _errors['role'],
                      helperText: widget.isSelf ? 'You cannot change your own role' : null,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<int>(
                    initialValue: _timeout,
                    isExpanded: true,
                    items: [
                      for (final seconds in _timeoutOptions)
                        DropdownMenuItem(value: seconds, child: Text(formatSessionTimeout(seconds))),
                    ],
                    onChanged: _saving ? null : (v) => setState(() => _timeout = v ?? _timeout),
                    decoration: appInputDecoration(
                      'Session timeout',
                      icon: Icons.timer_outlined,
                      errorText: _errors['timeout'],
                      helperText: _isEdit ? 'Changing this signs the user out' : null,
                    ),
                  ),
                ),
                if (_isEdit)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Account active',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      widget.isSelf
                          ? 'You cannot deactivate your own account'
                          : 'Inactive users cannot log in',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: _isActive,
                    onChanged:
                        widget.isSelf || _saving ? null : (v) => setState(() => _isActive = v),
                  ),
                if (_isEdit)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 12),
                    child: ReasonField(
                      controller: _reason,
                      enabled: !_saving,
                      errorText: _errors['reason'],
                    ),
                  ),
                if (_submitError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 8),
                    child: Text(
                      _submitError!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(_isEdit ? 'Save Changes' : 'Create User'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets an administrator set a new password for another user.
class _ResetPasswordDialog extends StatefulWidget {
  final int userId;
  final String userName;

  const _ResetPasswordDialog({required this.userId, required this.userName});

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _identity = TextEditingController();
  final _reason = TextEditingController();
  String? _identityError;
  String? _passwordError;
  String? _confirmError;
  String? _reasonError;
  String? _submitError;
  bool _saving = false;
  bool _obscure = true;

  /// The password rules in force, shown under the password field.
  String? _passwordRules;

  /// Hours a temporary password stays valid (24 unless the policy says otherwise).
  int _expiryHours = 24;

  @override
  void initState() {
    super.initState();
    _loadPolicy();
  }

  Future<void> _loadPolicy() async {
    try {
      final policy = await AuthService.getPasswordPolicy();
      if (!mounted) return;
      setState(() {
        _passwordRules = policy.description.isEmpty ? null : policy.description;
        _expiryHours = policy.intValue('temporary_password_expiry_hours') ?? _expiryHours;
      });
    } on ApiException catch (e) {
      // The backend still validates the password and explains a refusal.
      AppLog.w('Could not load the password policy', e.statusCode);
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _identity.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final passwordError = Validators.password(_password.text);
    final confirmError = Validators.passwordConfirmation(_password.text, _confirm.text);
    final reasonError = ReasonRules.validate(_reason.text);
    final identityError =
        _identity.text.trim().isEmpty ? 'Ask the user for their e-mail address or full name.' : null;
    setState(() {
      _identityError = identityError;
      _passwordError = passwordError;
      _confirmError = confirmError;
      _reasonError = reasonError;
      _submitError = null;
    });
    if ([identityError, passwordError, confirmError, reasonError].any((e) => e != null)) return;

    setState(() => _saving = true);
    try {
      await AuthService.adminResetPassword(
        widget.userId,
        _password.text,
        identity: _identity.text,
        reason: ReasonRules.clean(_reason.text),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _submitError = e.userMessage;
      });
    }
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String? error, {
    String? helper,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OnscreenKeyboardTextField(
          controller: controller,
          enabled: !_saving,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 14, color: AppColors.textDark),
          decoration: appInputDecoration(
            label,
            icon: Icons.lock_outline_rounded,
            errorText: error,
            helperText: helper,
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                size: 18,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ).copyWith(helperMaxLines: 4),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        alignment: const Alignment(0, -0.7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Reset Password',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Set a temporary password for ${widget.userName}. They are signed out and '
                  'must choose their own password at next login. The temporary password '
                  'expires in ${_expiryHours == 1 ? '1 hour' : '$_expiryHours hours'}.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OnscreenKeyboardTextField(
                    controller: _identity,
                    enabled: !_saving,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                    decoration: appInputDecoration(
                      'Identity check: e-mail or full name',
                      icon: Icons.verified_user_outlined,
                      errorText: _identityError,
                      helperText: 'As the user tells you. It must match their account.',
                    ),
                  ),
                ),
                _field(
                  _password,
                  _passwordRules == null
                      ? 'New password (min ${Validators.minPasswordLength} characters)'
                      : 'New password',
                  _passwordError,
                  helper: _passwordRules,
                ),
                _field(_confirm, 'Confirm new password', _confirmError),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ReasonField(
                    controller: _reason,
                    enabled: !_saving,
                    label: 'Reason',
                    errorText: _reasonError,
                  ),
                ),
                if (_submitError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _submitError!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Reset Password'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// When an account was locked and unlocked, newest first.
class _LockHistoryDialog extends StatefulWidget {
  final int userId;
  final String userName;

  const _LockHistoryDialog({required this.userId, required this.userName});

  @override
  State<_LockHistoryDialog> createState() => _LockHistoryDialogState();
}

class _LockHistoryDialogState extends State<_LockHistoryDialog> {
  List<Map<String, dynamic>>? _events;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _events = null;
      _error = null;
    });
    try {
      final events = await AuthService.getLockEvents(widget.userId);
      if (mounted) setState(() => _events = events);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    }
  }

  Widget _body() {
    final events = _events;
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _load);
    if (events == null) return const Center(child: CircularProgressIndicator());
    if (events.isEmpty) {
      return const EmptyState(
        icon: Icons.lock_open_rounded,
        message: 'This account has never been locked',
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      itemCount: events.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
      itemBuilder: (context, index) => _eventRow(events[index]),
    );
  }

  Widget _eventRow(Map<String, dynamic> event) {
    final type = parseString(event['event_type']);
    final at = parseDateTime(event['created_at']);
    final attempts = parseIntOrNull(event['attempt_count']);
    final by = parseStringOrNull(event['performed_by_username']);
    final reason = parseStringOrNull(event['reason']);
    final unlocked = type.toLowerCase().contains('unlock');
    final color = unlocked ? AppColors.success : AppColors.error;
    final facts = [
      if (attempts != null && attempts > 0) '$attempts failed ${attempts == 1 ? 'attempt' : 'attempts'}',
      if (by != null) 'by $by',
    ].join('  •  ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(unlocked ? Icons.lock_open_rounded : Icons.lock_rounded, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        lockEventLabel(type),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                    Text(
                      at == null ? '-' : formatLockTime(at),
                      style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                    ),
                  ],
                ),
                if (facts.isNotEmpty)
                  Text(facts, style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
                if (reason != null)
                  Text(reason, style: const TextStyle(fontSize: 12, color: AppColors.textDark)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Lock History',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.userName,
                style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
              const SizedBox(height: 12),
              Flexible(child: SizedBox(height: 260, child: _body())),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  ),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

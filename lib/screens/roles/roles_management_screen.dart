import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/role_service.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/change_reason.dart';
import '../../widgets/glass.dart';
import 'create_edit_role_screen.dart';

/// List of roles. Shown inside the dashboard shell (no Scaffold of its own).
/// Editing needs `manage_roles`; the backend enforces it.
class RolesManagementScreen extends StatefulWidget {
  const RolesManagementScreen({super.key});

  @override
  State<RolesManagementScreen> createState() => _RolesManagementScreenState();
}

class _RolesManagementScreenState extends State<RolesManagementScreen> {
  List<Role> _roles = const [];
  bool _isLoading = true;
  String? _error;

  bool get _canManage => AuthService.can('manage_roles');

  @override
  void initState() {
    super.initState();
    _loadRoles();
  }

  Future<void> _loadRoles() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final roles = await RoleService.getAllRoles();
      if (!mounted) return;
      setState(() {
        _roles = roles;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.userMessage;
        _isLoading = false;
      });
    }
  }

  Future<void> _openEditor([Role? role]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => CreateEditRoleScreen(role: role)),
    );
    if (saved == true && mounted) await _loadRoles();
  }

  Future<void> _deleteRole(Role role) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete role'),
        content: Text('Delete the role "${role.displayName}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ChangeReason.run(
        context,
        (reason) => RoleService.deleteRole(role.id, reason: reason),
        title: 'Reason for Deleting',
        message: 'Explain why the role "${role.displayName}" is being deleted.',
      );
      if (!mounted) return;
      AppSnack.success(context, 'Role "${role.displayName}" deleted');
      await _loadRoles();
    } on ApiException catch (e) {
      if (mounted && e is! ChangeReasonCancelled) AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'What each role may see and do',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppColors.textMedium),
              ),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: _isLoading ? null : _loadRoles,
              icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
            ),
            if (_canManage) ...[
              const SizedBox(width: 4),
              ElevatedButton.icon(
                onPressed: _isLoading || _error != null ? null : _openEditor,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Role',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _loadRoles);

    return RefreshIndicator(
      onRefresh: _loadRoles,
      child: _roles.isEmpty
          // A scrollable child, so pull-to-refresh also works when empty.
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: constraints.maxHeight,
                  child: const EmptyState(
                    icon: Icons.admin_panel_settings_outlined,
                    message: 'No roles found',
                  ),
                ),
              ),
            )
          : GridView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 340,
                mainAxisExtent: 176,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: _roles.length,
              itemBuilder: (context, index) => _buildRoleCard(_roles[index]),
            ),
    );
  }

  Widget _buildRoleCard(Role role) {
    final description = role.description?.trim() ?? '';
    return GlassContainer(
      borderRadius: 14,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  role.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              if (role.isPredefined) _badge('Built-in', AppColors.primary),
              if (!role.isActive) ...[
                const SizedBox(width: 4),
                _badge('Inactive', AppColors.error),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Text(
              description.isEmpty ? 'No description' : description,
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            children: [
              const Icon(Icons.check_circle_outline, size: 14, color: AppColors.success),
              const SizedBox(width: 4),
              Text(
                '${role.permissions.length} permissions',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openEditor(role),
                  icon: Icon(_canManage ? Icons.edit : Icons.visibility_outlined, size: 14),
                  label: Text(_canManage ? 'Edit' : 'View', style: const TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
                ),
              ),
              if (_canManage && !role.isPredefined) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _deleteRole(role),
                    icon: const Icon(Icons.delete_outline, size: 14),
                    label: const Text('Delete', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: BorderSide(color: AppColors.error.withValues(alpha: 0.4)),
                      minimumSize: const Size(0, 38),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}

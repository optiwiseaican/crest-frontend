import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/role_service.dart';
import '../../utils/validators.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/change_reason.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';
import '../../widgets/reauth_dialog.dart';

/// Permissions the built-in Admin role must always keep; the backend rejects
/// a save without them (otherwise nobody could manage users or roles).
const Set<String> kAdminLockedPermissions = {'assign_roles', 'manage_roles', 'manage_users'};

/// Create a role ([role] null) or edit one. A full-screen route pushed from
/// the roles list; pops `true` when anything was saved.
class CreateEditRoleScreen extends StatefulWidget {
  final Role? role;

  const CreateEditRoleScreen({super.key, this.role});

  @override
  State<CreateEditRoleScreen> createState() => _CreateEditRoleScreenState();
}

class _CreateEditRoleScreenState extends State<CreateEditRoleScreen> {
  final _displayNameController = TextEditingController();
  final _descriptionController = TextEditingController();

  List<Permission> _availablePermissions = const [];
  Set<String> _selected = {};
  bool _isLoading = true;
  bool _isSaving = false;
  String? _loadError;
  String? _displayNameError;
  String? _permissionsError;

  /// Set when the details were saved but the permissions were not; the next
  /// save then only retries the permissions.
  bool _detailsSaved = false;
  String? _saveError;

  bool get _isEdit => widget.role != null;
  bool get _canManage => AuthService.can('manage_roles');
  bool get _isAdminRole => widget.role?.name == 'admin';

  bool _isLocked(String key) => _isAdminRole && kAdminLockedPermissions.contains(key);

  @override
  void initState() {
    super.initState();
    final role = widget.role;
    if (role != null) {
      _displayNameController.text = role.displayName;
      _descriptionController.text = role.description ?? '';
      _selected = {...role.permissions};
      if (_isAdminRole) _selected.addAll(kAdminLockedPermissions);
    }
    _loadPermissions();
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadPermissions() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final permissions = await RoleService.getAllPermissions();
      if (!mounted) return;
      setState(() {
        _availablePermissions = permissions;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.userMessage;
        _isLoading = false;
      });
    }
  }

  String? get _description {
    final text = _descriptionController.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final displayName = _displayNameController.text.trim();
    final nameError = Validators.required(displayName, 'a display name') ??
        (displayName.length > 100 ? 'Use at most 100 characters.' : null) ??
        (_isEdit ? null : Validators.roleName(Validators.roleNameFrom(displayName)));
    final permissionsError = _selected.isEmpty ? 'Select at least one permission.' : null;
    setState(() {
      _displayNameError = nameError;
      _permissionsError = permissionsError;
      _saveError = null;
    });
    if (nameError != null || permissionsError != null) return;

    // Changing an existing role is a controlled change: the backend refuses
    // it without a reason. One reason covers the details and the permissions.
    var reason = '';
    if (_isEdit) {
      final asked = await ReasonDialog.show(
        context,
        message: 'Explain why the role "${widget.role!.displayName}" is being changed.',
      );
      if (asked == null || !mounted) return;
      reason = asked;
    }

    setState(() => _isSaving = true);
    final permissions = _selected.toList()..sort();

    try {
      final role = widget.role;
      if (role == null) {
        await RoleService.createRole(
          name: Validators.roleNameFrom(displayName),
          displayName: displayName,
          description: _description,
          permissions: permissions,
        );
      } else {
        if (!_detailsSaved) {
          await ChangeReason.run(
            context,
            (r) {
              reason = r;
              return RoleService.updateRole(
                roleId: role.id,
                displayName: displayName,
                description: _description,
                reason: r,
              );
            },
            reason: reason,
          );
          _detailsSaved = true;
        }
        if (!mounted) return;
        // Permissions also need the password to be confirmed.
        await ChangeReason.run(
          context,
          (r) => Reauth.run(
            context,
            () => RoleService.updateRolePermissions(
                roleId: role.id, permissions: permissions, reason: r),
          ),
          reason: reason,
        );
      }
      if (!mounted) return;
      AppSnack.success(context, _isEdit ? 'Role updated' : 'Role created');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = _detailsSaved
            ? 'The name and description were saved, but the permissions were not: '
                '${e.userMessage} Press "Retry permissions" to try again.'
            : e.userMessage;
      });
    }
  }

  void _close() => Navigator.of(context).pop(_detailsSaved);

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isSaving) _close();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            const Positioned.fill(child: PageBackground()),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: GlassContainer(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _buildTitleBar(),
                      const Divider(height: 1, color: AppColors.border),
                      Expanded(child: _buildBody()),
                      if (!_isLoading && _loadError == null) _buildActionBar(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleBar() {
    final title = !_isEdit ? 'Create Role' : (_canManage ? 'Edit Role' : 'Role Details');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: _isSaving ? null : _close,
            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textDark),
          ),
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_loadError != null) return ErrorRetry(message: _loadError!, onRetry: _loadPermissions);

    final editable = _canManage && !_isSaving;
    final previewName = Validators.roleNameFrom(_displayNameController.text);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OnscreenKeyboardTextField(
            controller: _displayNameController,
            enabled: editable,
            style: const TextStyle(fontSize: 14, color: AppColors.textDark),
            onChanged: (_) => setState(() {}),
            decoration: appInputDecoration(
              'Display name',
              icon: Icons.badge_outlined,
              errorText: _displayNameError,
              helperText: _isEdit
                  ? 'Internal name: ${widget.role!.name}'
                  : (previewName.isEmpty ? null : 'Internal name: $previewName'),
            ),
          ),
          const SizedBox(height: 12),
          OnscreenKeyboardTextField(
            controller: _descriptionController,
            enabled: editable,
            maxLines: 2,
            style: const TextStyle(fontSize: 14, color: AppColors.textDark),
            decoration: appInputDecoration('Description (optional)', icon: Icons.notes_rounded),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Text(
                'Permissions',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_selected.length} selected',
                style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
            ],
          ),
          if (_isAdminRole)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Permissions marked with a lock are required for the Admin role and cannot be removed.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
            ),
          if (_permissionsError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _permissionsError!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.error,
                ),
              ),
            ),
          const SizedBox(height: 8),
          ..._buildPermissionGroups(editable),
        ],
      ),
    );
  }

  List<Widget> _buildPermissionGroups(bool editable) {
    final groups = <String, List<Permission>>{};
    for (final permission in _availablePermissions) {
      groups.putIfAbsent(permission.category, () => []).add(permission);
    }

    return [
      for (final entry in groups.entries)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
                child: Text(
                  entry.key,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              for (final permission in entry.value) _buildPermissionTile(permission, editable),
            ],
          ),
        ),
    ];
  }

  Widget _buildPermissionTile(Permission permission, bool editable) {
    final locked = _isLocked(permission.key);
    final description = permission.description.trim();
    return CheckboxListTile(
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      value: locked || _selected.contains(permission.key),
      onChanged: !editable || locked
          ? null
          : (checked) => setState(() {
                if (checked ?? false) {
                  _selected.add(permission.key);
                } else {
                  _selected.remove(permission.key);
                }
                _permissionsError = null;
              }),
      title: Text(
        permission.label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark),
      ),
      subtitle: description.isEmpty
          ? null
          : Text(description, style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
      secondary: locked
          ? const Tooltip(
              message: 'Required for the Admin role',
              child: Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.textMedium),
            )
          : null,
    );
  }

  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_saveError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _saveError!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.error,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: _isSaving ? null : _close,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                ),
                child: Text(_canManage ? 'Cancel' : 'Close'),
              ),
              if (_canManage) ...[
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_detailsSaved
                          ? 'Retry permissions'
                          : (_isEdit ? 'Save Changes' : 'Create Role')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

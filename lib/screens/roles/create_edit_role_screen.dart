import 'package:flutter/material.dart';
import '../../services/role_service.dart';

// Theme constants
const Color kPrimaryColor = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF334155);

class CreateEditRoleScreen extends StatefulWidget {
  final Role? role; // null for create, non-null for edit

  const CreateEditRoleScreen({Key? key, this.role}) : super(key: key);

  @override
  State<CreateEditRoleScreen> createState() => _CreateEditRoleScreenState();
}

class _CreateEditRoleScreenState extends State<CreateEditRoleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _descriptionController = TextEditingController();

  List<Permission> _availablePermissions = [];
  Set<String> _selectedPermissions = {};
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  bool get _isEditMode => widget.role != null;

  @override
  void initState() {
    super.initState();
    if (_isEditMode) {
      _nameController.text = widget.role!.name;
      _displayNameController.text = widget.role!.displayName;
      _descriptionController.text = widget.role!.description ?? '';
      _selectedPermissions = Set.from(widget.role!.permissions);
    }
    _loadPermissions();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _displayNameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadPermissions() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final permissions = await RoleService.getAllPermissions();
      setState(() {
        _availablePermissions = permissions;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _saveRole() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedPermissions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one permission'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      if (_isEditMode) {
        // Update existing role
        await RoleService.updateRole(
          roleId: widget.role!.id,
          displayName: _displayNameController.text.trim(),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
        );

        // Update permissions
        await RoleService.updateRolePermissions(
          roleId: widget.role!.id,
          permissions: _selectedPermissions.toList(),
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Role updated successfully')),
          );
          Navigator.pop(context, true);
        }
      } else {
        // Create new role
        await RoleService.createRole(
          name: _nameController.text.trim().toLowerCase().replaceAll(' ', '_'),
          displayName: _displayNameController.text.trim(),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          permissions: _selectedPermissions.toList(),
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Role created successfully')),
          );
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      setState(() {
        _isSaving = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditMode ? 'Edit Role' : 'Create New Role',
          style: const TextStyle(fontSize: 16),
        ),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline, size: 48, color: Colors.red.shade300),
                      const SizedBox(height: 16),
                      Text(
                        'Error loading permissions',
                        style: TextStyle(fontSize: 16, color: Colors.red.shade700),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _loadPermissions,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Role Name (only for create)
                              if (!_isEditMode) ...[
                                const Text(
                                  'Role Name',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: kTextDark,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _nameController,
                                  decoration: const InputDecoration(
                                    hintText: 'Enter role name (e.g., Data Entry Clerk)',
                                    hintStyle: TextStyle(fontSize: 13),
                                    border: OutlineInputBorder(),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please enter a role name';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),
                              ],

                              // Display Name
                              const Text(
                                'Display Name',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: kTextDark,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _displayNameController,
                                decoration: const InputDecoration(
                                  hintText: 'Enter display name',
                                  hintStyle: TextStyle(fontSize: 13),
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Please enter a display name';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),

                              // Description
                              const Text(
                                'Description',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: kTextDark,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _descriptionController,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  hintText: 'Provide a brief description of the role\'s responsibilities',
                                  hintStyle: TextStyle(fontSize: 13),
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.all(12),
                                ),
                              ),
                              const SizedBox(height: 24),

                              // Permissions Section
                              const Text(
                                'Permissions',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: kTextDark,
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Group permissions by category
                              ..._buildPermissionsByCategory(),
                            ],
                          ),
                        ),
                      ),

                      // Bottom action bar
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 10,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _isSaving ? null : () => Navigator.pop(context),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: _isSaving ? null : _saveRole,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: kPrimaryColor,
                                  foregroundColor: Colors.white,
                                ),
                                child: _isSaving
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                        ),
                                      )
                                    : Text(_isEditMode ? 'Update Role' : 'Create Role'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  List<Widget> _buildPermissionsByCategory() {
    // Group permissions by category
    final Map<String, List<Permission>> grouped = {};
    for (final perm in _availablePermissions) {
      grouped.putIfAbsent(perm.category, () => []).add(perm);
    }

    final widgets = <Widget>[];
    grouped.forEach((category, permissions) {
      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Category header
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(8),
                    topRight: Radius.circular(8),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _getCategoryIcon(category),
                      size: 16,
                      color: kPrimaryColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      category,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: kTextDark,
                      ),
                    ),
                  ],
                ),
              ),
              // Permissions
              ...permissions.map((perm) => _buildPermissionCheckbox(perm)),
            ],
          ),
        ),
      );
    });

    return widgets;
  }

  Widget _buildPermissionCheckbox(Permission permission) {
    final isSelected = _selectedPermissions.contains(permission.key);

    return InkWell(
      onTap: () {
        setState(() {
          if (isSelected) {
            _selectedPermissions.remove(permission.key);
          } else {
            _selectedPermissions.add(permission.key);
          }
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: Colors.grey.shade200, width: 0.5),
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: isSelected,
              onChanged: (value) {
                setState(() {
                  if (value == true) {
                    _selectedPermissions.add(permission.key);
                  } else {
                    _selectedPermissions.remove(permission.key);
                  }
                });
              },
              activeColor: kPrimaryColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    permission.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kTextDark,
                    ),
                  ),
                  if (permission.description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      permission.description,
                      style: const TextStyle(
                        fontSize: 10,
                        color: kTextLight,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Data Access':
        return Icons.visibility_outlined;
      case 'Operations':
        return Icons.settings_outlined;
      case 'Administration':
        return Icons.admin_panel_settings_outlined;
      default:
        return Icons.folder_outlined;
    }
  }
}

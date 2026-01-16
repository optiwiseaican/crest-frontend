import 'package:flutter/material.dart';
import '../../services/role_service.dart';
import '../../services/auth_service.dart';
import 'create_edit_role_screen.dart';

// Theme constants
const Color kPrimaryColor = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF334155);

class RolesManagementScreen extends StatefulWidget {
  const RolesManagementScreen({Key? key}) : super(key: key);

  @override
  State<RolesManagementScreen> createState() => _RolesManagementScreenState();
}

class _RolesManagementScreenState extends State<RolesManagementScreen> {
  List<Role> _roles = [];
  bool _isLoading = true;
  String? _error;
  
  // Debug info
  Map<String, dynamic>? _currentUser;
  List<String> _userPermissions = [];
  bool _showDebug = false; // Hidden by default, can be enabled for troubleshooting

  @override
  void initState() {
    super.initState();
    _loadDebugInfo();
    _loadRoles();
  }
  
  Future<void> _loadDebugInfo() async {
    try {
      final user = await AuthService.getCurrentUser();
      final permissions = await AuthService.getUserPermissions();
      setState(() {
        _currentUser = user;
        _userPermissions = permissions;
      });
    } catch (e) {
      print('Error loading debug info: $e');
    }
  }

  Future<void> _loadRoles() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final roles = await RoleService.getAllRoles();
      setState(() {
        _roles = roles;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteRole(Role role) async {
    // Confirm deletion
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Role'),
        content: Text(
          'Are you sure you want to delete the role "${role.displayName}"?\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await RoleService.deleteRole(role.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Role "${role.displayName}" deleted successfully')),
        );
        _loadRoles();
      } catch (e) {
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
        title: const Text('Roles Management', style: TextStyle(fontSize: 16)),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Create New Role',
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const CreateEditRoleScreen(),
                ),
              );
              if (result == true) {
                _loadRoles();
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Debug Panel
          if (_showDebug) _buildDebugPanel(),
          
          // Main Content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.error_outline, size: 48, color: Colors.red.shade300),
                            const SizedBox(height: 16),
                            Text(
                              'Error loading roles',
                              style: TextStyle(fontSize: 16, color: Colors.red.shade700),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _error!.replaceAll('Exception: ', ''),
                              style: const TextStyle(fontSize: 12, color: kTextLight),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: _loadRoles,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadRoles,
                        child: _roles.isEmpty
                            ? const Center(
                                child: Text('No roles found'),
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.all(16),
                                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 350,
                                  childAspectRatio: 1.2,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                ),
                                itemCount: _roles.length,
                                itemBuilder: (context, index) {
                                  return _buildRoleCard(_roles[index]);
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleCard(Role role) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with name and badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    role.displayName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: kTextDark,
                    ),
                  ),
                ),
                if (role.isPredefined)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: kPrimaryColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kPrimaryColor.withOpacity(0.3)),
                    ),
                    child: const Text(
                      'Predefined',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: kPrimaryColor,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            
            // Description
            Expanded(
              child: Text(
                role.description ?? 'No description',
                style: const TextStyle(
                  fontSize: 12,
                  color: kTextLight,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            
            const SizedBox(height: 12),
            
            // Permissions count
            Row(
              children: [
                Icon(Icons.check_circle_outline, size: 14, color: Colors.green.shade600),
                const SizedBox(width: 4),
                Text(
                  '${role.permissions.length} permissions',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.green.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            
            // Action buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => CreateEditRoleScreen(role: role),
                        ),
                      );
                      if (result == true) {
                        _loadRoles();
                      }
                    },
                    icon: const Icon(Icons.edit, size: 14),
                    label: const Text('Edit', style: TextStyle(fontSize: 11)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      minimumSize: const Size(0, 32),
                    ),
                  ),
                ),
                if (!role.isPredefined) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _deleteRole(role),
                      icon: const Icon(Icons.delete_outline, size: 14),
                      label: const Text('Delete', style: TextStyle(fontSize: 11)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: BorderSide(color: Colors.red.shade300),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        minimumSize: const Size(0, 32),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildDebugPanel() {
    return Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade300, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bug_report, color: Colors.orange.shade700, size: 20),
              const SizedBox(width: 8),
              Text(
                'DEBUG INFO (Raspberry Pi Troubleshooting)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.orange.shade900,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _showDebug = false),
                tooltip: 'Hide debug panel',
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 8),
          
          // Current User Info
          _buildDebugRow('User ID', _currentUser?['id']?.toString() ?? 'Loading...'),
          _buildDebugRow('Username', _currentUser?['username'] ?? 'Loading...'),
          _buildDebugRow('Role', _currentUser?['role'] ?? 'Loading...'),
          _buildDebugRow('Role ID', _currentUser?['role_id']?.toString() ?? 'NULL ❌'),
          
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          
          // Permissions Info
          _buildDebugRow('Permissions Loaded', '${_userPermissions.length} permissions'),
          _buildDebugRow('Has assign_roles?', 
            _userPermissions.contains('assign_roles') ? 'YES ✅' : 'NO ❌'),
          
          const SizedBox(height: 8),
          
          // Show first 10 permissions
          if (_userPermissions.isNotEmpty) ...[
            Text(
              'Loaded Permissions (first 10):',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.orange.shade900,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: _userPermissions.take(10).map((perm) => Chip(
                label: Text(perm, style: const TextStyle(fontSize: 10)),
                backgroundColor: Colors.green.shade100,
                padding: EdgeInsets.zero,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              )).toList(),
            ),
          ],
          
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          
          // Error Info
          if (_error != null) ...[
            Text(
              'Error Message:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.red.shade900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _error!,
              style: TextStyle(fontSize: 11, color: Colors.red.shade700),
            ),
          ],
          
          const SizedBox(height: 8),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  _loadDebugInfo();
                  _loadRoles();
                },
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh Debug Info', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade700,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildDebugRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}

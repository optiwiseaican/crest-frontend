import 'package:flutter/material.dart';
import '../../services/auth_service.dart';

// Theme constants
const Color kPrimaryColor = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF334155);

class PermissionsMatrixScreen extends StatelessWidget {
  const PermissionsMatrixScreen({Key? key}) : super(key: key);

  static const Map<String, String> _permissionLabels = {
    // Data Access
    'view_live_data': 'View live pH readings',
    'view_historical_data': 'View historical data & charts',
    'view_device_status': 'View device status & alerts',
    'view_calibration_reports': 'View calibration reports',
    'view_audit_trail': 'View audit trail',
    'view_sensor_details': 'View sensor details',
    'view_alert_history': 'View alert history',
    
    // Operations
    'perform_calibration': 'Perform calibration',
    'add_sample_metadata': 'Add sample metadata (ID, batch no)',
    'export_data': 'Export data (CSV / PDF)',
    'reconnect_sensor': 'Reconnect sensor',
    'acknowledge_alerts': 'Acknowledge alerts',
    'print_reports': 'Print calibration report',
    'create_manual_logs': 'Create manual logs',
    'delete_logs': 'Delete logs',
    'edit_sensor_settings': 'Edit sensor settings',
    'configure_alerts': 'Configure alerts',
    
    // Administration
    'manage_users': 'Add / edit / disable users',
    'assign_roles': 'Assign roles & permissions',
    'configure_device': 'Configure device settings',
    'firmware_update': 'Firmware / software update',
    'manage_roles': 'Manage roles',
    'view_system_logs': 'View system logs',
    'backup_restore_data': 'Backup / restore data',
    'configure_network': 'Configure network settings',
  };

  static const List<String> _roles = ['viewer', 'operator', 'admin'];

  static const Map<String, String> _roleDisplayNames = {
    'viewer': 'Viewer',
    'operator': 'Lab User',
    'admin': 'Admin',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Permissions Matrix', style: TextStyle(fontSize: 16)),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Compact Header
            Text(
              'Role-Based Access Control',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: kTextDark,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'This matrix shows the permissions assigned to each user role.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: kTextLight,
                    fontSize: 12,
                  ),
            ),
            const SizedBox(height: 16),

            // Permissions Table - Expanded to fill remaining space
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Compact Table Header
                    Container(
                      decoration: BoxDecoration(
                        color: kPrimaryColor,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(8),
                          topRight: Radius.circular(8),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      child: Row(
                        children: [
                          const Expanded(
                            flex: 3,
                            child: Text(
                              'Feature / Action',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          ..._roles.map((role) => Expanded(
                                flex: 1,
                                child: Center(
                                  child: Text(
                                    _roleDisplayNames[role] ?? role,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              )),
                        ],
                      ),
                    ),

                    // Scrollable Table Rows
                    Expanded(
                      child: ListView(
                        children: _permissionLabels.entries.map((entry) {
                          final index = _permissionLabels.keys.toList().indexOf(entry.key);
                          return _buildPermissionRow(
                            entry.value,
                            entry.key,
                            index % 2 == 0,
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Compact Info Banner
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue.shade700, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Permissions are enforced at both API and UI levels.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.blue.shade900,
                      ),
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

  Widget _buildPermissionRow(String label, String permissionKey, bool isEven) {
    return Container(
      decoration: BoxDecoration(
        color: isEven ? Colors.grey.shade50 : Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200, width: 0.5),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: kTextDark,
              ),
            ),
          ),
          ..._roles.map((role) {
            final hasPermission = AuthService.hasSpecificPermissionLegacy(role, permissionKey);
            return Expanded(
              flex: 1,
              child: Center(
                child: Icon(
                  hasPermission ? Icons.check_circle : Icons.cancel,
                  color: hasPermission ? Colors.green.shade600 : Colors.red.shade400,
                  size: 20,
                ),
              ),
            );
          }).toList(),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../services/auth_service.dart';

// Theme constants
const Color kPrimaryColor = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF334155);

class PermissionsMatrixScreen extends StatelessWidget {
  const PermissionsMatrixScreen({Key? key}) : super(key: key);

  static const Map<String, String> _permissionLabels = {
    'view_live_data': 'View live pH readings',
    'view_historical_data': 'View historical data & charts',
    'view_device_status': 'View device status & alerts',
    'perform_calibration': 'Perform calibration',
    'add_sample_metadata': 'Add sample metadata (ID, batch no)',
    'export_data': 'Export data (CSV / PDF)',
    'reconnect_sensor': 'Reconnect sensor',
    'acknowledge_alerts': 'Acknowledge alerts',
    'view_calibration_reports': 'View calibration reports',
    'view_audit_trail': 'View audit trail',
    'manage_users': 'Add / edit / disable users',
    'assign_roles': 'Assign roles & permissions',
    'configure_device': 'Configure device settings',
    'print_reports': 'Print calibration report',
    'firmware_update': 'Firmware / software update',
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
        title: const Text('Permissions Matrix'),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Text(
              'Role-Based Access Control',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: kTextDark,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'This matrix shows the permissions assigned to each user role. Permissions are currently configured in the system code.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: kTextLight,
                  ),
            ),
            const SizedBox(height: 32),

            // Permissions Table
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Table Header
                  Container(
                    decoration: BoxDecoration(
                      color: kPrimaryColor,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(12),
                        topRight: Radius.circular(12),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                    child: Row(
                      children: [
                        const Expanded(
                          flex: 3,
                          child: Text(
                            'Feature / Action',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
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
                                    fontSize: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            )),
                      ],
                    ),
                  ),

                  // Table Rows
                  ..._permissionLabels.entries.map((entry) {
                    final index = _permissionLabels.keys.toList().indexOf(entry.key);
                    return _buildPermissionRow(
                      entry.value,
                      entry.key,
                      index % 2 == 0,
                    );
                  }).toList(),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Legend
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue.shade700, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Permissions are enforced at both API and UI levels. Changes to permissions require code updates.',
                      style: TextStyle(
                        fontSize: 13,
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
          bottom: BorderSide(color: Colors.grey.shade200, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: kTextDark,
              ),
            ),
          ),
          ..._roles.map((role) {
            final hasPermission = AuthService.hasSpecificPermission(role, permissionKey);
            return Expanded(
              flex: 1,
              child: Center(
                child: Icon(
                  hasPermission ? Icons.check_circle : Icons.cancel,
                  color: hasPermission ? Colors.green.shade600 : Colors.red.shade400,
                  size: 24,
                ),
              ),
            );
          }).toList(),
        ],
      ),
    );
  }
}

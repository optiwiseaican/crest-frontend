import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../services/auth_service.dart';

class ModulePermissionsScreen extends StatefulWidget {
  const ModulePermissionsScreen({Key? key}) : super(key: key);

  @override
  State<ModulePermissionsScreen> createState() => _ModulePermissionsScreenState();
}

class _ModulePermissionsScreenState extends State<ModulePermissionsScreen> {
  Map<String, Map<String, String>> _permissions = {};
  bool _isLoading = true;

  final List<String> _modules = [
    'sensor_measurement',
    'calibration',
    'data_export',
    'user_management',
    'system_settings',
    'audit_trail',
  ];

  final List<String> _roles = ['admin', 'lab_tech', 'viewer'];

  @override
  void initState() {
    super.initState();
    _loadPermissions();
  }

  Future<void> _loadPermissions() async {
    setState(() => _isLoading = true);

    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.get(
        Uri.parse('http://localhost:8000/api/auth/permissions'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _permissions = Map<String, Map<String, String>>.from(
            data.map((key, value) => MapEntry(
              key,
              Map<String, String>.from(value),
            )),
          );
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading permissions: $e');
      setState(() => _isLoading = false);
    }
  }

  Color _getAccessColor(String accessLevel) {
    switch (accessLevel) {
      case 'full':
        return const Color(0xFF10B981); // Green
      case 'read_only':
        return const Color(0xFFF59E0B); // Amber
      case 'no_access':
        return const Color(0xFFEF4444); // Red
      default:
        return Colors.grey;
    }
  }

  String _getModuleDisplayName(String module) {
    switch (module) {
      case 'sensor_measurement':
        return 'Sensor Measurement';
      case 'calibration':
        return 'Calibration';
      case 'data_export':
        return 'Data Export';
      case 'user_management':
        return 'User Management';
      case 'system_settings':
        return 'System Settings';
      case 'audit_trail':
        return 'Audit Trail';
      default:
        return module;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        title: const Text('Access Control'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            const Text(
              'Access logic for each role by default',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 32),

            // Permissions Table
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  // Table Header
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          flex: 3,
                          child: Text(
                            'Module / Function',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        ..._roles.map((role) => Expanded(
                          flex: 2,
                          child: Text(
                            AuthService.getRoleDisplayName(role),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        )),
                      ],
                    ),
                  ),

                  // Table Rows
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _modules.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: Colors.grey.shade200,
                    ),
                    itemBuilder: (context, index) {
                      final module = _modules[index];

                      return Container(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                _getModuleDisplayName(module),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            ..._roles.map((role) {
                              final accessLevel = _permissions[role]?[module] ?? 'no_access';
                              final color = _getAccessColor(accessLevel);

                              return Expanded(
                                flex: 2,
                                child: Center(
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: color,
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: [
                                        BoxShadow(
                                          color: color.withOpacity(0.3),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Legend
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  _buildLegendItem('Full Access', const Color(0xFF10B981)),
                  const SizedBox(width: 24),
                  _buildLegendItem('Read Only', const Color(0xFFF59E0B)),
                  const SizedBox(width: 24),
                  _buildLegendItem('No Access', const Color(0xFFEF4444)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
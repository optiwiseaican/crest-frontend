import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/constants.dart';
import '../../services/auth_service.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({Key? key}) : super(key: key);

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Data State
  List<AlertItem> _alerts = [];
  bool _isLoadingAlerts = false;

  // Settings State
  Map<String, AlertThresholdSetting> _thresholdSettings = {};
  bool _isLoadingSettings = false;

  // UI State
  bool _showActiveOnly = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 1, vsync: this); // Only 1 tab for pH per request
    _loadAlerts();
    _loadThresholdSettings();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // --- API Calls ---

  Future<void> _loadAlerts() async {
    setState(() => _isLoadingAlerts = true);
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/alerts'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final alertsList = (data['alerts'] as List)
            .map((alert) => AlertItem.fromJson(alert))
            .toList();

        if (mounted) {
          setState(() {
            _alerts = alertsList;
            _isLoadingAlerts = false;
          });
        }
      }
    } catch (e) {
      print('Error loading alerts: $e');
      if (mounted) setState(() => _isLoadingAlerts = false);
    }
  }

  Future<void> _loadThresholdSettings() async {
    setState(() => _isLoadingSettings = true);
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      // Note: Endpoint matching alert_routes.py @router.get("-settings") -> /api/alerts-settings
      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/alerts-settings'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final settings = data['settings'] as Map<String, dynamic>;

        if (mounted) {
          setState(() {
            _thresholdSettings = {
              'ph': AlertThresholdSetting.fromJson(settings['ph'] ?? {}),
              // Add other sensors here when backend supports them
            };
            _isLoadingSettings = false;
          });
        }
      }
    } catch (e) {
      print('Error loading settings: $e');
      if (mounted) setState(() => _isLoadingSettings = false);
    }
  }

  Future<void> _saveThresholdSettings() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/alerts-settings'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'settings': {
            'ph': _thresholdSettings['ph']?.toJson(),
            // Maintain other sensor settings if they existed
          },
        }),
      );

      if (response.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Threshold settings saved'), backgroundColor: Colors.green),
        );
        _loadAlerts();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error saving: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _dismissAlert(String alertId) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/alerts/$alertId/dismiss'),
        headers: {'Authorization': 'Bearer $token'},
      );
      _loadAlerts();
    } catch (e) {
      print('Error dismissing alert: $e');
    }
  }

  // --- UI Building ---

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF3F4F6), // Light grey background
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 24),
            _buildAlertCenter(),
            const SizedBox(height: 24),
            _buildThresholdSettings(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final activeCount = _alerts.where((a) => a.isActive).length;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Alert Center',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF111827)),
            ),
            const SizedBox(height: 4),
            Text(
              'Monitor system alerts and notifications',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
          ],
        ),
        if (activeCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(Icons.notifications_active, color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Text(
                  '$activeCount Active',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAlertCenter() {
    final filteredAlerts = _showActiveOnly ? _alerts.where((a) => a.isActive).toList() : _alerts;

    return Column(
      children: [
        // Controls
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Switch(
                  value: _showActiveOnly,
                  onChanged: (val) => setState(() => _showActiveOnly = val),
                  activeColor: const Color(0xFF2563EB),
                ),
                const Text('Show Active Only', style: TextStyle(fontWeight: FontWeight.w500)),
              ],
            ),
            OutlinedButton.icon(
              onPressed: _loadAlerts,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // List
        if (_isLoadingAlerts)
          const Center(child: CircularProgressIndicator())
        else if (filteredAlerts.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                Icon(Icons.check_circle_outline, size: 48, color: Colors.green.shade400),
                const SizedBox(height: 16),
                const Text('No alerts found', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredAlerts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _buildAlertCard(filteredAlerts[index]),
          ),
      ],
    );
  }

  Widget _buildAlertCard(AlertItem alert) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: alert.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(alert.icon, color: alert.color, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      alert.title,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    if (alert.isActive)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: alert.color,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('Active', style: TextStyle(color: Colors.white, fontSize: 10)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(alert.details, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                const SizedBox(height: 8),
                Text(alert.timeAgo, style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
              ],
            ),
          ),
          if (alert.isActive)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.grey),
              onPressed: () => _dismissAlert(alert.id),
              tooltip: 'Dismiss',
            ),
        ],
      ),
    );
  }

  Widget _buildThresholdSettings() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Alert Threshold Settings',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

          // Custom Tab Bar
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 2)],
              ),
              labelColor: Colors.black,
              unselectedLabelColor: Colors.grey,
              tabs: const [
                Tab(text: 'pH Sensor'),
              ],
            ),
          ),
          const SizedBox(height: 24),

          _isLoadingSettings
              ? const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
              : _buildPhSettingsForm(),
        ],
      ),
    );
  }

  Widget _buildPhSettingsForm() {
    final setting = _thresholdSettings['ph'] ??
        AlertThresholdSetting(mode: 'Both', minValue: 0, maxValue: 14, enabled: false, severity: 'Warning');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Mode Selection
        const Text('Alert Mode:', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: setting.mode,
              isExpanded: true,
              items: ['Min Only', 'Max Only', 'Both', 'Event Specific'].map((String value) {
                return DropdownMenuItem<String>(value: value, child: Text(value));
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  // Map "Event Specific" to backend logic if needed, or handle in UI
                  setState(() => _thresholdSettings['ph'] = setting.copyWith(mode: val));
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Dynamic Inputs based on Mode
        if (setting.mode != 'Event Specific') ...[
          Row(
            children: [
              if (setting.mode == 'Both' || setting.mode == 'Min Only')
                Expanded(
                  child: _buildTextField('Min Value (pH)', setting.minValue.toString(), (val) {
                    setState(() => _thresholdSettings['ph'] = setting.copyWith(minValue: double.tryParse(val) ?? 0));
                  }),
                ),
              if (setting.mode == 'Both') const SizedBox(width: 16),
              if (setting.mode == 'Both' || setting.mode == 'Max Only')
                Expanded(
                  child: _buildTextField('Max Value (pH)', setting.maxValue.toString(), (val) {
                    setState(() => _thresholdSettings['ph'] = setting.copyWith(maxValue: double.tryParse(val) ?? 14));
                  }),
                ),
            ],
          ),
        ] else ...[
          // Mock fields for "Event Specific" to match screenshot
          Row(
            children: [
              Expanded(child: _buildTextField('Event Name', 'e.g. Calibration Cycle', (_) {})),
              const SizedBox(width: 16),
              Expanded(child: _buildTextField('Condition', 'e.g. pH > 7.2', (_) {})),
            ],
          ),
        ],

        const SizedBox(height: 20),

        // Enable & Severity
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Switch(
                  value: setting.enabled,
                  onChanged: (val) => setState(() => _thresholdSettings['ph'] = setting.copyWith(enabled: val)),
                  activeColor: const Color(0xFF2563EB),
                ),
                const Text('Enable Alerts', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            SizedBox(
              width: 200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Severity', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    height: 40,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: setting.severity,
                        isExpanded: true,
                        items: ['Info', 'Warning', 'Critical'].map((String value) {
                          return DropdownMenuItem<String>(value: value, child: Text(value));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _thresholdSettings['ph'] = setting.copyWith(severity: val));
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Alert Preview Box
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF2563EB), width: 1),
            boxShadow: [
              BoxShadow(color: Colors.blue.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2)),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.notifications_active_outlined, color: Color(0xFFF59E0B)), // Amber bell
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Alert Preview', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1F2937))),
                    const SizedBox(height: 4),
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(color: Color(0xFF4B5563), fontSize: 13),
                        children: [
                          const TextSpan(text: 'pH Sensor reading exceeds configured '),
                          TextSpan(text: setting.mode, style: const TextStyle(fontWeight: FontWeight.w600)),
                          const TextSpan(text: ' threshold. Severity: '),
                          TextSpan(
                              text: setting.severity,
                              style: TextStyle(
                                  color: setting.severity == 'Critical' ? Colors.red : (setting.severity == 'Warning' ? Colors.orange : Colors.blue),
                                  fontWeight: FontWeight.bold
                              )
                          ),
                          const TextSpan(text: '.'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Save Button
        SizedBox(
          width: 200,
          height: 45,
          child: ElevatedButton(
            onPressed: _saveThresholdSettings,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            child: const Text('Save Threshold Settings', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }

  Widget _buildTextField(String label, String initialValue, Function(String) onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey)),
        const SizedBox(height: 6),
        TextFormField(
          initialValue: initialValue,
          onChanged: onChanged,
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
          ),
        ),
      ],
    );
  }
}

// --- Models ---

// ... inside alert_screen.dart, scroll to the bottom ...

class AlertItem {
  final String id;
  final String title;
  final String type;
  final String timeAgo;
  final String details;
  final bool isActive;
  final Color color;
  final IconData icon;

  AlertItem({
    required this.id,
    required this.title,
    required this.type,
    required this.timeAgo,
    required this.details,
    required this.isActive,
    required this.color,
    required this.icon,
  });

  // ✅ Helper to safely parse booleans from Int/String/Bool
  static bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    return false;
  }

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    final severity = json['severity']?.toString().toLowerCase() ?? 'info';
    Color c = Colors.blue;
    IconData i = Icons.info_outline;

    if (severity == 'critical') {
      c = const Color(0xFFEF4444); // Red
      i = Icons.error_outline;
    } else if (severity == 'warning') {
      c = const Color(0xFFF59E0B); // Amber
      i = Icons.warning_amber_rounded;
    }

    // Parse timestamp safely
    String timeStr = 'Just now';
    if (json['created_at'] != null) {
      try {
        final dt = DateTime.parse(json['created_at'].toString());
        final diff = DateTime.now().difference(dt);
        if (diff.inMinutes < 1) timeStr = 'Just now';
        else if (diff.inMinutes < 60) timeStr = '${diff.inMinutes} min ago';
        else if (diff.inHours < 24) timeStr = '${diff.inHours} hr ago';
        else timeStr = '${diff.inDays} days ago';
      } catch (_) {
        // Keep default
      }
    }

    return AlertItem(
      id: json['id'].toString(),
      title: json['title'] ?? 'System Alert',
      type: json['sensor_type']?.toString().toUpperCase() ?? 'SYSTEM',
      timeAgo: timeStr,
      details: json['message'] ?? '',

      // ✅ FIX: Use the helper to parse the integer '1' from SQLite
      isActive: _parseBool(json['is_active']),

      color: c,
      icon: i,
    );
  }
}

class AlertThresholdSetting {
  final String mode;
  final double minValue;
  final double maxValue;
  final bool enabled;
  final String severity;

  AlertThresholdSetting({
    required this.mode,
    required this.minValue,
    required this.maxValue,
    required this.enabled,
    required this.severity,
  });

  factory AlertThresholdSetting.fromJson(Map<String, dynamic> json) {
    return AlertThresholdSetting(
      mode: json['mode'] ?? 'Both',
      minValue: (json['min_value'] ?? 0).toDouble(),
      maxValue: (json['max_value'] ?? 14).toDouble(),
      enabled: json['enabled'] ?? false,
      severity: json['severity'] ?? 'Warning',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'mode': mode,
      'min_value': minValue,
      'max_value': maxValue,
      'enabled': enabled,
      'severity': severity,
    };
  }

  AlertThresholdSetting copyWith({
    String? mode,
    double? minValue,
    double? maxValue,
    bool? enabled,
    String? severity,
  }) {
    return AlertThresholdSetting(
      mode: mode ?? this.mode,
      minValue: minValue ?? this.minValue,
      maxValue: maxValue ?? this.maxValue,
      enabled: enabled ?? this.enabled,
      severity: severity ?? this.severity,
    );
  }
}
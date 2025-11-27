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

class _AlertScreenState extends State<AlertScreen> {
  // Data State
  List<AlertItem> _alerts = [];
  bool _isLoadingAlerts = false;

  // Settings State
  Map<String, AlertThresholdSetting> _thresholdSettings = {};
  bool _isLoadingSettings = false;

  // UI State
  bool _showActiveOnly = true;

  // Styles
  final Color _primaryColor = const Color(0xFF2563EB); // Royal Blue
  final Color _backgroundColor = const Color(0xFFF3F4F6); // Cool Gray
  final double _borderRadius = 16.0;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
    _loadThresholdSettings();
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
      debugPrint('Error loading alerts: $e');
      if (mounted) setState(() => _isLoadingAlerts = false);
    }
  }

  Future<void> _loadThresholdSettings() async {
    setState(() => _isLoadingSettings = true);
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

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
            };
            _isLoadingSettings = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading settings: $e');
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
          },
        }),
      );

      if (response.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: const [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Text('Settings saved successfully'),
              ],
            ),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
          ),
        );
        _loadAlerts(); // Refresh alerts in case settings changed current state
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
      debugPrint('Error dismissing alert: $e');
    }
  }

  // --- UI Building ---

  @override
  Widget build(BuildContext context) {
    // Use LayoutBuilder to determine if we are on a wide screen (Tablet/Web) or phone
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Threshold for split screen (e.g., 900px wide)
            bool isWideScreen = constraints.maxWidth > 900;

            return RefreshIndicator(
              onRefresh: _loadAlerts,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 32),
                    if (isWideScreen)
                      _buildSplitLayout() // Left & Right Layout
                    else
                      _buildStackedLayout(), // Mobile Layout
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSplitLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Side: Configuration (Fixed width or flex)
        Expanded(
          flex: 4,
          child: _buildConfigCard(),
        ),
        const SizedBox(width: 24),
        // Right Side: Alerts List
        Expanded(
          flex: 5,
          child: _buildAlertsCard(),
        ),
      ],
    );
  }

  Widget _buildStackedLayout() {
    return Column(
      children: [
        _buildConfigCard(),
        const SizedBox(height: 24),
        _buildAlertsCard(),
      ],
    );
  }

  // --- Header ---
  Widget _buildHeader() {
    final activeCount = _alerts.where((a) => a.isActive).length;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'System Monitoring',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111827),
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Real-time alerts and threshold management',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
          ],
        ),
        if (activeCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.red.shade100),
            ),
            child: Row(
              children: [
                Container(
                  width: 8, height: 8,
                  decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  '$activeCount Issues Detected',
                  style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // --- Left Side: Configuration Section ---
  Widget _buildConfigCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_borderRadius),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 15, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                  child: Icon(Icons.tune, color: _primaryColor, size: 20),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Configuration',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1F2937)),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Body
          _isLoadingSettings
              ? const SizedBox(height: 300, child: Center(child: CircularProgressIndicator()))
              : Padding(
            padding: const EdgeInsets.all(24),
            child: _buildPhSettingsForm(),
          ),
        ],
      ),
    );
  }

  Widget _buildPhSettingsForm() {
    // Get setting or default
    final setting = _thresholdSettings['ph'] ??
        AlertThresholdSetting(mode: 'Both', minValue: 0, maxValue: 14, enabled: false, severity: 'Warning');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sub-heading since we removed tabs
        const Text(
          "pH Sensor Thresholds",
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF6B7280),),
        ),
        const SizedBox(height: 16),

        _buildDropdownField(
          label: 'Alert Mode',
          value: setting.mode,
          items: ['Min Only', 'Max Only', 'Both', 'Event Specific'],
          onChanged: (val) {
            if (val != null) setState(() => _thresholdSettings['ph'] = setting.copyWith(mode: val));
          },
        ),
        const SizedBox(height: 20),

        if (setting.mode != 'Event Specific') ...[
          Row(
            children: [
              if (setting.mode == 'Both' || setting.mode == 'Min Only')
                Expanded(
                  child: _buildNumberInput(
                    label: 'Min Value',
                    value: setting.minValue.toString(),
                    onChanged: (val) => setState(() => _thresholdSettings['ph'] = setting.copyWith(minValue: double.tryParse(val) ?? 0)),
                  ),
                ),
              if (setting.mode == 'Both') const SizedBox(width: 16),
              if (setting.mode == 'Both' || setting.mode == 'Max Only')
                Expanded(
                  child: _buildNumberInput(
                    label: 'Max Value',
                    value: setting.maxValue.toString(),
                    onChanged: (val) => setState(() => _thresholdSettings['ph'] = setting.copyWith(maxValue: double.tryParse(val) ?? 14)),
                  ),
                ),
            ],
          ),
        ] else ...[
          // Event Specific Mock
          Column(
            children: [
              _buildTextInput(label: 'Event Name', hint: 'e.g. Daily Cycle'),
              const SizedBox(height: 16),
              _buildTextInput(label: 'Trigger Condition', hint: 'e.g. value > 7.5 for 10m'),
            ],
          )
        ],

        const SizedBox(height: 24),

        Row(
          children: [
            Expanded(
              flex: 2,
              child: _buildDropdownField(
                label: 'Severity Level',
                value: setting.severity,
                items: ['Info', 'Warning', 'Critical'],
                onChanged: (val) {
                  if (val != null) setState(() => _thresholdSettings['ph'] = setting.copyWith(severity: val));
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Status', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
                  const SizedBox(height: 8),
                  Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(setting.enabled ? 'Enabled' : 'Disabled', style: const TextStyle(fontWeight: FontWeight.w500)),
                        Switch(
                          value: setting.enabled,
                          onChanged: (val) => setState(() => _thresholdSettings['ph'] = setting.copyWith(enabled: val)),
                          activeColor: _primaryColor,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Preview Box
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('LOGIC PREVIEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
              const SizedBox(height: 4),
              Text(
                'If pH readings exceed configured ${setting.mode} limits, a ${setting.severity.toUpperCase()} alert will trigger.',
                style: TextStyle(color: Colors.green.shade900, fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _saveThresholdSettings,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            child: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }

  // --- Right Side: Alerts Section ---
  Widget _buildAlertsCard() {
    final filteredAlerts = _showActiveOnly ? _alerts.where((a) => a.isActive).toList() : _alerts;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_borderRadius),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 15, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.notifications_outlined, color: Colors.orange, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Recent Alerts',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1F2937)),
                    ),
                  ],
                ),
                // Toggle
                Row(
                  children: [
                    Text('Active Only', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
                    const SizedBox(width: 8),
                    Transform.scale(
                      scale: 0.8,
                      child: Switch(
                        value: _showActiveOnly,
                        onChanged: (val) => setState(() => _showActiveOnly = val),
                        activeColor: _primaryColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // List
          if (_isLoadingAlerts)
            const Padding(padding: EdgeInsets.all(50), child: Center(child: CircularProgressIndicator()))
          else if (filteredAlerts.isEmpty)
            _buildEmptyState()
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredAlerts.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) => _buildAlertItem(filteredAlerts[index]),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 48, color: Colors.green.shade300),
          const SizedBox(height: 16),
          const Text('All Clear', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text('No active alerts in the system.', style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildAlertItem(AlertItem alert) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: alert.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(alert.icon, color: alert.color, size: 20),
          ),
          const SizedBox(width: 16),
          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      alert.title,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Color(0xFF1F2937)),
                    ),
                    Text(
                      alert.timeAgo,
                      style: TextStyle(color: Colors.grey.shade400, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                    alert.details,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.4)
                ),
                if (alert.isActive) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => _dismissAlert(alert.id),
                    child: Text(
                        'Dismiss Alert',
                        style: TextStyle(color: Colors.grey.shade500, fontSize: 12, fontWeight: FontWeight.w600, decoration: TextDecoration.underline)
                    ),
                  ),
                ]
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- Input Widgets ---

  Widget _buildDropdownField({
    required String label,
    required String value,
    required List<String> items,
    required Function(String?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w500, fontSize: 14),
              items: items.map((String val) {
                return DropdownMenuItem<String>(value: val, child: Text(val));
              }).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNumberInput({required String label, required String value, required Function(String) onChanged}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        TextFormField(
          initialValue: value,
          onChanged: onChanged,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.grey.shade50,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: _primaryColor, width: 2)),
          ),
        ),
      ],
    );
  }

  Widget _buildTextInput({required String label, required String hint}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        TextFormField(
          style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: Colors.grey.shade50,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: _primaryColor, width: 2)),
          ),
        ),
      ],
    );
  }
}

// --- Models ---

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

  static bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    return false;
  }

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    final severity = json['severity']?.toString().toLowerCase() ?? 'info';
    Color c = const Color(0xFF3B82F6);
    IconData i = Icons.info_outline;

    if (severity == 'critical') {
      c = const Color(0xFFEF4444);
      i = Icons.error_outline;
    } else if (severity == 'warning') {
      c = const Color(0xFFF59E0B);
      i = Icons.warning_amber_rounded;
    }

    String timeStr = 'Just now';
    if (json['created_at'] != null) {
      try {
        final dt = DateTime.parse(json['created_at'].toString());
        final diff = DateTime.now().difference(dt);
        if (diff.inMinutes < 1) timeStr = 'Just now';
        else if (diff.inMinutes < 60) timeStr = '${diff.inMinutes}m ago';
        else if (diff.inHours < 24) timeStr = '${diff.inHours}h ago';
        else timeStr = '${diff.inDays}d ago';
      } catch (_) {}
    }

    return AlertItem(
      id: json['id'].toString(),
      title: json['title'] ?? 'System Alert',
      type: json['sensor_type']?.toString().toUpperCase() ?? 'SYSTEM',
      timeAgo: timeStr,
      details: json['message'] ?? '',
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
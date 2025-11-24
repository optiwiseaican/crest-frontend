import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../config/constants.dart';
import '../../services/auth_service.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({Key? key}) : super(key: key);

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  // Filters
  bool _showActiveOnly = false;
  bool _audioAlerts = true;

  // Alerts data
  List<AlertItem> _alerts = [];
  bool _isLoadingAlerts = false;

  // Threshold settings
  Map<String, AlertThresholdSetting> _thresholdSettings = {};
  bool _isLoadingSettings = false;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
    _loadThresholdSettings();
  }

  // Load alerts from backend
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

  // Load threshold settings
  Future<void> _loadThresholdSettings() async {
    setState(() => _isLoadingSettings = true);

    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/alert-settings'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final settings = data['settings'] as Map<String, dynamic>;

        if (mounted) {
          setState(() {
            _thresholdSettings = {
              'ph': AlertThresholdSetting.fromJson(settings['ph'] ?? {}),
              'temperature': AlertThresholdSetting.fromJson(
                settings['temperature'] ?? {},
              ),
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

  // Save threshold settings
  Future<void> _saveThresholdSettings() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/alert-settings'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'settings': {
            'ph': _thresholdSettings['ph']?.toJson(),
            'temperature': _thresholdSettings['temperature']?.toJson(),
          },
        }),
      );

      if (response.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Threshold settings saved successfully'),
            backgroundColor: Colors.green,
          ),
        );
        _loadAlerts(); // Reload alerts after settings change
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving settings: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Dismiss alert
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

  // View alert details
  void _viewAlertDetails(AlertItem alert) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(alert.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Type: ${alert.type}'),
            Text('Time: ${alert.timeAgo}'),
            const SizedBox(height: 8),
            Text(alert.details),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredAlerts = _showActiveOnly
        ? _alerts.where((a) => a.isActive).toList()
        : _alerts;

    final activeCount = _alerts.where((a) => a.isActive).length;

    return Container(
      color: Colors.grey.shade50,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            _buildHeader(activeCount),
            const SizedBox(height: 20),

            // Controls
            _buildControls(),
            const SizedBox(height: 20),

            // Alerts List
            _isLoadingAlerts
                ? const Center(child: CircularProgressIndicator())
                : _buildAlertsList(filteredAlerts),

            const SizedBox(height: 24),

            // Alert Thresholds Section
            _buildThresholdsSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(int activeCount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Alert Center',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Monitor system alerts and notifications',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.red,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text(
                '$activeCount Active',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControls() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          // Show Active Only
          _buildToggle(
            label: 'Show Active Only',
            value: _showActiveOnly,
            onChanged: (val) => setState(() => _showActiveOnly = val),
          ),
          const SizedBox(width: 24),

          // Audio Alerts
          _buildToggle(
            label: 'Audio Alerts',
            value: _audioAlerts,
            onChanged: (val) => setState(() => _audioAlerts = val),
          ),

          const Spacer(),

          // Alert Settings Button
          OutlinedButton.icon(
            onPressed: () => _showAlertSettingsDialog(),
            icon: const Icon(Icons.settings, size: 18),
            label: const Text('Alert Settings'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.black87,
              side: BorderSide(color: Colors.grey.shade300),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggle({
    required String label,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Row(
      children: [
        Switch(
          value: value,
          onChanged: onChanged,
          activeColor: Colors.blue,
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildAlertsList(List<AlertItem> alerts) {
    if (alerts.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.check_circle, size: 64, color: Colors.green.shade300),
              const SizedBox(height: 16),
              const Text(
                'No alerts',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                'All systems operating normally',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: alerts.map((alert) => _buildAlertCard(alert)).toList(),
    );
  }

  Widget _buildAlertCard(AlertItem alert) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(color: alert.color, width: 4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: alert.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(alert.icon, color: alert.color, size: 24),
          ),
          const SizedBox(width: 16),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      alert.type,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      alert.timeAgo,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  alert.details,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 16),

          // Status badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: alert.isActive ? Colors.red : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              alert.isActive ? 'Active' : 'Resolved',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: alert.isActive ? Colors.white : Colors.grey.shade700,
              ),
            ),
          ),

          const SizedBox(width: 12),

          // Actions
          Row(
            children: [
              TextButton(
                onPressed: () => _viewAlertDetails(alert),
                child: const Text('View'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _dismissAlert(alert.id),
                child: const Text('Dismiss'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThresholdsSection() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Alert Thresholds',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 20),

          if (_isLoadingSettings)
            const Center(child: CircularProgressIndicator())
          else ...[
            // pH Sensor Threshold
            _buildThresholdCard('ph', 'Ph Sensor', 'pH'),
            const SizedBox(height: 16),

            // Temperature Sensor Threshold
            _buildThresholdCard('temperature', 'Temperature', '°C'),
            const SizedBox(height: 24),

            // Save button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saveThresholdSettings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Save Threshold Settings',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildThresholdCard(String key, String label, String unit) {
    final setting = _thresholdSettings[key] ??
        AlertThresholdSetting(
          mode: 'Both',
          minValue: 0,
          maxValue: 14,
          enabled: false,
          severity: 'Warning',
        );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 16),

          // Alert Mode Dropdown
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Alert Mode:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: setting.mode,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      items: ['Min Only', 'Max Only', 'Both'].map((mode) {
                        return DropdownMenuItem(value: mode, child: Text(mode));
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _thresholdSettings[key] = setting.copyWith(mode: value);
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Severity',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: setting.severity,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      items: ['Info', 'Warning', 'Critical'].map((severity) {
                        return DropdownMenuItem(
                          value: severity,
                          child: Text(severity),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _thresholdSettings[key] =
                              setting.copyWith(severity: value);
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Threshold inputs
          if (setting.mode == 'Both' || setting.mode == 'Min Only')
            _buildThresholdInput(
              label: 'Minimum Threshold',
              value: setting.minValue,
              unit: unit,
              onChanged: (value) {
                setState(() {
                  _thresholdSettings[key] = setting.copyWith(minValue: value);
                });
              },
            ),

          if (setting.mode == 'Both') const SizedBox(height: 16),

          if (setting.mode == 'Both' || setting.mode == 'Max Only')
            _buildThresholdInput(
              label: 'Maximum Threshold',
              value: setting.maxValue,
              unit: unit,
              onChanged: (value) {
                setState(() {
                  _thresholdSettings[key] = setting.copyWith(maxValue: value);
                });
              },
            ),

          const SizedBox(height: 16),

          // Enable toggle
          Row(
            children: [
              Switch(
                value: setting.enabled,
                onChanged: (value) {
                  setState(() {
                    _thresholdSettings[key] = setting.copyWith(enabled: value);
                  });
                },
                activeColor: Colors.blue,
              ),
              const SizedBox(width: 8),
              const Text(
                'Enable Alerts',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                ),
              ),
            ],
          ),

          // Alert Preview
          if (setting.enabled) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning, color: Colors.orange.shade700, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.black87,
                        ),
                        children: [
                          const TextSpan(
                            text: 'Alert Preview\n',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(
                            text: '$label reading exceeds configured ${setting.mode.toLowerCase()} threshold. Severity: ',
                          ),
                          TextSpan(
                            text: '${setting.severity}.',
                            style: const TextStyle(
                              color: Colors.blue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildThresholdInput({
    required String label,
    required double value,
    required String unit,
    required Function(double) onChanged,
  }) {
    final controller = TextEditingController(text: value.toString());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            hintText: 'Enter value',
            suffixText: unit,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          onChanged: (text) {
            final val = double.tryParse(text);
            if (val != null) onChanged(val);
          },
        ),
      ],
    );
  }

  void _showAlertSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Alert Settings'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: const Text('Audio Alerts'),
              value: _audioAlerts,
              onChanged: (val) {
                setState(() => _audioAlerts = val);
                Navigator.pop(context);
              },
            ),
            SwitchListTile(
              title: const Text('Show Active Only'),
              value: _showActiveOnly,
              onChanged: (val) {
                setState(() => _showActiveOnly = val);
                Navigator.pop(context);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

// Models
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

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    final type = json['type'] ?? 'system';
    final severity = json['severity'] ?? 'warning';

    Color color;
    IconData icon;

    switch (severity.toLowerCase()) {
      case 'critical':
        color = Colors.red;
        icon = Icons.error;
        break;
      case 'warning':
        color = Colors.orange;
        icon = Icons.warning;
        break;
      default:
        color = Colors.blue;
        icon = Icons.info;
    }

    return AlertItem(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      type: type,
      timeAgo: _formatTimeAgo(json['timestamp']),
      details: json['details'] ?? json['message'] ?? '',
      isActive: json['is_active'] ?? json['active'] ?? true,
      color: color,
      icon: icon,
    );
  }

  static String _formatTimeAgo(dynamic timestamp) {
    if (timestamp == null) return 'Just now';
    try {
      final date = DateTime.parse(timestamp.toString());
      final diff = DateTime.now().difference(date);

      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
      if (diff.inHours < 24) return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
      return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
    } catch (e) {
      return 'Recently';
    }
  }
}

class AlertThresholdSetting {
  final String mode; // 'Min Only', 'Max Only', 'Both'
  final double minValue;
  final double maxValue;
  final bool enabled;
  final String severity; // 'Info', 'Warning', 'Critical'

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
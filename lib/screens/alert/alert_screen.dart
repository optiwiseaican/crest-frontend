// alert_screen.dart (COMPLETE - LIQUID GLASS SINGLE SCREEN)
import 'dart:convert';
import 'dart:ui'; // Required for ImageFilter
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/constants.dart';
import '../../services/auth_service.dart';

// --- VISUAL CONSTANTS (MATCHING HOME) ---
const Color kLiquidPrimary = Color(0xFF2563EB);
const Color kTextDark = Color(0xFF1E293B);
const Color kTextLight = Color(0xFF64748B);

// --- REUSABLE GLASS COMPONENTS ---

class MeshGradientBackground extends StatelessWidget {
  const MeshGradientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
      child: Stack(
        children: [
          _buildOrb(
            top: -100,
            left: -100,
            color: Colors.blue.shade200,
            size: 600,
            opacity: 0.2,
          ),
          _buildOrb(
            bottom: -100,
            right: -100,
            color: Colors.indigo.shade200,
            size: 700,
            opacity: 0.15,
          ),
          _buildOrb(
            top: MediaQuery.of(context).size.height * 0.3,
            left: MediaQuery.of(context).size.width * 0.2,
            color: Colors.teal.shade100,
            size: 500,
            opacity: 0.2,
          ),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
            child: Container(color: Colors.white.withOpacity(0.3)),
          ),
        ],
      ),
    );
  }

  Widget _buildOrb({
    double? top,
    double? bottom,
    double? left,
    double? right,
    required Color color,
    required double size,
    required double opacity,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(opacity), Colors.transparent],
            radius: 0.65,
          ),
        ),
      ),
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double surfaceOpacity;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 20,
    this.surfaceOpacity = 0.65,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.06),
            blurRadius: 24,
            offset: const Offset(0, 12),
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(surfaceOpacity),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: Colors.white.withOpacity(0.5),
                width: 1.0,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// --- MAIN SCREEN ---

class AlertScreen extends StatefulWidget {
  const AlertScreen({Key? key}) : super(key: key);

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  List<AlertItem> _alerts = [];
  bool _isLoadingAlerts = false;
  Map<String, AlertThresholdSetting> _thresholdSettings = {};
  bool _isLoadingSettings = false;
  bool _showActiveOnly = true;

  @override
  void initState() {
    super.initState();
    _loadAlerts();
    _loadThresholdSettings();
  }

  // --- API Methods (Unchanged Logic) ---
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
        if (mounted)
          setState(() {
            _alerts = (data['alerts'] as List)
                .map((alert) => AlertItem.fromJson(alert))
                .toList();
            _isLoadingAlerts = false;
          });
      }
    } catch (_) {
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
        if (mounted)
          setState(() {
            _thresholdSettings = {
              'ph': AlertThresholdSetting.fromJson(
                data['settings']['ph'] ?? {},
              ),
            };
            _isLoadingSettings = false;
          });
      }
    } catch (_) {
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
          'settings': {'ph': _thresholdSettings['ph']?.toJson()},
        }),
      );
      if (response.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Settings saved'),
            backgroundColor: Colors.green,
          ),
        );
        _loadAlerts();
      }
    } catch (_) {}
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
    } catch (_) {}
  }

  // --- UI BUILD ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 1. Liquid Background
          const Positioned.fill(child: MeshGradientBackground()),

          // 2. Main Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 20),

                  // This Expanded + LayoutBuilder ensures we fit the screen
                  // and panels scroll internally
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // Wide Layout (Desktop/Tablet)
                        if (constraints.maxWidth > 850) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 380, child: _buildConfigPanel()),
                              const SizedBox(width: 24),
                              Expanded(child: _buildAlertsPanel()),
                            ],
                          );
                        }
                        // Narrow Layout (Mobile - Stacked but fit height)
                        else {
                          return Column(
                            children: [
                              Expanded(flex: 5, child: _buildConfigPanel()),
                              const SizedBox(height: 16),
                              Expanded(flex: 6, child: _buildAlertsPanel()),
                            ],
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
          children: const [
            Text(
              'System Monitoring',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: kTextDark,
                letterSpacing: -0.5,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Real-time alerts and configuration',
              style: TextStyle(
                fontSize: 13,
                color: kTextLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        if (activeCount > 0)
          GlassContainer(
            borderRadius: 30,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            surfaceOpacity: 0.8,
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: Colors.red,
                ),
                const SizedBox(width: 6),
                Text(
                  '$activeCount Issues',
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // --- CONFIG PANEL (Left) ---
  Widget _buildConfigPanel() {
    return GlassContainer(
      padding: EdgeInsets.zero, // Padding handled internally
      child: Column(
        children: [
          // Fixed Header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, color: kLiquidPrimary, size: 18),
                const SizedBox(width: 8),
                const Text(
                  'Configuration',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: kTextDark,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: kTextLight.withOpacity(0.2)),

          // Scrollable Form
          Expanded(
            child: _isLoadingSettings
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: _buildPhSettingsForm(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhSettingsForm() {
    final setting =
        _thresholdSettings['ph'] ??
        AlertThresholdSetting(
          mode: 'Both',
          minValue: 0,
          maxValue: 14,
          enabled: false,
          severity: 'Warning',
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "pH Sensor Thresholds",
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: kTextLight.withOpacity(0.8),
          ),
        ),
        const SizedBox(height: 12),

        _buildCompactDropdown(
          label: 'Alert Mode',
          value: setting.mode,
          items: ['Min Only', 'Max Only', 'Both', 'Event Specific'],
          onChanged: (val) {
            if (val != null)
              setState(
                () => _thresholdSettings['ph'] = setting.copyWith(mode: val),
              );
          },
        ),
        const SizedBox(height: 12),

        if (setting.mode != 'Event Specific')
          Row(
            children: [
              if (setting.mode != 'Max Only')
                Expanded(
                  child: _buildCompactNumberInput(
                    label: 'Min',
                    value: setting.minValue.toString(),
                    onChanged: (val) => setState(
                      () => _thresholdSettings['ph'] = setting.copyWith(
                        minValue: double.tryParse(val) ?? 0,
                      ),
                    ),
                  ),
                ),
              if (setting.mode == 'Both') const SizedBox(width: 12),
              if (setting.mode != 'Min Only')
                Expanded(
                  child: _buildCompactNumberInput(
                    label: 'Max',
                    value: setting.maxValue.toString(),
                    onChanged: (val) => setState(
                      () => _thresholdSettings['ph'] = setting.copyWith(
                        maxValue: double.tryParse(val) ?? 14,
                      ),
                    ),
                  ),
                ),
            ],
          ),

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: _buildCompactDropdown(
                label: 'Severity',
                value: setting.severity,
                items: ['Info', 'Warning', 'Critical'],
                onChanged: (val) {
                  if (val != null)
                    setState(
                      () => _thresholdSettings['ph'] = setting.copyWith(
                        severity: val,
                      ),
                    );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: kTextLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white.withOpacity(0.6)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          setting.enabled ? 'On' : 'Off',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kTextDark,
                          ),
                        ),
                        Transform.scale(
                          scale: 0.7,
                          child: Switch(
                            value: setting.enabled,
                            onChanged: (val) => setState(
                              () => _thresholdSettings['ph'] = setting.copyWith(
                                enabled: val,
                              ),
                            ),
                            activeColor: kLiquidPrimary,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // Preview Box
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green.withOpacity(0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 14, color: Colors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'If pH > ${setting.maxValue} or < ${setting.minValue}, trigger ${setting.severity}.',
                  style: TextStyle(
                    color: Colors.green.shade900,
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        SizedBox(
          width: double.infinity,
          height: 36,
          child: ElevatedButton(
            onPressed: _saveThresholdSettings,
            style: ElevatedButton.styleFrom(
              backgroundColor: kLiquidPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 2,
              shadowColor: kLiquidPrimary.withOpacity(0.3),
            ),
            child: const Text(
              'Save Changes',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  // --- ALERTS PANEL (Right) ---
  Widget _buildAlertsPanel() {
    final filteredAlerts = _showActiveOnly
        ? _alerts.where((a) => a.isActive).toList()
        : _alerts;

    return GlassContainer(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Fixed Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      color: Colors.orange,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Recent Alerts',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: kTextDark,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      'Active Only',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: kTextLight,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Transform.scale(
                      scale: 0.7,
                      child: Switch(
                        value: _showActiveOnly,
                        onChanged: (val) =>
                            setState(() => _showActiveOnly = val),
                        activeColor: kLiquidPrimary,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: kTextLight.withOpacity(0.2)),

          // Scrollable List
          Expanded(
            child: _isLoadingAlerts
                ? const Center(child: CircularProgressIndicator())
                : filteredAlerts.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 36,
                          color: Colors.green.withOpacity(0.5),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'System Healthy',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: kTextDark,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: filteredAlerts.length,
                    separatorBuilder: (context, index) =>
                        Divider(height: 1, color: kTextLight.withOpacity(0.1)),
                    itemBuilder: (context, index) =>
                        _buildAlertItem(filteredAlerts[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertItem(AlertItem alert) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: alert.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(alert.icon, color: alert.color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      alert.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: kTextDark,
                      ),
                    ),
                    Text(
                      alert.timeAgo,
                      style: TextStyle(color: kTextLight, fontSize: 10),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  alert.details,
                  style: TextStyle(
                    color: kTextLight,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
                if (alert.isActive) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => _dismissAlert(alert.id),
                    child: Text(
                      'Dismiss',
                      style: TextStyle(
                        color: kTextLight,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- HELPERS (Glassified) ---

  Widget _buildCompactDropdown({
    required String label,
    required String value,
    required List<String> items,
    required Function(String?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: kTextLight,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withOpacity(0.6)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              style: TextStyle(
                color: kTextDark,
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
              items: items
                  .map(
                    (String val) =>
                        DropdownMenuItem(value: val, child: Text(val)),
                  )
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactNumberInput({
    required String label,
    required String value,
    required Function(String) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: kTextLight,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 36,
          child: TextFormField(
            initialValue: value,
            onChanged: onChanged,
            keyboardType: TextInputType.number,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: kTextDark,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white.withOpacity(0.5),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 0,
              ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.6)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.white.withOpacity(0.6)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: kLiquidPrimary, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// --- MODELS ---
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
      final diff = DateTime.now().difference(
        DateTime.parse(json['created_at'].toString()),
      );
      if (diff.inMinutes < 60)
        timeStr = '${diff.inMinutes}m ago';
      else if (diff.inHours < 24)
        timeStr = '${diff.inHours}h ago';
      else
        timeStr = '${diff.inDays}d ago';
    }
    return AlertItem(
      id: json['id'].toString(),
      title: json['title'] ?? 'Alert',
      type: 'SYSTEM',
      timeAgo: timeStr,
      details: json['message'] ?? '',
      isActive: json['is_active'] == true,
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

  factory AlertThresholdSetting.fromJson(Map<String, dynamic> json) =>
      AlertThresholdSetting(
        mode: json['mode'] ?? 'Both',
        minValue: (json['min_value'] ?? 0).toDouble(),
        maxValue: (json['max_value'] ?? 14).toDouble(),
        enabled: json['enabled'] ?? false,
        severity: json['severity'] ?? 'Warning',
      );

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'min_value': minValue,
    'max_value': maxValue,
    'enabled': enabled,
    'severity': severity,
  };

  AlertThresholdSetting copyWith({
    String? mode,
    double? minValue,
    double? maxValue,
    bool? enabled,
    String? severity,
  }) => AlertThresholdSetting(
    mode: mode ?? this.mode,
    minValue: minValue ?? this.minValue,
    maxValue: maxValue ?? this.maxValue,
    enabled: enabled ?? this.enabled,
    severity: severity ?? this.severity,
  );
}

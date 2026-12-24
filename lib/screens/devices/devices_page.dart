import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:intl/intl.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../utils/json_parse.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import '../probes/probes_screen.dart';

/// One sensor input as listed by `/api/devices`.
class Device {
  final int? id;
  final String sensorId;
  final String name;
  final String type;
  final String connectionType;
  final String? hardwarePort;
  final String? serialNumber;
  final bool isConnected;
  final DateTime? lastConnected;
  final String? firmwareVersion;
  final double? batteryLevel;

  const Device({
    required this.id,
    required this.sensorId,
    required this.name,
    required this.type,
    required this.connectionType,
    required this.hardwarePort,
    required this.serialNumber,
    required this.isConnected,
    required this.lastConnected,
    required this.firmwareVersion,
    required this.batteryLevel,
  });

  factory Device.fromJson(Map<String, dynamic> json) {
    final sensorId = parseStringOrNull(json['sensor_id']) ?? parseString(json['device_id']);
    return Device(
      id: parseIntOrNull(json['id']),
      sensorId: sensorId,
      name: parseString(json['name'], fallback: sensorId),
      type: parseString(json['type'], fallback: 'Sensor'),
      connectionType: parseString(json['connection_type'], fallback: 'Wired'),
      hardwarePort: parseStringOrNull(json['hardware_port']),
      serialNumber: parseStringOrNull(json['serial_number']),
      isConnected: parseString(json['status']).toLowerCase() == 'connected',
      lastConnected: parseDateTime(json['last_connected']),
      firmwareVersion: parseStringOrNull(json['firmware_version']),
      batteryLevel: parseDoubleOrNull(json['battery_level']),
    );
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [name, sensorId, type, hardwarePort ?? '', serialNumber ?? '']
        .any((field) => field.toLowerCase().contains(q));
  }
}

/// One row of the sensor connection history.
class ConnectionHistory {
  final String sensorId;
  final String sensorName;
  final String action;
  final String? performedBy;
  final DateTime? timestamp;

  const ConnectionHistory({
    required this.sensorId,
    required this.sensorName,
    required this.action,
    required this.performedBy,
    required this.timestamp,
  });

  factory ConnectionHistory.fromJson(Map<String, dynamic> json) {
    final sensorId =
        parseStringOrNull(json['sensor_id']) ?? parseString(json['device_id'], fallback: '-');
    return ConnectionHistory(
      sensorId: sensorId,
      sensorName: parseStringOrNull(json['sensor_name']) ??
          parseStringOrNull(json['device_name']) ??
          sensorId,
      action: parseString(json['action'], fallback: 'updated'),
      performedBy: parseStringOrNull(json['performed_by']),
      timestamp: parseDateTime(json['timestamp']),
    );
  }

  /// "manual_remap" -> "Manual remap".
  String get actionLabel {
    final words = action.replaceAll('_', ' ').trim();
    return words.isEmpty ? 'Updated' : words[0].toUpperCase() + words.substring(1);
  }
}

final DateFormat _deviceTimeFormat = DateFormat('dd MMM yyyy, HH:mm');

String _formatDeviceTime(DateTime? at) => at == null ? 'Never' : _deviceTimeFormat.format(at);

/// Sensor inputs: status, connect / disconnect / scan, and the connection
/// history. Shown inside the dashboard shell (no Scaffold of its own).
/// Viewing needs `view_device_status`; actions need `reconnect_sensor`.
class DevicesPage extends StatefulWidget {
  const DevicesPage({super.key});

  @override
  State<DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<DevicesPage> {
  final _searchController = TextEditingController();

  List<Device> _devices = const [];
  List<ConnectionHistory> _history = const [];
  bool _loading = true;
  bool _scanning = false;
  String? _error;
  String? _historyError;
  String _query = '';
  final Set<String> _busySensorIds = {};

  /// The probe registry is shown in place of this page.
  bool _showProbes = false;

  bool get _canConnect => AuthService.can('reconnect_sensor');

  @override
  void initState() {
    super.initState();
    // The on-screen keyboard writes to the controller, so listen to it
    // rather than to the field's own change callback.
    _searchController.addListener(_onSearchChanged);
    _load();
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (_searchController.text != _query) setState(() => _query = _searchController.text);
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final data = await ApiClient.getMap('/api/devices');
      final devices = [
        for (final device in asJsonList(data['devices']))
          if (device is Map) Device.fromJson(asJsonMap(device)),
      ];
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
      return;
    }

    try {
      final data = await ApiClient.getMap('/api/devices/connection-history', query: {'limit': 50});
      final history = [
        for (final row in asJsonList(data['history']))
          if (row is Map) ConnectionHistory.fromJson(asJsonMap(row)),
      ];
      if (!mounted) return;
      setState(() {
        _history = history;
        _historyError = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _historyError = e.userMessage);
    }
  }

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final data = asJsonMap(await ApiClient.post('/api/devices/scan'));
      final detected = asJsonMap(data['detected_sensors']);
      if (!mounted) return;
      AppSnack.success(
        context,
        'Scan completed: ${parseInt(detected['connected_count'])} of '
        '${parseInt(detected['total'])} sensors detected',
      );
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _setConnected(Device device, bool connect) async {
    if (_busySensorIds.contains(device.sensorId)) return;
    setState(() => _busySensorIds.add(device.sensorId));
    try {
      await ApiClient.post(
        '/api/devices/${Uri.encodeComponent(device.sensorId)}/${connect ? 'connect' : 'disconnect'}',
      );
      if (!mounted) return;
      AppSnack.success(context, '${device.name} ${connect ? 'connected' : 'disconnected'}');
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _busySensorIds.remove(device.sensorId));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showProbes) {
      return ProbesScreen(
        onBack: () {
          setState(() => _showProbes = false);
          _load(quiet: true);
        },
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(wide),
            const SizedBox(height: 10),
            Expanded(child: _buildBody(wide)),
          ],
        );
      },
    );
  }

  Widget _buildHeader(bool wide) {
    final connected = _devices.where((d) => d.isConnected).length;
    return Row(
      children: [
        Text(
          _error != null || _loading ? '' : '$connected of ${_devices.length} connected',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textMedium,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 260 : 180),
              child: OnscreenKeyboardTextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 13, color: AppColors.textDark),
                decoration: appInputDecoration(
                  'Search',
                  icon: Icons.search_rounded,
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: _searchController.clear,
                        ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
        ),
        // The probe registry: which probe is in service on which sensor.
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: OutlinedButton.icon(
            onPressed: () => setState(() => _showProbes = true),
            icon: const Icon(Icons.science_outlined, size: 16),
            label: const Text('Probes', style: TextStyle(fontSize: 13)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            ),
          ),
        ),
        if (_canConnect)
          ElevatedButton.icon(
            onPressed: _scanning || _loading ? null : _scan,
            icon: _scanning
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.radar_rounded, size: 16),
            label: Text(_scanning ? 'Scanning...' : 'Scan', style: const TextStyle(fontSize: 13)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
          ),
      ],
    );
  }

  Widget _buildBody(bool wide) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _load);

    final devices = _devices.where((d) => d.matches(_query)).toList();
    final deviceCards = devices.isEmpty
        ? <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: EmptyState(
                icon: Icons.sensors_off_rounded,
                message: _devices.isEmpty ? 'No sensors configured' : 'No sensor matches "$_query"',
              ),
            ),
          ]
        : [for (final device in devices) _buildDeviceCard(device)];

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 6, child: ListView(padding: EdgeInsets.zero, children: deviceCards)),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: GlassContainer(
              padding: EdgeInsets.zero,
              borderRadius: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _historyTitle(),
                  const Divider(height: 1, color: AppColors.border),
                  Expanded(
                    child: ListView(padding: EdgeInsets.zero, children: _historyRows()),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // Narrow screens: the history follows the sensors in one scrolling list.
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ...deviceCards,
        GlassContainer(
          padding: EdgeInsets.zero,
          borderRadius: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _historyTitle(),
              const Divider(height: 1, color: AppColors.border),
              ..._historyRows(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeviceCard(Device device) {
    final busy = _busySensorIds.contains(device.sensorId);
    final color = device.isConnected ? AppColors.success : AppColors.textLight;
    final details = <String>[
      device.type,
      device.connectionType,
      if (device.hardwarePort != null) 'Port ${device.hardwarePort}',
      if (device.serialNumber != null) 'Device ID ${device.serialNumber}',
      if (device.firmwareVersion != null) 'Firmware ${device.firmwareVersion}',
      if (device.batteryLevel != null) 'Battery ${device.batteryLevel!.toStringAsFixed(0)}%',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassContainer(
        borderRadius: 14,
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            Icon(
              device.isConnected ? Icons.sensors_rounded : Icons.sensors_off_rounded,
              color: color,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          device.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          device.isConnected ? 'Connected' : 'Disconnected',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: device.isConnected ? AppColors.success : AppColors.textMedium,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details.join('  •  '),
                    style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                  ),
                  Text(
                    'Last connected: ${_formatDeviceTime(device.lastConnected)}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                  ),
                ],
              ),
            ),
            if (_canConnect) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 112,
                height: 40,
                child: busy
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : OutlinedButton(
                        onPressed: () => _setConnected(device, !device.isConnected),
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor:
                              device.isConnected ? AppColors.error : AppColors.accent,
                        ),
                        child: Text(
                          device.isConnected ? 'Disconnect' : 'Connect',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _historyTitle() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.history_rounded, size: 18, color: AppColors.primary),
          SizedBox(width: 8),
          Text(
            'Connection History',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textDark),
          ),
        ],
      ),
    );
  }

  List<Widget> _historyRows() {
    if (_historyError != null) {
      return [
        Padding(
          padding: const EdgeInsets.all(12),
          child: ErrorRetry(message: _historyError!, onRetry: () => _load(quiet: true)),
        ),
      ];
    }
    if (_history.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: EmptyState(icon: Icons.history_toggle_off_rounded, message: 'No history yet'),
        ),
      ];
    }
    return [
      for (final entry in _history)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${entry.sensorName} - ${entry.actionLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              Text(
                [
                  _formatDeviceTime(entry.timestamp),
                  if (entry.performedBy != null) 'by ${entry.performedBy}' else 'automatic',
                ].join('  •  '),
                style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
              ),
            ],
          ),
        ),
    ];
  }
}

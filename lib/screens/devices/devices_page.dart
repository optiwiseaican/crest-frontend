// devices_page.dart (COMPLETE - LIQUID GLASS SINGLE SCREEN)
import 'dart:async';
import 'dart:convert';
import 'dart:ui'; // Required for ImageFilter

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../config/constants.dart';
import '../../services/auth_service.dart';

// --- VISUAL CONSTANTS ---
const Color kLiquidPrimary = Color(0xFF0EA5E9); // Sky Blue for Devices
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
            color: Colors.cyan.shade200,
            size: 600,
            opacity: 0.2,
          ),
          _buildOrb(
            bottom: -100,
            right: -100,
            color: Colors.blue.shade200,
            size: 700,
            opacity: 0.15,
          ),
          _buildOrb(
            top: MediaQuery.of(context).size.height * 0.3,
            left: MediaQuery.of(context).size.width * 0.2,
            color: Colors.purple.shade100,
            size: 500,
            opacity: 0.2,
          ),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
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

// --- MAIN PAGE ---

class DevicesPage extends StatefulWidget {
  const DevicesPage({Key? key}) : super(key: key);

  @override
  State<DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<DevicesPage> {
  List<Device> _devices = [];
  List<ConnectionHistory> _connectionHistory = [];
  DeviceStatistics? _statistics;
  bool _isLoading = true;
  bool _isScanning = false;
  Device? _selectedDevice;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --- API CALLS (Unchanged logic) ---
  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await Future.wait([
      _loadDevices(),
      _loadConnectionHistory(),
      _loadStatistics(),
    ]);
    setState(() => _isLoading = false);
  }

  Future<void> _loadDevices() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/devices'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted)
          setState(
            () => _devices = (data['devices'] as List)
                .map((d) => Device.fromJson(d))
                .toList(),
          );
      }
    } catch (_) {}
  }

  Future<void> _loadConnectionHistory() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/devices/connection-history'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted)
          setState(
            () => _connectionHistory = (data['history'] as List)
                .map((h) => ConnectionHistory.fromJson(h))
                .toList(),
          );
      }
    } catch (_) {}
  }

  Future<void> _loadStatistics() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      final response = await http.get(
        Uri.parse('${AppConstants.baseUrl}/api/devices/statistics'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted)
          setState(() => _statistics = DeviceStatistics.fromJson(data));
      }
    } catch (_) {}
  }

  Future<void> _scanForDevices() async {
    setState(() => _isScanning = true);
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/devices/scan'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        await Future.delayed(const Duration(seconds: 2));
        await _loadDevices();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Scan completed'),
              backgroundColor: Colors.green,
            ),
          );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Scan failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
    } finally {
      setState(() => _isScanning = false);
    }
  }

  Future<void> _connectDevice(Device device) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      final response = await http.post(
        Uri.parse(
          '${AppConstants.baseUrl}/api/devices/${device.deviceId}/connect',
        ),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        await _loadData();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Connected to ${device.name}'),
              backgroundColor: Colors.green,
            ),
          );
      }
    } catch (_) {}
  }

  Future<void> _disconnectDevice(Device device) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      final response = await http.post(
        Uri.parse(
          '${AppConstants.baseUrl}/api/devices/${device.deviceId}/disconnect',
        ),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        await _loadData();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Disconnected from ${device.name}'),
              backgroundColor: Colors.orange,
            ),
          );
      }
    } catch (_) {}
  }

  List<Device> get _filteredDevices {
    if (_searchQuery.isEmpty) return _devices;
    return _devices
        .where(
          (device) =>
              device.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              device.deviceId.toLowerCase().contains(
                _searchQuery.toLowerCase(),
              ) ||
              device.type.toLowerCase().contains(_searchQuery.toLowerCase()),
        )
        .toList();
  }

  // --- UI BUILD ---
  @override
  Widget build(BuildContext context) {
    if (_selectedDevice != null) return _buildDeviceDetails();

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: MeshGradientBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 24),

                  // Main Content Layout (Split Screen)
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // Wide Screen (>900px): Side by Side
                        if (constraints.maxWidth > 900) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Left: Device List (Primary)
                              Expanded(flex: 3, child: _buildDeviceListPanel()),
                              const SizedBox(width: 24),
                              // Right: Stats + History (Secondary)
                              Expanded(flex: 2, child: _buildSidebarPanel()),
                            ],
                          );
                        } else {
                          // Narrow Screen: Stacked
                          return Column(
                            children: [
                              _buildStatisticsRow(),
                              // Horizontal row for stats
                              const SizedBox(height: 16),
                              Expanded(child: _buildDeviceListPanel()),
                              // Expanded Device List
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
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              'Device Pairing',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: kTextDark,
                letterSpacing: -0.5,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Manage connections and Bluetooth pairings',
              style: TextStyle(
                fontSize: 13,
                color: kTextLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        ElevatedButton.icon(
          onPressed: _isScanning ? null : _scanForDevices,
          icon: _isScanning
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.bluetooth_searching, size: 16),
          label: Text(
            _isScanning ? 'Scanning...' : 'Scan Devices',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: kLiquidPrimary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            elevation: 4,
            shadowColor: kLiquidPrimary.withOpacity(0.4),
          ),
        ),
      ],
    );
  }

  // --- PANEL 1: DEVICES LIST ---
  Widget _buildDeviceListPanel() {
    return Column(
      children: [
        // Search Bar
        GlassContainer(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          borderRadius: 14,
          child: Row(
            children: [
              Icon(Icons.search, color: kTextLight.withOpacity(0.6)),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: 'Search devices...',
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  style: const TextStyle(fontSize: 14),
                  onChanged: (value) => setState(() => _searchQuery = value),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // The List
        Expanded(
          child: GlassContainer(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                // Table Header
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(flex: 2, child: _buildTableHeader('Name')),
                      Expanded(flex: 2, child: _buildTableHeader('Type')),
                      Expanded(flex: 2, child: _buildTableHeader('Status')),
                      const SizedBox(width: 40), // Space for arrow
                    ],
                  ),
                ),
                Divider(height: 1, color: kTextLight.withOpacity(0.2)),

                // List
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _filteredDevices.isEmpty
                      ? Center(
                          child: Text(
                            "No devices found",
                            style: TextStyle(
                              color: kTextLight.withOpacity(0.7),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.zero,
                          itemCount: _filteredDevices.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: kTextLight.withOpacity(0.1),
                          ),
                          itemBuilder: (context, index) =>
                              _buildDeviceRow(_filteredDevices[index]),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- PANEL 2: SIDEBAR (STATS + HISTORY) ---
  Widget _buildSidebarPanel() {
    return Column(
      children: [
        _buildStatisticsRow(), // Reused stats
        const SizedBox(height: 24),
        Expanded(
          child: GlassContainer(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: const [
                      Icon(Icons.history_rounded, size: 18, color: kTextDark),
                      SizedBox(width: 8),
                      Text(
                        'Connection History',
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
                Expanded(
                  child: ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: _connectionHistory.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: kTextLight.withOpacity(0.1)),
                    itemBuilder: (context, index) =>
                        _buildHistoryRow(_connectionHistory[index]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- WIDGET COMPONENTS ---

  Widget _buildStatisticsRow() {
    if (_statistics == null) return const SizedBox();
    return Row(
      children: [
        Expanded(
          child: _buildGlassStatCard(
            'Total',
            _statistics!.totalDevices.toString(),
            Colors.blue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildGlassStatCard(
            'Connected',
            _statistics!.connected.toString(),
            Colors.green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildGlassStatCard(
            'Offline',
            _statistics!.disconnected.toString(),
            Colors.red,
          ),
        ),
      ],
    );
  }

  Widget _buildGlassStatCard(String title, String value, Color color) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      borderRadius: 16,
      surfaceOpacity: 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              color: kTextLight,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeader(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: kTextDark.withOpacity(0.7),
      ),
    );
  }

  Widget _buildDeviceRow(Device device) {
    final isConnected = device.status == 'Connected';
    return InkWell(
      onTap: () => setState(() => _selectedDevice = device),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kTextDark,
                    ),
                  ),
                  Text(
                    device.deviceId,
                    style: TextStyle(fontSize: 11, color: kTextLight),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                device.type,
                style: TextStyle(fontSize: 12, color: kTextDark),
              ),
            ),
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isConnected ? Colors.green : Colors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    device.status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isConnected
                          ? Colors.green.shade700
                          : Colors.red.shade700,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: kTextLight.withOpacity(0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryRow(ConnectionHistory history) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                history.deviceName,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kTextDark,
                ),
              ),
              Text(
                DateFormat('MMM dd, HH:mm').format(history.timestamp),
                style: TextStyle(fontSize: 10, color: kTextLight),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: (history.status == 'Success' ? Colors.green : Colors.red)
                  .withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              history.action,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: history.status == 'Success' ? Colors.green : Colors.red,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- DEVICE DETAILS VIEW (Full Screen Overlay) ---
  Widget _buildDeviceDetails() {
    final device = _selectedDevice!;
    final isConnected = device.status == 'Connected';

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: MeshGradientBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  // Back Header
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => setState(() => _selectedDevice = null),
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 18,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.all(10),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        'Device Details',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: kTextDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // Detail Card
                  GlassContainer(
                    width: double.infinity,
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  device.name,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: kTextDark,
                                  ),
                                ),
                                Text(
                                  device.deviceId,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: kTextLight,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.5),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _getConnectionIcon(device.connectionType),
                                color: kLiquidPrimary,
                                size: 28,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 32),
                        const Divider(),
                        const SizedBox(height: 24),
                        _buildDetailItem('Type', device.type),
                        _buildDetailItem(
                          'Status',
                          device.status,
                          isStatus: true,
                          isConnected: isConnected,
                        ),
                        _buildDetailItem(
                          'Last Connected',
                          device.lastConnected != null
                              ? DateFormat(
                                  'MMM dd, yyyy HH:mm',
                                ).format(device.lastConnected!)
                              : 'Never',
                        ),
                        _buildDetailItem(
                          'Firmware',
                          device.firmwareVersion ?? 'N/A',
                        ),
                        _buildDetailItem(
                          'Battery',
                          device.batteryLevel != null
                              ? '${device.batteryLevel!.toStringAsFixed(0)}%'
                              : 'N/A',
                        ),

                        const SizedBox(height: 40),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: () {
                              if (isConnected)
                                _disconnectDevice(device);
                              else
                                _connectDevice(device);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isConnected
                                  ? Colors.red.shade400
                                  : Colors.green.shade500,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 4,
                            ),
                            child: Text(
                              isConnected
                                  ? 'Disconnect Device'
                                  : 'Connect Device',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildDetailItem(
    String label,
    String value, {
    bool isStatus = false,
    bool isConnected = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: kTextLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          isStatus
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isConnected
                        ? Colors.green.withOpacity(0.1)
                        : Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isConnected
                          ? Colors.green.withOpacity(0.2)
                          : Colors.red.withOpacity(0.2),
                    ),
                  ),
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isConnected
                          ? Colors.green.shade700
                          : Colors.red.shade700,
                    ),
                  ),
                )
              : Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kTextDark,
                  ),
                ),
        ],
      ),
    );
  }

  IconData _getConnectionIcon(String type) {
    switch (type.toLowerCase()) {
      case 'bluetooth':
        return Icons.bluetooth_audio_rounded;
      case 'usb':
        return Icons.usb_rounded;
      case 'wi-fi':
        return Icons.wifi_rounded;
      default:
        return Icons.cable_rounded;
    }
  }
}

// --- MODELS (Unchanged) ---
class Device {
  final int id;
  final String deviceId;
  final String name;
  final String type;
  final String connectionType;
  final String status;
  final DateTime? lastConnected;
  final String? firmwareVersion;
  final double? batteryLevel;

  Device({
    required this.id,
    required this.deviceId,
    required this.name,
    required this.type,
    required this.connectionType,
    required this.status,
    this.lastConnected,
    this.firmwareVersion,
    this.batteryLevel,
  });

  factory Device.fromJson(Map<String, dynamic> json) => Device(
    id: json['id'],
    deviceId: json['device_id'],
    name: json['name'],
    type: json['type'],
    connectionType: json['connection_type'],
    status: json['status'],
    lastConnected: json['last_connected'] != null
        ? DateTime.parse(json['last_connected'])
        : null,
    firmwareVersion: json['firmware_version'],
    batteryLevel: json['battery_level']?.toDouble(),
  );
}

class ConnectionHistory {
  final int id;
  final String deviceId;
  final String deviceName;
  final String action;
  final String status;
  final String? performedBy;
  final DateTime timestamp;

  ConnectionHistory({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.action,
    required this.status,
    this.performedBy,
    required this.timestamp,
  });

  factory ConnectionHistory.fromJson(Map<String, dynamic> json) =>
      ConnectionHistory(
        id: json['id'],
        deviceId: json['device_id'] ?? '',
        deviceName: json['device_name'] ?? 'Unknown',
        action: json['action'],
        status: json['status'],
        performedBy: json['performed_by'],
        timestamp: DateTime.parse(json['timestamp']),
      );
}

class DeviceStatistics {
  final int totalDevices;
  final int connected;
  final int disconnected;

  DeviceStatistics({
    required this.totalDevices,
    required this.connected,
    required this.disconnected,
  });

  factory DeviceStatistics.fromJson(Map<String, dynamic> json) =>
      DeviceStatistics(
        totalDevices: json['total_devices'],
        connected: json['connected'],
        disconnected: json['disconnected'],
      );
}

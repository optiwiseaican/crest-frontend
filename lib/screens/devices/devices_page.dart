import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../config/constants.dart';
import '../../services/auth_service.dart';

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
        if (mounted) {
          setState(() {
            _devices = (data['devices'] as List)
                .map((d) => Device.fromJson(d))
                .toList();
          });
        }
      }
    } catch (e) {
      print('Error loading devices: $e');
    }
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
        if (mounted) {
          setState(() {
            _connectionHistory = (data['history'] as List)
                .map((h) => ConnectionHistory.fromJson(h))
                .toList();
          });
        }
      }
    } catch (e) {
      print('Error loading connection history: $e');
    }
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
        if (mounted) {
          setState(() {
            _statistics = DeviceStatistics.fromJson(data);
          });
        }
      }
    } catch (e) {
      print('Error loading statistics: $e');
    }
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

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Scan completed'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Scan failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isScanning = false);
    }
  }

  Future<void> _connectDevice(Device device) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/devices/${device.deviceId}/connect'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        await _loadData();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Connected to ${device.name}'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Connection failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _disconnectDevice(Device device) async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;

      final response = await http.post(
        Uri.parse('${AppConstants.baseUrl}/api/devices/${device.deviceId}/disconnect'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        await _loadData();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Disconnected from ${device.name}'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Disconnection failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  List<Device> get _filteredDevices {
    if (_searchQuery.isEmpty) return _devices;
    return _devices.where((device) {
      return device.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          device.deviceId.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          device.type.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_selectedDevice != null) {
      return _buildDeviceDetails();
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          const SizedBox(height: 24),
          _buildSearchBar(),
          const SizedBox(height: 24),
          _buildStatisticsCards(),
          const SizedBox(height: 24),
          _buildDevicesTable(),
          const SizedBox(height: 32),
          _buildConnectionHistory(),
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
          children: [
            const Text(
              'Device Connection & Pairing',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0EA5E9),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Manage sensor connections and device pairing',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
          ],
        ),
        ElevatedButton.icon(
          onPressed: _isScanning ? null : _scanForDevices,
          icon: _isScanning
              ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          )
              : const Icon(Icons.bluetooth_searching, size: 18),
          label: Text(_isScanning ? 'Scanning...' : 'Scan for Devices'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0EA5E9),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Search devices...',
          border: InputBorder.none,
          icon: Icon(Icons.search, color: Colors.grey.shade400),
        ),
        onChanged: (value) => setState(() => _searchQuery = value),
      ),
    );
  }

  Widget _buildStatisticsCards() {
    if (_statistics == null) return const SizedBox();

    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Total Devices',
            _statistics!.totalDevices.toString(),
            Colors.blue.shade700,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Connected',
            _statistics!.connected.toString(),
            Colors.green.shade700,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Disconnected',
            _statistics!.disconnected.toString(),
            Colors.red.shade700,
          ),
        ),
        const Expanded(child: SizedBox()),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildDevicesTable() {
    final filteredDevices = _filteredDevices;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(flex: 2, child: _buildTableHeader('Device ID')),
                Expanded(flex: 2, child: _buildTableHeader('Name')),
                Expanded(flex: 2, child: _buildTableHeader('Type')),
                Expanded(flex: 2, child: _buildTableHeader('Connection')),
                Expanded(flex: 2, child: _buildTableHeader('Status')),
              ],
            ),
          ),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredDevices.length,
            itemBuilder: (context, index) => _buildDeviceRow(filteredDevices[index]),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeader(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1F2937)),
    );
  }

  Widget _buildDeviceRow(Device device) {
    final isConnected = device.status == 'Connected';

    return InkWell(
      onTap: () => setState(() => _selectedDevice = device),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
        ),
        child: Row(
          children: [
            Expanded(flex: 2, child: Text(device.deviceId, style: const TextStyle(fontSize: 13))),
            Expanded(flex: 2, child: Text(device.name, style: const TextStyle(fontSize: 13))),
            Expanded(flex: 2, child: Text(device.type, style: const TextStyle(fontSize: 13))),
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Icon(_getConnectionIcon(device.connectionType), size: 16, color: Colors.grey.shade600),
                  const SizedBox(width: 6),
                  Text(device.connectionType, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isConnected ? Colors.green.shade50 : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  device.status,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isConnected ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceDetails() {
    final device = _selectedDevice!;
    final isConnected = device.status == 'Connected';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _selectedDevice = null),
                icon: const Icon(Icons.arrow_back),
              ),
              const SizedBox(width: 16),
              const Text('Device Details', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(device.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(device.deviceId, style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        if (isConnected) {
                          _disconnectDevice(device);
                        } else {
                          _connectDevice(device);
                        }
                      },
                      icon: Icon(isConnected ? Icons.link_off : Icons.link, size: 18),
                      label: Text(isConnected ? 'Disconnect' : 'Connect'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isConnected ? Colors.red.shade600 : Colors.green.shade600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 24),
                _buildDetailRow('Type', device.type),
                _buildDetailRow('Connection Type', device.connectionType),
                _buildDetailRow('Status', device.status),
                _buildDetailRow(
                  'Last Connected',
                  device.lastConnected != null
                      ? DateFormat('MMM dd, yyyy HH:mm').format(device.lastConnected!)
                      : 'Never',
                ),
                _buildDetailRow('Firmware Version', device.firmwareVersion ?? 'N/A'),
                _buildDetailRow(
                  'Battery Level',
                  device.batteryLevel != null ? '${device.batteryLevel!.toStringAsFixed(0)}%' : 'N/A',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(width: 150, child: Text(label, style: TextStyle(fontSize: 14, color: Colors.grey.shade600))),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildConnectionHistory() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'Connection History',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey.shade900),
            ),
          ),
          const Divider(height: 1),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(flex: 2, child: _buildTableHeader('Date & Time')),
                Expanded(flex: 2, child: _buildTableHeader('Device')),
                Expanded(flex: 2, child: _buildTableHeader('Action')),
                Expanded(flex: 2, child: _buildTableHeader('Status')),
              ],
            ),
          ),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _connectionHistory.length,
            itemBuilder: (context, index) => _buildHistoryRow(_connectionHistory[index]),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryRow(ConnectionHistory history) {
    final isSuccess = history.status == 'Success';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              DateFormat('MMM dd, yyyy HH:mm').format(history.timestamp),
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(flex: 2, child: Text(history.deviceName, style: const TextStyle(fontSize: 13))),
          Expanded(flex: 2, child: Text(history.action, style: const TextStyle(fontSize: 13))),
          Expanded(
            flex: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isSuccess ? Colors.green.shade50 : Colors.red.shade50,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                history.status,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isSuccess ? Colors.green.shade700 : Colors.red.shade700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _getConnectionIcon(String type) {
    switch (type.toLowerCase()) {
      case 'bluetooth':
        return Icons.bluetooth;
      case 'usb':
        return Icons.usb;
      case 'wi-fi':
        return Icons.wifi;
      default:
        return Icons.cable;
    }
  }
}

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

  factory Device.fromJson(Map<String, dynamic> json) {
    return Device(
      id: json['id'],
      deviceId: json['device_id'],
      name: json['name'],
      type: json['type'],
      connectionType: json['connection_type'],
      status: json['status'],
      lastConnected: json['last_connected'] != null ? DateTime.parse(json['last_connected']) : null,
      firmwareVersion: json['firmware_version'],
      batteryLevel: json['battery_level']?.toDouble(),
    );
  }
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

  factory ConnectionHistory.fromJson(Map<String, dynamic> json) {
    return ConnectionHistory(
      id: json['id'],
      deviceId: json['device_id'] ?? '',
      deviceName: json['device_name'] ?? 'Unknown',
      action: json['action'],
      status: json['status'],
      performedBy: json['performed_by'],
      timestamp: DateTime.parse(json['timestamp']),
    );
  }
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

  factory DeviceStatistics.fromJson(Map<String, dynamic> json) {
    return DeviceStatistics(
      totalDevices: json['total_devices'],
      connected: json['connected'],
      disconnected: json['disconnected'],
    );
  }
}
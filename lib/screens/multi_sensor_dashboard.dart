import 'package:crest_ui/screens/sensor_detail/sensor_detail_screen.dart';
import 'package:flutter/material.dart';
import '../models/sensor.dart';
import '../services/api_service.dart';
import '../services/websocket_service.dart';
import '../services/websocket_service_new.dart';
import '../widgets/sensor_tile_card.dart';

class MultiSensorDashboard extends StatefulWidget {
  const MultiSensorDashboard({Key? key}) : super(key: key);

  @override
  State<MultiSensorDashboard> createState() => _MultiSensorDashboardState();
}

class _MultiSensorDashboardState extends State<MultiSensorDashboard> {
  List<Sensor> sensors = [];
  bool isLoading = true;
  bool isScanning = false;

  @override
  void initState() {
    super.initState();
    _loadSensors();
    _connectWebSocket();
  }

  Future<void> _loadSensors() async {
    try {
      final response = await ApiService.getSensors();
      setState(() {
        sensors = (response['sensors'] as List)
            .map((s) => Sensor.fromJson(s))
            .toList();
        isLoading = false;
      });
    } catch (e) {
      print('Error loading sensors: $e');
      setState(() => isLoading = false);
      _showError('Failed to load sensors: $e');
    }
  }

  void _connectWebSocket() {
    WebSocketService().stream.listen((data) {
      if (data['sensors'] != null) {
        setState(() {
          final sensorsData = data['sensors'] as Map<String, dynamic>;

          for (var entry in sensorsData.entries) {
            final sensorId = entry.key;
            final sensorData = entry.value;

            final idx = sensors.indexWhere((s) => s.sensorId == sensorId);
            if (idx != -1) {
              sensors[idx] = sensors[idx].copyWith(
                pH: sensorData['pH'],
                temperature: sensorData['temp'],
                voltageMv: sensorData['voltage_mv']?.toDouble(),
                status: sensorData['status'],
                isConnected: sensorData['connection_status'] == 'connected',
                isCalibrated: sensorData['is_calibrated'] ?? false,
                calibrationActive: sensorData['calibration_active'] ?? false,
              );
            }
          }
        });
      }
    });
  }

  Future<void> _scanSensors() async {
    setState(() => isScanning = true);

    try {
      await ApiService.scanSensors();
      await _loadSensors();
      _showSuccess('Sensor scan complete');
    } catch (e) {
      _showError('Scan failed: $e');
    } finally {
      setState(() => isScanning = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Multi-Sensor Dashboard'),
        actions: [
          if (isScanning)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _scanSensors,
              tooltip: 'Scan Sensors',
            ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : sensors.isEmpty
          ? _buildEmptyState()
          : _buildSensorList(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.sensors_off, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'No sensors detected',
            style: TextStyle(fontSize: 18, color: Colors.grey[600]),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: isScanning ? null : _scanSensors,
            icon: const Icon(Icons.search),
            label: const Text('Scan for Sensors'),
          ),
        ],
      ),
    );
  }

  Widget _buildSensorList() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: sensors.map((sensor) {
          return Padding(
            padding: const EdgeInsets.only(right: 16),
            child: SizedBox(
              width: 280,
              height: 340,
              child: SensorTileCard(
                sensor: sensor,
                onTap: () => _openSensorDetails(sensor),
                onLongPress: () => _showSensorOptions(sensor),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _openSensorDetails(Sensor sensor) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SensorDetailScreen(sensor: sensor),
      ),
    ).then((_) => _loadSensors());
  }

  void _showSensorOptions(Sensor sensor) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Rename Sensor'),
              onTap: () {
                Navigator.pop(context);
                _renameSensor(sensor);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info),
              title: const Text('View Details'),
              onTap: () {
                Navigator.pop(context);
                _openSensorDetails(sensor);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _renameSensor(Sensor sensor) {
    final controller = TextEditingController(text: sensor.friendlyName ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Sensor'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: 'Friendly Name',
            hintText: sensor.sensorId,
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                try {
                  await ApiService.updateSensorName(sensor.sensorId, name);
                  Navigator.pop(context);
                  await _loadSensors();
                  _showSuccess('Sensor renamed');
                } catch (e) {
                  _showError('Failed to rename: $e');
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
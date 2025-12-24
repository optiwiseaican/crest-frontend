import 'package:flutter/material.dart';
import '../../models/sensor.dart';
import '../../services/api_service.dart';

class SensorSettingsTab extends StatefulWidget {
  final Sensor sensor;

  const SensorSettingsTab({
    Key? key,
    required this.sensor,
  }) : super(key: key);

  @override
  State<SensorSettingsTab> createState() => _SensorSettingsTabState();
}

class _SensorSettingsTabState extends State<SensorSettingsTab> {
  final _nameController = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.sensor.friendlyName ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showError('Name cannot be empty');
      return;
    }

    setState(() => _isSaving = true);

    try {
      await ApiService.updateSensorName(widget.sensor.sensorId, name);
      _showSuccess('Sensor name updated');
      Navigator.pop(context);
    } catch (e) {
      _showError('Failed to update name: $e');
    } finally {
      setState(() => _isSaving = false);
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sensor Information',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildInfoRow('Sensor ID', widget.sensor.sensorId),
                  const Divider(),
                  _buildInfoRow('Type', widget.sensor.sensorType.toUpperCase()),
                  const Divider(),
                  _buildInfoRow('Hardware Port', widget.sensor.hardwarePort ?? 'Unknown'),
                  const Divider(),
                  _buildInfoRow('ADC Address', widget.sensor.adcAddress ?? 'Unknown'),
                  const Divider(),
                  _buildInfoRow('ADC Channel', 'A${widget.sensor.adcChannel ?? '?'}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Sensor Name',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: 'Friendly Name',
              hintText: 'e.g., Tank A pH Sensor',
              border: const OutlineInputBorder(),
              suffixIcon: _isSaving
                  ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
                  : null,
            ),
            enabled: !_isSaving,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveName,
              child: const Text('Save Name'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey[600]),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async'; // Required for TimeoutException

import '../../../services/api_service.dart';
import '../../../services/auth_service.dart';

class SettingsTab extends StatefulWidget {
  final String sensorId; // NEW: Multi-sensor support
  final Function(String)? onDeviceIdUpdated;

  const SettingsTab({Key? key, required this.sensorId, this.onDeviceIdUpdated}) : super(key: key);

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  // Settings
  bool _autoTempCompensation = true;
  int _captureDelaySeconds = 30;
  final TextEditingController _serialNumberController = TextEditingController();
  final TextEditingController _batchIdController = TextEditingController();
  final TextEditingController _deviceIdController = TextEditingController();

  // Sensor info (read-only)
  final String _measurementRange = '0-14 pH';
  final String _setupDate = 'Oct 15, 2024';
  final String _accuracy = '±0.01 pH';

  bool _isLoadingDeviceId = true;
  bool _isSaving = false; // Prevents multiple rapid save clicks

  // Permissions
  bool _canConfigureDevice = false;
  bool _canAddSampleMetadata = false;

  @override
  void initState() {
    super.initState();
    _loadPermissions();
    _loadSettings();
    _loadDeviceId();
  }

  Future<void> _loadPermissions() async {
    final canConfigure = await AuthService.hasSpecificPermission('configure_device');
    final canAddMeta = await AuthService.hasSpecificPermission('add_sample_metadata');
    if (mounted) {
      setState(() {
        _canConfigureDevice = canConfigure;
        _canAddSampleMetadata = canAddMeta;
      });
    }
  }

  @override
  void dispose() {
    _serialNumberController.dispose();
    _batchIdController.dispose();
    _deviceIdController.dispose();
    super.dispose();
  }

  Future<void> _loadDeviceId() async {
    try {
      // Get device_id for this specific sensor
      final deviceId = await ApiService.getSensorDeviceId(widget.sensorId);
      if (mounted) {
        setState(() {
          _deviceIdController.text = deviceId;
          _isLoadingDeviceId = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _deviceIdController.text = 'EPT2006';
          _isLoadingDeviceId = false;
        });
      }
    }
  }

  Future<void> _loadSettings() async {
    try {
      // Load settings from backend (per-sensor)
      final sensor = await ApiService.getSensor(widget.sensorId);
      final prefs = await SharedPreferences.getInstance();
      
      if (sensor != null) {
        setState(() {
          // Load from database (per-sensor)
          _captureDelaySeconds = sensor['capture_timer'] ?? 30;
          _batchIdController.text = sensor['batch_number'] ?? '';
          
          // Auto temp compensation is still global (can be made per-sensor later if needed)
          _autoTempCompensation = prefs.getBool('auto_temp_compensation') ?? true;
          _serialNumberController.text = prefs.getString('electrode_serial') ?? '';
        });
      } else {
        // Fallback to SharedPreferences if sensor not found
        setState(() {
          _autoTempCompensation = prefs.getBool('auto_temp_compensation') ?? true;
          _captureDelaySeconds = prefs.getInt('calibration_capture_timer') ?? 30;
          _serialNumberController.text = prefs.getString('electrode_serial') ?? '';
          _batchIdController.text = prefs.getString('batch_number') ?? '';
        });
      }
    } catch (e) {
      print('Error loading settings: $e');
      // Fallback to SharedPreferences on error
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _autoTempCompensation = prefs.getBool('auto_temp_compensation') ?? true;
        _captureDelaySeconds = prefs.getInt('calibration_capture_timer') ?? 30;
        _serialNumberController.text = prefs.getString('electrode_serial') ?? '';
        _batchIdController.text = prefs.getString('batch_number') ?? '';
      });
    }
  }

  Future<void> _saveSettings() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Hardware/Device Settings (Only if canConfigureDevice)
      if (_canConfigureDevice) {
        // Save local preferences (global settings)
        await prefs.setBool('auto_temp_compensation', _autoTempCompensation);
        await prefs.setString('electrode_serial', _serialNumberController.text);

        // Save Device ID to backend for this specific sensor
        final newDeviceId = _deviceIdController.text.trim();
        if (newDeviceId.isNotEmpty) {
          await ApiService.updateSensorDeviceId(widget.sensorId, newDeviceId);
          if (widget.onDeviceIdUpdated != null) {
            
            widget.onDeviceIdUpdated!(newDeviceId);
          }
        }
      }

      // 2. Batch/Metadata Settings (Only if canAddSampleMetadata OR canConfigureDevice)
      // Note: We use OR because admins can obviously do both, but we want to allow Lab Users to do this part
      if (_canAddSampleMetadata || _canConfigureDevice) {
        // Save per-sensor settings to backend
        // We pass captureTimer as well, which might not be editable by Lab User, but we pass the current value
        await ApiService.updateSensorSettings(
          sensorId: widget.sensorId,
          batchNumber: _batchIdController.text.trim(),
          captureTimer: _captureDelaySeconds, 
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Settings saved successfully'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showEditTimerDialog() {
    final controller = TextEditingController(
      text: _captureDelaySeconds.toString(),
    );
    showDialog(
      context: context,
      barrierDismissible: false, // Prevent accidental dismissal during input
      builder: (context) => AlertDialog(
        title: const Text('⏱️ Auto-Capture Timer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Set countdown before capture (1–300 s)'),
            const SizedBox(height: 12),
            OnscreenKeyboardTextFormField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Seconds',
                border: OutlineInputBorder(),
                suffixText: 's',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final value = int.tryParse(controller.text);
              if (value != null && value > 0 && value <= 300) {
                setState(() => _captureDelaySeconds = value);

                Navigator.pop(context);

               if (_canConfigureDevice) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _saveSettings();
                  });
               }
              }
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
  }

  Future<void> _resetToDefault() async {
    setState(() {
      _autoTempCompensation = true;
      _captureDelaySeconds = 30;
      _serialNumberController.text = '';
      _batchIdController.text = '';
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_temp_compensation', true);
    await prefs.setInt('calibration_capture_timer', 30);
    await prefs.setString('electrode_serial', '');
    await prefs.setString('batch_number', '');

    await _loadDeviceId();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          color: Colors.grey.shade50,
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: _buildSensorConfigurationCard()),
                const SizedBox(width: 16),
                Expanded(flex: 1, child: _buildSensorInformationCard()),
              ],
            ),
          ),
        ),
        if (_isSaving)
          Container(
            color: Colors.black26,
            child: const Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  Widget _buildSensorConfigurationCard() {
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
          const Text('Sensor Configuration',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          _isLoadingDeviceId
              ? const LinearProgressIndicator()
              : _buildTextField(
            label: 'Device ID',
            controller: _deviceIdController,
            hintText: 'Enter device ID',
            prefixIcon: Icons.fingerprint_rounded,
            enabled: _canConfigureDevice,
          ),
          const SizedBox(height: 16),
          _buildToggleTile(),
          const SizedBox(height: 16),
          _buildTimerSettingTile(),
          const SizedBox(height: 16),
          _buildTextField(
            label: 'Batch Number',
            controller: _batchIdController,
            hintText: 'Enter batch number',
            prefixIcon: Icons.inventory_2_rounded,
            enabled: _canAddSampleMetadata || _canConfigureDevice, // Updated Logic
          ),
          const SizedBox(height: 24),
          _buildActionButtons(),
        ],
      ),
    );
  }

  Widget _buildToggleTile() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Auto Temperature Compensation',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              Text('Automatically adjust for temperature',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
          Switch(
            value: _autoTempCompensation,
            onChanged: _canConfigureDevice ? (v) => setState(() => _autoTempCompensation = v) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildTimerSettingTile() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Auto-capture Timer',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                Text('Time delay before capturing calibration data',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
          InkWell(
            onTap: _canConfigureDevice ? _showEditTimerDialog : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                border: Border.all(color: Colors.blue.shade300),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text('$_captureDelaySeconds s',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: Colors.blue.shade700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    final canSave = _canConfigureDevice || _canAddSampleMetadata;
    return Row(
      children: [
        ElevatedButton.icon(
          onPressed: (_isSaving || !canSave) ? null : _saveSettings,
          icon: Icon(canSave ? Icons.save : Icons.lock_outline),
          label: Text(
            _isSaving
                ? 'Saving...'
                : canSave
                    ? 'Save Settings'
                    : 'Restricted',
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton(
          onPressed: (_isSaving || !_canConfigureDevice) ? null : _resetToDefault,
          child: Text(_canConfigureDevice ? 'Reset to Default' : 'Restricted'),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    IconData? prefixIcon,
    bool enabled = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        OnscreenKeyboardTextFormField(
          controller: controller,
          enabled: enabled,
          decoration: InputDecoration(
            hintText: hintText,
            prefixIcon: Icon(prefixIcon),
            suffixIcon: enabled ? null : const Icon(Icons.lock_outline, size: 18),
            filled: true,
            fillColor: enabled ? Colors.grey.shade50 : Colors.grey.shade100,
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildSensorInformationCard() {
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
          const Text('Sensor Information',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          _buildInfoItem('Model', 'pH Electrode'),
          const SizedBox(height: 20),
          _buildInfoItem('Setup Date', _setupDate),
          const SizedBox(height: 20),
          _buildInfoItem('Measurement Range', _measurementRange),
          const SizedBox(height: 20),
          _buildInfoItem('Accuracy', _accuracy),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
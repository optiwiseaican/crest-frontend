import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async'; // Required for TimeoutException

import '../../../services/api_service.dart';

class SettingsTab extends StatefulWidget {
  final Function(String)? onDeviceIdUpdated;

  const SettingsTab({Key? key, this.onDeviceIdUpdated}) : super(key: key);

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

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadDeviceId();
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
      final deviceId = await ApiService.getDeviceId();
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
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _autoTempCompensation = prefs.getBool('auto_temp_compensation') ?? true;
      _captureDelaySeconds = prefs.getInt('calibration_capture_timer') ?? 30;
      _serialNumberController.text = prefs.getString('electrode_serial') ?? '';
      _batchIdController.text = prefs.getString('batch_number') ?? '';
    });
  }

  Future<void> _saveSettings() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final prefs = await SharedPreferences.getInstance();

      // Save local preferences
      await prefs.setBool('auto_temp_compensation', _autoTempCompensation);
      await prefs.setString('electrode_serial', _serialNumberController.text);
      await prefs.setString('batch_number', _batchIdController.text);
      await prefs.setInt('calibration_capture_timer', _captureDelaySeconds);

      // Save Device ID to backend ONLY if it changed or is not empty
      final newDeviceId = _deviceIdController.text.trim();
      if (newDeviceId.isNotEmpty) {
        // The timeout is now handled inside ApiService.updateDeviceId
        await ApiService.updateDeviceId(newDeviceId);

        if (widget.onDeviceIdUpdated != null) {
          widget.onDeviceIdUpdated!(newDeviceId);
        }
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

                // FIX: Close dialog first to free up the RPi UI thread
                Navigator.pop(context);

                // FIX: Delay the heavy save operation until after the UI has updated
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _saveSettings();
                });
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
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text('Automatically adjust for temperature',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
          Switch(
            value: _autoTempCompensation,
            onChanged: (v) => setState(() => _autoTempCompensation = v),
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
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                Text('Time delay before capturing calibration data',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
          InkWell(
            onTap: _showEditTimerDialog,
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
    return Row(
      children: [
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _saveSettings,
          icon: const Icon(Icons.save),
          label: Text(_isSaving ? 'Saving...' : 'Save Settings'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton(
          onPressed: _isSaving ? null : _resetToDefault,
          child: const Text('Reset to Default'),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    IconData? prefixIcon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        OnscreenKeyboardTextFormField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hintText,
            prefixIcon: Icon(prefixIcon),
            filled: true,
            fillColor: Colors.grey.shade50,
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
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_temp_compensation', _autoTempCompensation);
    await prefs.setString('electrode_serial', _serialNumberController.text);
    await prefs.setString('batch_number', _batchIdController.text);
    await prefs.setInt('calibration_capture_timer', _captureDelaySeconds);

    try {
      final newDeviceId = _deviceIdController.text.trim();
      if (newDeviceId.isNotEmpty) {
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
            content: Text('Error saving device ID: $e'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _showEditTimerDialog() {
    final controller = TextEditingController(
      text: _captureDelaySeconds.toString(),
    );
    showDialog(
      context: context,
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
            onPressed: () async {
              final value = int.tryParse(controller.text);
              if (value != null && value > 0 && value <= 300) {
                setState(() => _captureDelaySeconds = value);
                await _saveSettings();
                if (mounted) Navigator.pop(context);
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
    await prefs.setString('batch_id', '');

    await _loadDeviceId();
    if (widget.onDeviceIdUpdated != null) {
      widget.onDeviceIdUpdated!(_deviceIdController.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: Sensor Configuration (2/3 space)
            Expanded(
              flex: 2,
              child: _buildSensorConfigurationCard(),
            ),
            const SizedBox(width: 16),
            // Right: Sensor Information (1/3 space)
            Expanded(
              flex: 1,
              child: _buildSensorInformationCard(),
            ),
          ],
        ),
      ),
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
          const Text(
            'Sensor Configuration',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 24),
          _isLoadingDeviceId
              ? const Center(child: CircularProgressIndicator())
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Auto Temperature Compensation',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87)),
                const SizedBox(height: 4),
                Text('Automatically adjust for temperature',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
          Switch(
            value: _autoTempCompensation,
            onChanged: (v) => setState(() => _autoTempCompensation = v),
            activeTrackColor: Colors.blue,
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Auto-capture Timer',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87)),
                const SizedBox(height: 4),
                Text('Time delay before capturing calibration data',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600])),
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
              child: Row(
                children: [
                  Icon(Icons.timer, size: 16, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Text('$_captureDelaySeconds s',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.blue.shade700)),
                ],
              ),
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
          onPressed: _saveSettings,
          icon: const Icon(Icons.save, size: 18),
          label: const Text('Save Settings'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton(
          onPressed: _resetToDefault,
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.black87,
            side: BorderSide(color: Colors.grey.shade300),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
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
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        OnscreenKeyboardTextFormField(
          controller: controller,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade400,
            ),
            prefixIcon: prefixIcon != null
                ? Icon(prefixIcon, size: 20, color: Colors.grey.shade600)
                : null,
            filled: true,
            fillColor: Colors.grey.shade50,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Colors.blue, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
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
          const Text(
            'Sensor Information',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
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
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../state/project_setup.dart';
import '../../../utils/app_log.dart';
import 'ui_kit.dart';

/// Edits the sample details (batch, product, plant) recorded with the logs of
/// one sensor. Returns true when they were saved.
Future<bool> showProjectSetupDialog(BuildContext context, String sensorId) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _ProjectSetupDialog(sensorId: sensorId),
  );
  return saved ?? false;
}

class _ProjectSetupDialog extends StatefulWidget {
  const _ProjectSetupDialog({required this.sensorId});

  final String sensorId;

  @override
  State<_ProjectSetupDialog> createState() => _ProjectSetupDialogState();
}

class _ProjectSetupDialogState extends State<_ProjectSetupDialog> {
  late final TextEditingController _batch;
  late final TextEditingController _product;
  late final TextEditingController _plant;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = ProjectSetupStore.current(widget.sensorId);
    _batch = TextEditingController(text: current.batchNumber);
    _product = TextEditingController(text: current.productName);
    _plant = TextEditingController(text: current.plantCompany);
  }

  @override
  void dispose() {
    _batch.dispose();
    _product.dispose();
    _plant.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ProjectSetupStore.save(
        widget.sensorId,
        ProjectSetup(
          batchNumber: _batch.text.trim(),
          productName: _product.text.trim(),
          plantCompany: _plant.text.trim(),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      AppLog.e('Saving project setup failed', e);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'The setup could not be saved on this device.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Setup project - ${widget.sensorId}',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'These details are written into every log recorded for this sensor.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
              const SizedBox(height: 12),
              KioskTextField(
                  controller: _batch, label: 'Batch number', icon: Icons.qr_code, maxLength: 100),
              const SizedBox(height: 12),
              KioskTextField(
                  controller: _product, label: 'Product name', icon: Icons.science, maxLength: 100),
              const SizedBox(height: 12),
              KioskTextField(
                  controller: _plant, label: 'Plant / company', icon: Icons.factory, maxLength: 100),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
          ),
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}

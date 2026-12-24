import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/buffer_validation.dart';
import '../../../widgets/reason_dialog.dart';
import '../widgets/ui_kit.dart';
import 'calibration_controller.dart';

/// Edits the buffer set of one mode. Returns true when the instrument stored it.
Future<bool> showBufferEditDialog(
  BuildContext context,
  CalibrationController controller,
  String mode,
) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BufferEditDialog(controller: controller, mode: mode),
  );
  return saved ?? false;
}

class _BufferEditDialog extends StatefulWidget {
  const _BufferEditDialog({required this.controller, required this.mode});

  final CalibrationController controller;
  final String mode;

  @override
  State<_BufferEditDialog> createState() => _BufferEditDialogState();
}

class _BufferEditDialogState extends State<_BufferEditDialog> {
  late final List<TextEditingController> _fields;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final count = BufferValidation.countForMode(widget.mode);
    final current = widget.mode == '3_point' ? widget.controller.buffers3 : widget.controller.buffers5;
    _fields = [
      for (var i = 0; i < count; i++)
        TextEditingController(text: i < current.length ? current[i].toStringAsFixed(2) : '')
    ];
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final inputs = [for (final f in _fields) f.text];
    // Check the values before asking why they change.
    final check = BufferValidation.validateText(widget.mode, inputs);
    if (!check.isValid) {
      setState(() => _error = check.error);
      return;
    }
    final reason = await ReasonDialog.show(
      context,
      message: 'Explain why the buffer values of ${widget.controller.sensorId} are being changed.',
    );
    if (reason == null || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.controller.saveBuffers(widget.mode, inputs, reason: reason);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Buffers - ${widget.mode == '3_point' ? '3-point' : '5-point'}',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'pH of each buffer solution, lowest first. '
                'Values must lie between 0 and 14 and must all differ.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < _fields.length; i++)
                    SizedBox(
                      width: 110,
                      child: KioskTextField(
                        controller: _fields[i],
                        label: 'Buffer ${i + 1}',
                        enabled: !_saving,
                        maxLength: 6,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ),
                ],
              ),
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

import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/calibration_compliance.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';

/// The limits a calibration must meet (slope, offset, buffer deviation) and
/// how often sensors are recalibrated. Needs `configure_device`; the backend
/// enforces it. Opened from the settings page and shown inside the dashboard
/// shell, so it builds no Scaffold of its own.
class CalibrationAcceptanceScreen extends StatefulWidget {
  /// Returns to the settings page.
  final VoidCallback onBack;

  const CalibrationAcceptanceScreen({super.key, required this.onBack});

  @override
  State<CalibrationAcceptanceScreen> createState() => _CalibrationAcceptanceScreenState();
}

class _CalibrationAcceptanceScreenState extends State<CalibrationAcceptanceScreen> {
  CalibrationAcceptance? _acceptance;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  final Map<String, TextEditingController> _numbers = {};
  final Map<String, bool> _switches = {};
  final Map<String, String?> _errors = {};

  static Iterable<AcceptanceField> get _fields sync* {
    for (final section in kCalibrationAcceptanceSections) {
      yield* section.fields;
    }
  }

  @override
  void initState() {
    super.initState();
    for (final field in _fields) {
      if (!field.isSwitch) _numbers[field.key] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final controller in _numbers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final acceptance =
          CalibrationAcceptance.fromJson(await ApiService.getCalibrationAcceptance());
      if (!mounted) return;
      setState(() {
        _acceptance = acceptance;
        _loading = false;
        _fillForm((field) => field.isSwitch
            ? acceptance.boolValue(field.key)
            : acceptance.textValue(field.key));
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.userMessage;
      });
    }
  }

  /// Puts a value for every field into the form. Call inside `setState`.
  void _fillForm(Object? Function(AcceptanceField field) valueOf) {
    for (final field in _fields) {
      final value = valueOf(field);
      if (field.isSwitch) {
        _switches[field.key] = value == true;
      } else {
        _numbers[field.key]!.text = value?.toString() ?? '';
      }
    }
    _errors.clear();
  }

  /// Fills the form with the defaults; nothing is saved until "Save".
  void _resetToDefaults() {
    final acceptance = _acceptance;
    if (acceptance == null) return;
    setState(() {
      _fillForm((field) => field.isSwitch
          ? acceptance.defaultBool(field.key)
          : acceptance.defaultText(field.key));
    });
    AppSnack.info(context, 'Defaults filled in. Press Save to apply them.');
  }

  Future<void> _save() async {
    final acceptance = _acceptance;
    if (acceptance == null || _saving) return;

    final errors = <String, String?>{};
    final values = <String, dynamic>{};
    for (final field in _fields) {
      if (field.isSwitch) {
        values[field.key] = _switches[field.key] ?? false;
        continue;
      }
      final text = _numbers[field.key]!.text;
      errors[field.key] = acceptance.validateNumber(field, text);
      if (errors[field.key] == null) {
        values[field.key] = CalibrationAcceptance.parseNumber(field, text);
      }
    }
    errors['due_warning_days'] ??= CalibrationAcceptance.validateWarning(
      values['frequency_days'] as num?,
      values['due_warning_days'] as num?,
    );
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.values.any((e) => e != null)) {
      AppSnack.error(context, 'Some values are outside the allowed range.');
      return;
    }

    final changed = acceptance.changedFrom(values);
    if (changed.isEmpty) {
      AppSnack.info(context, 'Nothing has changed.');
      return;
    }

    final reason = await ReasonDialog.show(
      context,
      message: 'Explain why the calibration acceptance limits are being changed. '
          'The change applies to future calibrations only.',
    );
    if (reason == null || !mounted) return;

    setState(() => _saving = true);
    try {
      await ApiService.updateCalibrationAcceptance(reason: reason, settings: changed);
      if (!mounted) return;
      AppSnack.success(context, 'Calibration acceptance updated');
      setState(() => _saving = false);
      // Reload so every value is what the backend holds.
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('configure_device')) {
      return const NoAccess(what: 'changing the calibration acceptance limits');
    }
    final acceptance = _acceptance;
    final ready = acceptance != null && !_loading && !_saving;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back to settings',
              onPressed: _saving ? null : widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textDark),
            ),
            const SizedBox(width: 4),
            const Expanded(
              child: Text(
                'Calibration Acceptance',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
            TextButton(
              onPressed: ready ? _resetToDefaults : null,
              child: const Text('Reset to defaults', style: TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: ready ? _save : null,
              icon: _saving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: const Text('Save', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: _buildBody(acceptance)),
      ],
    );
  }

  Widget _buildBody(CalibrationAcceptance? acceptance) {
    if (_loadError != null) return ErrorRetry(message: _loadError!, onRetry: _load);
    if (acceptance == null) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: AppColors.textMedium),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Changes apply to future calibrations only. Calibrations already stored '
                  'keep the limits they were judged against.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMedium),
                ),
              ),
            ],
          ),
        ),
        for (final section in kCalibrationAcceptanceSections) ...[
          _buildSection(acceptance, section),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildSection(CalibrationAcceptance acceptance, AcceptanceSection section) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              section.title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
          for (final field in section.fields) ...[
            const Divider(height: 1, color: AppColors.border),
            field.isSwitch ? _switchRow(field) : _numberRow(acceptance, field),
          ],
        ],
      ),
    );
  }

  static const TextStyle _labelStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  Widget _switchRow(AcceptanceField field) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(field.label, style: _labelStyle),
      value: _switches[field.key] ?? false,
      onChanged: _saving ? null : (v) => setState(() => _switches[field.key] = v),
    );
  }

  Widget _numberRow(CalibrationAcceptance acceptance, AcceptanceField field) {
    final error = _errors[field.key];
    final range = acceptance.rangeLabel(field.key);
    final defaultText = acceptance.defaultText(field.key);
    final hint = [
      if (range != null) 'Allowed: $range',
      if (defaultText.isNotEmpty) 'default $defaultText',
    ].join(', ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(field.label, style: _labelStyle),
                if (error != null || hint.isNotEmpty)
                  Text(
                    error ?? hint,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: error == null ? FontWeight.w400 : FontWeight.w700,
                      color: error == null ? AppColors.textMedium : AppColors.error,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 170,
            child: OnscreenKeyboardTextField(
              controller: _numbers[field.key],
              enabled: !_saving,
              keyboardType: field.isInteger
                  ? TextInputType.number
                  : const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 14, color: AppColors.textDark),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                suffixText: field.unit,
                suffixStyle: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: _border(error == null ? AppColors.border : AppColors.error),
                enabledBorder: _border(error == null ? AppColors.border : AppColors.error),
                focusedBorder: _border(error == null ? AppColors.accent : AppColors.error, 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _border(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );
}

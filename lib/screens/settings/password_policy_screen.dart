import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/password_policy.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';

/// Password rules, expiry and account lockout. Needs `manage_users`; the
/// backend enforces it. Opened from the settings page and shown inside the
/// dashboard shell, so it builds no Scaffold of its own.
class PasswordPolicyScreen extends StatefulWidget {
  /// Returns to the settings page.
  final VoidCallback onBack;

  const PasswordPolicyScreen({super.key, required this.onBack});

  @override
  State<PasswordPolicyScreen> createState() => _PasswordPolicyScreenState();
}

class _PasswordPolicyScreenState extends State<PasswordPolicyScreen> {
  PasswordPolicy? _policy;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  final Map<String, TextEditingController> _numbers = {};
  final Map<String, bool> _switches = {};
  final Map<String, String?> _errors = {};

  @override
  void initState() {
    super.initState();
    for (final section in kPasswordPolicySections) {
      for (final field in section.fields) {
        if (!field.isSwitch) _numbers[field.key] = TextEditingController();
      }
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
      final policy = await AuthService.getPasswordPolicy();
      if (!mounted) return;
      setState(() {
        _policy = policy;
        _loading = false;
        _fillForm((field) => field.isSwitch
            ? policy.boolValue(field.key)
            : policy.intValue(field.key));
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
  void _fillForm(Object? Function(PolicyField field) valueOf) {
    for (final section in kPasswordPolicySections) {
      for (final field in section.fields) {
        final value = valueOf(field);
        if (field.isSwitch) {
          _switches[field.key] = value == true;
        } else {
          _numbers[field.key]!.text = value?.toString() ?? '';
        }
      }
    }
    _errors.clear();
  }

  /// Fills the form with the defaults; nothing is saved until "Save".
  void _resetToDefaults() {
    final policy = _policy;
    if (policy == null) return;
    setState(() {
      _fillForm((field) => field.isSwitch
          ? policy.defaultBool(field.key)
          : policy.defaultInt(field.key));
    });
    AppSnack.info(context, 'Defaults filled in. Press Save to apply them.');
  }

  Future<void> _save() async {
    final policy = _policy;
    if (policy == null || _saving) return;

    final errors = <String, String?>{
      for (final entry in _numbers.entries)
        entry.key: policy.validateNumber(entry.key, entry.value.text),
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.values.any((e) => e != null)) {
      AppSnack.error(context, 'Some values are outside the allowed range.');
      return;
    }

    final changed = policy.changedFrom({
      for (final entry in _numbers.entries) entry.key: int.parse(entry.value.text.trim()),
      ..._switches,
    });
    if (changed.isEmpty) {
      AppSnack.info(context, 'Nothing has changed.');
      return;
    }

    final reason = await ReasonDialog.show(context);
    if (reason == null || !mounted) return;

    setState(() => _saving = true);
    try {
      await AuthService.updatePasswordPolicy(reason: reason, settings: changed);
      if (!mounted) return;
      AppSnack.success(context, 'Password policy updated');
      setState(() => _saving = false);
      // Reload so the description and every value are what the backend holds.
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('manage_users')) {
      return const NoAccess(what: 'changing the password policy');
    }
    final policy = _policy;
    final ready = policy != null && !_loading && !_saving;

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
                'Password Policy',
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
        Expanded(child: _buildBody(policy)),
      ],
    );
  }

  Widget _buildBody(PasswordPolicy? policy) {
    if (_loadError != null) return ErrorRetry(message: _loadError!, onRetry: _load);
    if (policy == null) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (policy.description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'In force now: ${policy.description}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          ),
        for (final section in kPasswordPolicySections) ...[
          _buildSection(policy, section),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildSection(PasswordPolicy policy, PolicySection section) {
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
            field.isSwitch ? _switchRow(field) : _numberRow(policy, field),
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

  Widget _switchRow(PolicyField field) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(field.label, style: _labelStyle),
      value: _switches[field.key] ?? false,
      onChanged: _saving ? null : (v) => setState(() => _switches[field.key] = v),
    );
  }

  Widget _numberRow(PasswordPolicy policy, PolicyField field) {
    final error = _errors[field.key];
    final range = policy.rangeLabel(field.key);
    final hint = [
      if (range != null) 'Allowed: $range',
      if (policy.defaultInt(field.key) != null) 'default ${policy.defaultInt(field.key)}',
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
              keyboardType: TextInputType.number,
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

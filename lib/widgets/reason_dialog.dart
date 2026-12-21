import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../config/app_theme.dart';
import 'app_feedback.dart';

/// The "reason for change" rules. The backend applies the same ones and
/// answers 400 with the reason when they are not met.
class ReasonRules {
  const ReasonRules._();

  static const int minLength = 10;
  static const int maxLength = 500;

  static const String requiredHelper = 'Required; $minLength–$maxLength characters';
  static const String optionalHelper = 'Optional; $minLength–$maxLength characters when given';

  static String helper({bool required = true}) => required ? requiredHelper : optionalHelper;

  /// The reason as it is sent: trimmed, or null when nothing was typed.
  static String? clean(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// "12 / 500" for the live counter.
  static String counter(String text) => '${text.trim().length} / $maxLength';

  /// An error message, or null when [text] is acceptable. An empty reason is
  /// only accepted when it is not [required].
  static String? validate(String text, {bool required = true}) {
    final length = text.trim().length;
    if (length == 0) return required ? 'Enter a reason.' : null;
    if (length < minLength) return 'The reason must be at least $minLength characters.';
    if (length > maxLength) return 'The reason cannot exceed $maxLength characters.';
    return null;
  }
}

/// The reason input used inside forms: multi-line, with a live counter and
/// the length rule as helper text. The owner validates with [ReasonRules]
/// and passes the message back as [errorText].
class ReasonField extends StatefulWidget {
  final TextEditingController controller;
  final bool required;
  final bool enabled;
  final String label;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  const ReasonField({
    super.key,
    required this.controller,
    this.required = true,
    this.enabled = true,
    this.label = 'Reason for change',
    this.errorText,
    this.onChanged,
  });

  @override
  State<ReasonField> createState() => _ReasonFieldState();
}

class _ReasonFieldState extends State<ReasonField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(ReasonField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  // The on-screen keyboard writes to the controller, so listen there.
  void _onText() {
    if (!mounted) return;
    setState(() {});
    widget.onChanged?.call(widget.controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return OnscreenKeyboardTextField(
      controller: widget.controller,
      enabled: widget.enabled,
      minLines: 2,
      maxLines: 3,
      style: const TextStyle(fontSize: 14, color: AppColors.textDark),
      decoration: appInputDecoration(
        widget.label,
        icon: Icons.edit_note_rounded,
        errorText: widget.errorText,
        helperText: ReasonRules.helper(required: widget.required),
      ).copyWith(
        counterText: ReasonRules.counter(widget.controller.text),
        alignLabelWithHint: true,
      ),
    );
  }
}

/// Asks for the reason behind a controlled change.
///
/// ```dart
/// final reason = await ReasonDialog.show(context);
/// if (reason == null) return; // cancelled
/// ```
class ReasonDialog extends StatefulWidget {
  static const String defaultTitle = 'Reason for Change';
  static const String defaultMessage = 'Explain why this controlled value is being changed.';

  final String title;
  final String message;
  final bool required;
  final String confirmLabel;

  const ReasonDialog({
    super.key,
    this.title = defaultTitle,
    this.message = defaultMessage,
    this.required = true,
    this.confirmLabel = 'Continue',
  });

  /// The trimmed reason, or null when the user cancelled. With
  /// `required: false` an empty string means "continue without a reason".
  static Future<String?> show(
    BuildContext context, {
    String title = defaultTitle,
    String message = defaultMessage,
    bool required = true,
    String confirmLabel = 'Continue',
  }) =>
      showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ReasonDialog(
          title: title,
          message: message,
          required: required,
          confirmLabel: confirmLabel,
        ),
      );

  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<ReasonDialog> {
  final _reason = TextEditingController();
  String? _error;
  bool _checked = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final error = ReasonRules.validate(_reason.text, required: widget.required);
    if (error != null) {
      setState(() {
        _checked = true;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(_reason.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      // Upper part of the screen, so the on-screen keyboard has room.
      alignment: const Alignment(0, -0.7),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.message,
                style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
              const SizedBox(height: 16),
              ReasonField(
                controller: _reason,
                required: widget.required,
                label: 'Reason',
                errorText: _error,
                onChanged: (text) {
                  // Once a problem was shown, keep it current while typing.
                  if (!_checked) return;
                  final error = ReasonRules.validate(text, required: widget.required);
                  if (error != _error) setState(() => _error = error);
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                      ),
                      child: Text(widget.confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

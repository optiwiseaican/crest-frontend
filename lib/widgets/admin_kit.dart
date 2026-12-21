import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../services/api_client.dart';
import 'reason_dialog.dart';
import 'reauth_dialog.dart';

/// Title row of a page shown inside the dashboard shell: an optional back
/// arrow, the title and the page's actions. The actions wrap under the title
/// on a narrow panel instead of overflowing.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    this.title,
    this.onBack,
    this.backTooltip = 'Back',
    this.actions = const [],
  });

  /// Left out on the pages whose title is already in the top bar.
  final String? title;
  final VoidCallback? onBack;
  final String backTooltip;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final titleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onBack != null) ...[
          IconButton(
            tooltip: backTooltip,
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textDark),
          ),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            title ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
        ),
      ],
    );
    if (actions.isEmpty) return titleRow;
    if (title == null && onBack == null) {
      return Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: actions,
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        titleRow,
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        ),
      ],
    );
  }
}

/// The filled button of a page header ("Save", "Back up now").
class PrimaryActionButton extends StatelessWidget {
  const PrimaryActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: busy ? null : onPressed,
      icon: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          : Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
    );
  }
}

/// Rounded coloured label ("Active", "ARCHIVED", "Critical").
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }
}

/// A short explanation above a list. [color] turns it into a warning.
class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.color});

  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: tint ?? AppColors.textMedium),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: tint == null ? FontWeight.w400 : FontWeight.w700,
              color: tint ?? AppColors.textMedium,
            ),
          ),
        ),
      ],
    );
    if (tint == null) return Padding(padding: const EdgeInsets.only(bottom: 10), child: row);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tint.withValues(alpha: 0.45)),
      ),
      child: row,
    );
  }
}

/// "Label    value" line of a detail dialog; the value can be selected.
class DetailLine extends StatelessWidget {
  const DetailLine(this.label, this.value, {super.key, this.labelWidth = 130});

  final String label;
  final String? value;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final text = value == null || value!.trim().isEmpty ? '--' : value!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textMedium,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              text,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Frame of the detail dialogs: title, scrolling content, actions.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.maxWidth = 560,
    this.titleTrailing,
    this.onClose,
    this.closeEnabled = true,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;
  final Widget? titleTrailing;

  /// What "Close" does; by default it pops the dialog without a result.
  final VoidCallback? onClose;
  final bool closeEnabled;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  if (titleTrailing != null) titleTrailing!,
                ],
              ),
              const SizedBox(height: 8),
              Flexible(child: SingleChildScrollView(child: child)),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 4,
                children: [
                  ...actions,
                  TextButton(
                    onPressed: !closeEnabled
                        ? null
                        : (onClose ?? () => Navigator.of(context).pop()),
                    child: const Text('Close'),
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

/// Green / red outcome of an integrity check.
Future<void> showVerdictDialog(
  BuildContext context, {
  required bool valid,
  required String validTitle,
  required String invalidTitle,
  required String headline,
  String? listTitle,
  List<String> items = const [],
  String? note,
}) {
  final color = valid ? AppColors.success : AppColors.error;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Row(
        children: [
          Icon(valid ? Icons.verified_outlined : Icons.gpp_bad_outlined, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              valid ? validTitle : invalidTitle,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headline,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 8),
                if (listTitle != null)
                  Text(listTitle,
                      style: const TextStyle(fontSize: 12, color: AppColors.textMedium)),
                SelectableText(
                  items.join('\n'),
                  style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                ),
              ],
              if (note != null) ...[
                const SizedBox(height: 8),
                Text(note, style: const TextStyle(fontSize: 12, color: AppColors.textMedium)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    ),
  );
}

/// A sensitive action that needs a reason and a confirmed password: asks for
/// the reason, then runs [call] through [Reauth.run].
///
/// Returns null when the user cancelled either dialog; throws the
/// [ApiException] of a refusal.
Future<T?> runWithReasonAndPassword<T>(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Continue',
  required Future<T> Function(String reason) call,
}) async {
  final reason = await ReasonDialog.show(
    context,
    title: title,
    message: message,
    confirmLabel: confirmLabel,
  );
  if (reason == null || !context.mounted) return null;
  try {
    return await Reauth.run(context, () => call(reason));
  } on ReauthCancelled {
    return null;
  }
}

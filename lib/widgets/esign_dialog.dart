import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../config/app_theme.dart';
import '../models/esignature.dart';
import '../services/api_client.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../utils/app_log.dart';
import '../utils/display_format.dart';
import 'app_feedback.dart';

/// Colour of a workflow stage (`PENDING`, `PREPARED`, `REVIEWED`, `APPROVED`,
/// `REJECTED`).
Color signatureStageColor(String? stage) {
  switch (stage?.trim().toUpperCase()) {
    case 'PREPARED':
      return AppColors.info;
    case 'REVIEWED':
      return AppColors.warning;
    case 'APPROVED':
      return AppColors.success;
    case 'REJECTED':
      return AppColors.error;
    default:
      return AppColors.textMedium;
  }
}

/// The workflow stage of a record as a pill: Pending / Prepared / Reviewed /
/// Approved / Rejected.
class SignatureStagePill extends StatelessWidget {
  const SignatureStagePill({super.key, required this.stage, this.label});

  final String? stage;

  /// The backend's label; derived from [stage] when null.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = signatureStageColor(stage);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        SignatureStatus.labelOf(stage, label),
        maxLines: 1,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// Electronic signatures of one record: its workflow stage, who signed what
/// and when, and a "Sign" button when the current user may sign next.
///
/// ```dart
/// SignaturePanel(recordType: 'calibration', recordId: 'CAL-20260131-001')
/// ```
class SignaturePanel extends StatefulWidget {
  const SignaturePanel({
    super.key,
    required this.recordType,
    required this.recordId,
    this.versionId,
    this.onChanged,
  });

  final String recordType;
  final String recordId;
  final String? versionId;

  /// Called after a signature was applied, with the record's new status.
  final ValueChanged<SignatureStatus>? onChanged;

  @override
  State<SignaturePanel> createState() => _SignaturePanelState();
}

class _SignaturePanelState extends State<SignaturePanel> {
  SignatureStatus? _status;
  List<SignatureMeaning> _meanings = const [];
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SignaturePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recordType != widget.recordType ||
        oldWidget.recordId != widget.recordId ||
        oldWidget.versionId != widget.versionId) {
      _status = null;
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    if (_meanings.isEmpty) _loadMeanings();
    try {
      final status = SignatureStatus.fromJson(await ApiService.getSignatures(
        recordType: widget.recordType,
        recordId: widget.recordId,
        versionId: widget.versionId,
      ));
      if (!mounted || request != _request) return;
      setState(() {
        _status = status;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Loading signatures failed', e);
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = 'The signatures could not be loaded.';
      });
    }
  }

  /// Labels only: the built-in ones are used when this fails.
  Future<void> _loadMeanings() async {
    try {
      final meanings = SignatureMeaning.listFromJson(await ApiService.getSignatureMeanings());
      if (mounted && meanings.isNotEmpty) setState(() => _meanings = meanings);
    } on ApiException catch (e) {
      AppLog.w('Signature meanings not available', e.statusCode);
    } catch (e) {
      AppLog.w('Signature meanings not available', e);
    }
  }

  Future<void> _sign() async {
    final status = _status;
    if (status == null || !status.canSign) return;
    final signed = await EsignDialog.show(
      context,
      recordType: widget.recordType,
      recordId: widget.recordId,
      versionId: widget.versionId,
      allowedMeanings: status.allowedMeanings,
      meanings: _meanings,
    );
    if (signed == null || !mounted) return;
    setState(() => _status = signed);
    AppSnack.success(context, 'Signature applied. The record is now ${signed.stageLabel}.');
    widget.onChanged?.call(signed);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.draw_outlined, size: 16, color: AppColors.accent),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Electronic signatures',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              if (_loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (status != null)
                SignatureStagePill(stage: status.stage, label: status.stageLabel),
            ],
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(fontSize: 12, color: AppColors.error),
                  ),
                ),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            )
          else if (status == null)
            const Text(
              'Loading signatures...',
              style: TextStyle(fontSize: 12, color: AppColors.textMedium),
            )
          else ...[
            if (status.signatures.isEmpty)
              const Text(
                'This record has not been signed yet.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              )
            else
              for (final signature in status.signatures) _SignatureRow(signature: signature),
            const SizedBox(height: 8),
            if (status.canSign)
              Align(
                alignment: Alignment.centerLeft,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _sign,
                  icon: const Icon(Icons.draw_outlined, size: 16),
                  label: const Text('Sign'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                ),
              )
            else if (status.blockedHint != null)
              Text(
                status.blockedHint!,
                style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
              ),
          ],
        ],
      ),
    );
  }
}

class _SignatureRow extends StatelessWidget {
  const _SignatureRow({required this.signature});

  final ESignature signature;

  @override
  Widget build(BuildContext context) {
    final role = signature.role == null ? null : AuthService.getRoleDisplayName(signature.role);
    final color = signature.isRejection ? AppColors.error : AppColors.textDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              signature.isRejection ? Icons.cancel_outlined : Icons.check_circle_outline,
              size: 14,
              color: signature.isRejection ? AppColors.error : AppColors.success,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  signature.meaningLabel,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
                ),
                Text(
                  '${signature.signer}${role == null ? '' : ' - $role'}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                ),
                Text(
                  DisplayFormat.dateTime(signature.signedAt, seconds: true),
                  style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                ),
                if (signature.remarks != null)
                  Text(
                    'Remarks: ${signature.remarks}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Applies an electronic signature: the signer picks the meaning and types
/// their own user name and password again.
///
/// ```dart
/// final status = await EsignDialog.show(context,
///     recordType: 'calibration', recordId: id, allowedMeanings: allowed);
/// if (status == null) return; // cancelled
/// ```
class EsignDialog extends StatefulWidget {
  const EsignDialog({
    super.key,
    required this.recordType,
    required this.recordId,
    this.versionId,
    required this.allowedMeanings,
    this.meanings = const [],
  });

  final String recordType;
  final String recordId;
  final String? versionId;

  /// Meaning keys the user may apply now (from the record's signature status).
  final List<String> allowedMeanings;

  /// Labels and rules from `GET /api/signatures/meanings`; built-in ones are
  /// used for anything missing.
  final List<SignatureMeaning> meanings;

  /// The record's new signature status, or null when the user cancelled.
  static Future<SignatureStatus?> show(
    BuildContext context, {
    required String recordType,
    required String recordId,
    String? versionId,
    required List<String> allowedMeanings,
    List<SignatureMeaning> meanings = const [],
  }) =>
      showDialog<SignatureStatus>(
        context: context,
        barrierDismissible: false,
        builder: (_) => EsignDialog(
          recordType: recordType,
          recordId: recordId,
          versionId: versionId,
          allowedMeanings: allowedMeanings,
          meanings: meanings,
        ),
      );

  @override
  State<EsignDialog> createState() => _EsignDialogState();
}

class _EsignDialogState extends State<EsignDialog> {
  // Never prefilled: the signer types both every time.
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _remarks = TextEditingController();

  String? _meaning;
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _usernameError;
  String? _passwordError;
  String? _remarksError;

  @override
  void initState() {
    super.initState();
    if (widget.allowedMeanings.isNotEmpty) _meaning = widget.allowedMeanings.first;
    _remarks.addListener(_onRemarks);
  }

  @override
  void dispose() {
    _remarks.removeListener(_onRemarks);
    _username.dispose();
    _password.dispose();
    _remarks.dispose();
    super.dispose();
  }

  // The on-screen keyboard writes to the controller: keep the counter live.
  void _onRemarks() {
    if (mounted) setState(() {});
  }

  bool get _remarksRequired => SignatureMeanings.remarksRequired(_meaning, widget.meanings);

  Future<void> _submit() async {
    if (_busy) return;
    final meaning = _meaning;
    final usernameError = _username.text.trim().isEmpty ? 'Enter your user name.' : null;
    final passwordError = _password.text.isEmpty ? 'Enter your password.' : null;
    final remarksError =
        SignatureMeanings.validateRemarks(_remarks.text, required: _remarksRequired);
    setState(() {
      _usernameError = usernameError;
      _passwordError = passwordError;
      _remarksError = remarksError;
      _error = meaning == null ? 'Select a signature meaning.' : null;
    });
    if (meaning == null || usernameError != null || passwordError != null || remarksError != null) {
      return;
    }

    setState(() => _busy = true);
    try {
      final status = SignatureStatus.fromJson(await ApiService.signRecord(
        recordType: widget.recordType,
        recordId: widget.recordId,
        versionId: widget.versionId,
        meaning: meaning,
        username: _username.text,
        password: _password.text,
        remarks: _remarks.text,
      ));
      if (!mounted) return;
      Navigator.of(context).pop(status);
    } on ApiException catch (e) {
      if (!mounted) return;
      // The session ended (401): the app is already going to the login page.
      if (e.isUnauthorized) {
        Navigator.of(context).pop();
        return;
      }
      _password.clear();
      setState(() {
        _busy = false;
        _error = e.userMessage;
      });
    } catch (e) {
      AppLog.e('Signing failed', e.runtimeType);
      if (!mounted) return;
      _password.clear();
      setState(() {
        _busy = false;
        _error = 'The signature could not be applied. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final required = _remarksRequired;
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        // Upper part of the screen, so the on-screen keyboard has room.
        alignment: const Alignment(0, -0.8),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Electronic Signature',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Record ${widget.recordId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _meaning,
                  isExpanded: true,
                  style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                  decoration:
                      appInputDecoration('Meaning of signature', icon: Icons.verified_outlined),
                  items: [
                    for (final key in widget.allowedMeanings)
                      DropdownMenuItem(
                        value: key,
                        child: Text(SignatureMeanings.label(key, widget.meanings)),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                            _meaning = value;
                            _remarksError = null;
                          }),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: OnscreenKeyboardTextField(
                        controller: _username,
                        enabled: !_busy,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                        decoration: appInputDecoration(
                          'User name',
                          icon: Icons.person_outline_rounded,
                          errorText: _usernameError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OnscreenKeyboardTextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: _obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                        decoration: appInputDecoration(
                          'Password',
                          icon: Icons.lock_outline_rounded,
                          errorText: _passwordError,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 18,
                            ),
                            tooltip: _obscure ? 'Show' : 'Hide',
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OnscreenKeyboardTextField(
                  controller: _remarks,
                  enabled: !_busy,
                  minLines: 1,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 14, color: AppColors.textDark),
                  decoration: appInputDecoration(
                    required ? 'Reason for rejection' : 'Remarks',
                    icon: Icons.edit_note_rounded,
                    errorText: _remarksError,
                    helperText: required
                        ? 'Required; up to ${SignatureMeanings.remarksMaxLength} characters'
                        : 'Optional; up to ${SignatureMeanings.remarksMaxLength} characters',
                  ).copyWith(
                    counterText: '${_remarks.text.trim().length} / '
                        '${SignatureMeanings.remarksMaxLength}',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  SignatureMeanings.statement,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _busy ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Sign Record'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

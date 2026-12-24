import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/backup.dart';
import '../../models/managed_file.dart' show formatBytes;
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../utils/app_log.dart';
import '../../utils/display_format.dart';
import '../../utils/file_export.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';
import '../../widgets/reason_dialog.dart';

/// Backups of the whole instrument: make one now, check, download, delete or
/// restore one, and set the automatic schedule. Needs `backup_restore_data`;
/// the backend enforces it. Opened from the settings page and shown inside
/// the dashboard shell, so it builds no Scaffold of its own.
class BackupRestoreScreen extends StatefulWidget {
  /// Returns to the settings page.
  final VoidCallback onBack;

  const BackupRestoreScreen({super.key, required this.onBack});

  static const String notEncryptedNotice =
      'Backups are NOT encrypted. Anyone who obtains a backup file can read all the data '
      'in it, including user accounts and records. Keep downloaded copies in a secure place.';

  /// What a restore does, shown before it can be started.
  static const List<String> restoreConsequences = [
    'All current data will be replaced by this backup.',
    'A safety backup of the current data is made first.',
    'Everyone will be signed out when the restore has finished.',
  ];

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  BackupOverview? _overview;
  bool _loading = true;
  String? _error;

  /// `create`, or `<action>:<backup id>` while a request is running.
  String? _working;

  bool get _busy => _working != null;

  @override
  void initState() {
    super.initState();
    if (AuthService.can('backup_restore_data')) _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final overview = await BackupService.overview();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!quiet || _overview == null) _error = e.userMessage;
      });
      if (quiet) AppSnack.error(context, e.userMessage);
    }
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _working = 'create');
    try {
      final message = await BackupService.create();
      if (!mounted) return;
      AppSnack.success(context, message);
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  Future<void> _verify(BackupItem backup) async {
    if (_busy) return;
    setState(() => _working = 'verify:${backup.backupId}');
    try {
      final result = await BackupService.verify(backup.backupId);
      if (!mounted) return;
      await showVerdictDialog(
        context,
        valid: result.valid,
        validTitle: 'Backup verified',
        invalidTitle: 'Backup is NOT valid',
        headline: result.valid
            ? '${backup.fileName} matches its checksums and can be restored.'
            : '${backup.fileName} failed verification. Do not restore it.',
        listTitle: 'Problems:',
        items: result.problems,
      );
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  Future<void> _download(BackupItem backup) async {
    if (_busy) return;
    setState(() => _working = 'download:${backup.backupId}');
    try {
      final response = await runWithReasonAndPassword(
        context,
        title: 'Reason for Download',
        message: 'Explain why ${backup.fileName} is taken off the instrument. '
            'The file is not encrypted.',
        confirmLabel: 'Download',
        call: (reason) => BackupService.download(backup.backupId, reason),
      );
      if (response == null) return;
      final (name, ext) = backup.saveName;
      final path = await FileExport.save(
        name: name,
        bytes: response.bodyBytes,
        ext: ext,
        mimeType: MimeType.zip,
      );
      if (mounted) AppSnack.success(context, 'Saved to $path');
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('Backup download failed', e);
      if (mounted) AppSnack.error(context, 'The backup could not be saved.');
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  Future<void> _delete(BackupItem backup) async {
    if (_busy) return;
    setState(() => _working = 'delete:${backup.backupId}');
    try {
      final message = await runWithReasonAndPassword(
        context,
        title: 'Delete Backup',
        message: '${backup.fileName} will be permanently deleted from the instrument. '
            'This cannot be undone. Explain why.',
        confirmLabel: 'Delete',
        call: (reason) => BackupService.delete(backup.backupId, reason),
      );
      if (message == null || !mounted) return;
      AppSnack.success(context, message);
      await _load(quiet: true);
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  Future<void> _restore(BackupItem backup) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RestoreConfirmDialog(backup: backup),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _working = 'restore:${backup.backupId}');
    String? message;
    try {
      message = await runWithReasonAndPassword(
        context,
        title: 'Reason for Restore',
        message: 'Explain why the instrument is restored from ${backup.fileName}.',
        confirmLabel: 'Restore',
        call: (reason) => BackupService.restore(backup.backupId, reason),
      );
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _working = null);
    }
    if (message == null || !mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Restore completed'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(message!, style: const TextStyle(fontSize: 13, color: AppColors.textDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Go to login'),
          ),
        ],
      ),
    );
    // The session no longer exists on the instrument: end it here too, which
    // sends the user to the login screen.
    await AuthService.handleSessionEnded(message: message);
  }

  Future<void> _editSchedule(BackupSchedule schedule) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ScheduleDialog(schedule: schedule),
    );
    if (saved != true || !mounted) return;
    AppSnack.success(context, 'Backup schedule updated');
    await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('backup_restore_data')) {
      return const NoAccess(what: 'backing up or restoring data');
    }
    final overview = _overview;
    final running = _working == 'create' || (overview?.backupInProgress ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Backup & Restore',
          onBack: _busy ? null : widget.onBack,
          backTooltip: 'Back to settings',
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading || _busy ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
            ),
            PrimaryActionButton(
              label: running ? 'Backing up...' : 'Back up now',
              icon: Icons.backup_outlined,
              busy: running,
              onPressed: overview == null || _busy || overview.restoreInProgress ? null : _create,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: _buildBody(overview)),
      ],
    );
  }

  Widget _buildBody(BackupOverview? overview) {
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _load);
    if (overview == null) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (!overview.encrypted)
          const InfoNote(
            BackupRestoreScreen.notEncryptedNotice,
            icon: Icons.lock_open_rounded,
            color: AppColors.warning,
          ),
        if (_working == 'create' || _working?.startsWith('restore:') == true) ...[
          const LinearProgressIndicator(minHeight: 3),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _working == 'create'
                  ? 'Creating and verifying the backup. This can take a few minutes; '
                      'do not switch the instrument off.'
                  : 'Restoring. This can take a few minutes; do not switch the instrument off.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
        ],
        if (overview.restoreInProgress)
          const InfoNote(
            'A restore is in progress on the instrument.',
            icon: Icons.hourglass_top_rounded,
            color: AppColors.warning,
          ),
        _buildSchedule(overview.schedule),
        const SizedBox(height: 12),
        _buildBackups(overview.backups),
        const SizedBox(height: 12),
      ],
    );
  }

  static const TextStyle _sectionTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: AppColors.textDark,
  );

  Widget _buildSchedule(BackupSchedule schedule) {
    final summary = schedule.enabled
        ? '${BackupSchedule.frequencyLabel(schedule.frequency)} at ${schedule.startTime}, '
            'keeping the newest ${schedule.keepCount}'
        : 'Scheduled backups are switched off';
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Automatic backups', style: _sectionTitle)),
              TextButton.icon(
                onPressed: _busy ? null : () => _editSchedule(schedule),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit schedule', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          Text(
            summary,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: schedule.enabled ? AppColors.success : AppColors.warning,
            ),
          ),
          const SizedBox(height: 4),
          DetailLine('Folder', schedule.effectiveDirectory ?? schedule.directory, labelWidth: 110),
          DetailLine('Last run', DisplayFormat.dateTime(schedule.lastScheduledRun), labelWidth: 110),
          DetailLine(
            'Next run',
            schedule.enabled ? DisplayFormat.dateTime(schedule.nextRun) : 'Not scheduled',
            labelWidth: 110,
          ),
        ],
      ),
    );
  }

  Widget _buildBackups(List<BackupItem> backups) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Backups (${backups.length})', style: _sectionTitle),
          if (backups.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No backup has been made yet. Press "Back up now" to make the first one.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
            ),
          for (final backup in backups) ...[
            const Divider(height: 14, color: AppColors.border),
            _backupTile(backup),
          ],
        ],
      ),
    );
  }

  Widget _backupTile(BackupItem backup) {
    final facts = [
      DisplayFormat.dateTime(backup.createdAt),
      if (backup.createdBy != null) 'by ${backup.createdBy}',
      formatBytes(backup.sizeBytes),
      '${backup.fileCount} files',
      if (backup.schemaVersion != null) 'schema ${backup.schemaVersion}',
      if (backup.status != null) backup.status!,
    ].join('  •  ');
    final working = _working?.endsWith(':${backup.backupId}') == true;

    Widget action(String label, IconData icon, VoidCallback onPressed, {Color? color}) =>
        TextButton.icon(
          onPressed: _busy ? null : onPressed,
          icon: Icon(icon, size: 16),
          label: Text(label, style: const TextStyle(fontSize: 12)),
          style: color == null ? null : TextButton.styleFrom(foregroundColor: color),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                backup.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
            if (working)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            StatusPill(
              label: backup.typeLabel,
              color: backup.safetyCopy ? AppColors.warning : AppColors.info,
            ),
          ],
        ),
        Text(facts, style: const TextStyle(fontSize: 11, color: AppColors.textMedium)),
        Wrap(
          spacing: 2,
          children: [
            action('Verify', Icons.verified_outlined, () => _verify(backup)),
            action('Download', Icons.download_rounded, () => _download(backup)),
            action('Restore', Icons.settings_backup_restore_rounded, () => _restore(backup),
                color: AppColors.warning),
            action('Delete', Icons.delete_outline_rounded, () => _delete(backup),
                color: AppColors.error),
          ],
        ),
      ],
    );
  }
}

/// The consequences of a restore; "Continue" stays disabled until the user
/// ticks that they understood them.
class _RestoreConfirmDialog extends StatefulWidget {
  const _RestoreConfirmDialog({required this.backup});

  final BackupItem backup;

  @override
  State<_RestoreConfirmDialog> createState() => _RestoreConfirmDialogState();
}

class _RestoreConfirmDialogState extends State<_RestoreConfirmDialog> {
  bool _understood = false;

  @override
  Widget build(BuildContext context) {
    final backup = widget.backup;
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.error),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Restore this backup?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.error),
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
                '${backup.fileName}\nmade ${DisplayFormat.dateTime(backup.createdAt)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 10),
              for (final line in BackupRestoreScreen.restoreConsequences)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 5, right: 8),
                        child: Icon(Icons.circle, size: 6, color: AppColors.error),
                      ),
                      Expanded(
                        child: Text(
                          line,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const Text(
                'Records made after this backup will no longer be in the system. '
                'You will be asked for a reason and your password next.',
                style: TextStyle(fontSize: 12, color: AppColors.textMedium),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _understood,
                onChanged: (v) => setState(() => _understood = v ?? false),
                title: const Text(
                  'I understand that all current data will be replaced',
                  style: TextStyle(fontSize: 13, color: AppColors.textDark),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _understood ? () => Navigator.of(context).pop(true) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          child: const Text('Continue to restore'),
        ),
      ],
    );
  }
}

/// Editor of the automatic backup schedule. Pops `true` when it was saved.
class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({required this.schedule});

  final BackupSchedule schedule;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  late bool _enabled = widget.schedule.enabled;
  late String _frequency = widget.schedule.frequency;
  late final _startTime = TextEditingController(text: widget.schedule.startTime);
  late final _keepCount = TextEditingController(text: widget.schedule.keepCount.toString());
  late final _directory = TextEditingController(text: widget.schedule.directory);
  final _reason = TextEditingController();

  final Map<String, String?> _errors = {};
  String? _submitError;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_startTime, _keepCount, _directory, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final errors = <String, String?>{
      'start_time': BackupSchedule.validateStartTime(_startTime.text),
      'keep_count': BackupSchedule.validateKeepCount(_keepCount.text),
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
      _submitError = null;
    });
    if (errors.values.any((e) => e != null)) return;

    final changed = widget.schedule.changedFrom(
      enabled: _enabled,
      frequency: _frequency,
      startTime: _startTime.text,
      keepCount: int.parse(_keepCount.text.trim()),
      directory: _directory.text,
    );
    if (changed.isEmpty) {
      setState(() => _submitError = 'Nothing has changed.');
      return;
    }
    final reasonError = ReasonRules.validate(_reason.text);
    if (reasonError != null) {
      setState(() => _errors['reason'] = reasonError);
      return;
    }

    setState(() => _saving = true);
    try {
      await BackupService.updateSchedule(reason: _reason.text, settings: changed);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _submitError = e.userMessage;
      });
    }
  }

  Widget _field(
    TextEditingController controller,
    String key,
    String label,
    IconData icon, {
    String? helper,
    TextInputType? keyboardType,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OnscreenKeyboardTextField(
          controller: controller,
          enabled: !_saving,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 14, color: AppColors.textDark),
          decoration: appInputDecoration(
            label,
            icon: icon,
            errorText: _errors[key],
            helperText: helper,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final frequencies = {...widget.schedule.frequencies, _frequency}.toList();
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        alignment: const Alignment(0, -0.7),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Backup Schedule',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Automatic backups',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                  value: _enabled,
                  onChanged: _saving ? null : (v) => setState(() => _enabled = v),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('frequency-$_frequency'),
                    initialValue: _frequency,
                    isDense: true,
                    isExpanded: true,
                    decoration: appInputDecoration('Frequency', icon: Icons.event_repeat_rounded),
                    items: [
                      for (final f in frequencies)
                        DropdownMenuItem(value: f, child: Text(BackupSchedule.frequencyLabel(f))),
                    ],
                    onChanged:
                        _saving ? null : (v) => setState(() => _frequency = v ?? _frequency),
                  ),
                ),
                _field(_startTime, 'start_time', 'Start time', Icons.schedule_rounded,
                    helper: '24-hour time, e.g. 02:00'),
                _field(_keepCount, 'keep_count', 'Backups to keep', Icons.inventory_2_outlined,
                    helper: '${BackupSchedule.minKeepCount}–${BackupSchedule.maxKeepCount}; '
                        'older scheduled backups are removed',
                    keyboardType: TextInputType.number),
                _field(_directory, 'directory', 'Folder', Icons.folder_outlined,
                    helper: 'Leave empty for the default folder'
                        '${widget.schedule.effectiveDirectory == null ? '' : ' (now ${widget.schedule.effectiveDirectory})'}'),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ReasonField(
                    controller: _reason,
                    enabled: !_saving,
                    errorText: _errors['reason'],
                  ),
                ),
                if (_submitError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _submitError!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Save'),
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

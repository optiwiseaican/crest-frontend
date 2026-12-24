import 'dart:async';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_onscreen_keyboard/flutter_onscreen_keyboard.dart';

import '../../config/app_theme.dart';
import '../../models/managed_file.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../utils/app_log.dart';
import '../../utils/display_format.dart';
import '../../utils/file_export.dart';
import '../../utils/validators.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/esign_dialog.dart';

const int kFilePageSize = 50;

Color fileStatusColor(String status) {
  switch (status) {
    case FileStatus.active:
      return AppColors.success;
    case FileStatus.archived:
      return AppColors.info;
    case FileStatus.superseded:
      return AppColors.warning;
    case FileStatus.deleted:
      return AppColors.error;
    default:
      return AppColors.textMedium;
  }
}

/// Saves a downloaded managed file next to the other exports.
Future<String> saveManagedFile(String fileName, List<int> bytes, {String fallbackExt = 'pdf'}) {
  final dot = fileName.lastIndexOf('.');
  final hasExt = dot > 0 && dot < fileName.length - 1;
  final ext = hasExt ? fileName.substring(dot + 1).toLowerCase() : fallbackExt;
  return FileExport.save(
    name: hasExt ? fileName.substring(0, dot) : fileName,
    bytes: bytes,
    ext: ext,
    mimeType: ext == 'pdf' ? MimeType.pdf : (ext == 'csv' ? MimeType.csv : MimeType.other),
  );
}

/// Every report and export the instrument has produced: read-only copies with
/// a checksum, a version and a status. Needs `file_manager_view`; taking a
/// copy needs `file_manager_download`; archiving, restoring and deleting need
/// `file_manager_manage`. Shown inside the dashboard shell.
class FileManagerScreen extends StatefulWidget {
  const FileManagerScreen({super.key});

  @override
  State<FileManagerScreen> createState() => _FileManagerScreenState();
}

class _FileManagerScreenState extends State<FileManagerScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  String? _category;
  String? _status;
  bool _includeDeleted = false;

  List<ManagedFile> _files = const [];
  List<FileCategory> _categories = const [];
  List<String> _statuses = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _verifying = false;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    // The on-screen keyboard writes to the controller, so listen to it.
    _search.addListener(_onSearchChanged);
    if (AuthService.can('file_manager_view')) _fetch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final text = _search.text.trim();
    if (text == _query) return;
    _query = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _fetch(page: 1);
    });
  }

  Future<void> _fetch({int? page}) async {
    final target = page ?? _page;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await FileService.list(
        category: _category,
        status: _status,
        search: _query,
        // Asking for deleted files by status implies including them.
        includeDeleted: _includeDeleted || _status == FileStatus.deleted,
        limit: kFilePageSize,
        offset: Paging.offset(target, kFilePageSize),
      );
      if (!mounted || request != _request) return;
      final valid = Paging.clampPage(target, result.total, kFilePageSize);
      if (valid != target && result.files.isEmpty && result.total > 0) {
        // The page no longer exists (files were filtered away): show the last.
        return _fetch(page: valid);
      }
      setState(() {
        _files = result.files;
        _total = result.total;
        _page = target;
        if (result.categories.isNotEmpty) _categories = result.categories;
        if (result.statuses.isNotEmpty) _statuses = result.statuses;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    }
  }

  Future<void> _verifyAll() async {
    if (_verifying) return;
    setState(() => _verifying = true);
    try {
      final result = await FileService.verifyAll();
      if (!mounted) return;
      await showVerdictDialog(
        context,
        valid: result.valid,
        validTitle: 'Files verified',
        invalidTitle: 'Verification FAILED',
        headline: result.headline,
        listTitle: 'Changed or missing files:',
        items: result.failedFileIds,
      );
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _open(ManagedFile file) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => FileDetailDialog(fileId: file.fileId),
    );
    if (changed == true && mounted) await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('file_manager_view')) {
      return const NoAccess(what: 'opening the file manager');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading ? null : _fetch,
              icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textMedium),
            ),
            PrimaryActionButton(
              label: _verifying ? 'Verifying...' : 'Verify all files',
              icon: Icons.verified_outlined,
              busy: _verifying,
              onPressed: _verifyAll,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildFilters(),
        const SizedBox(height: 8),
        Expanded(child: _buildList()),
        _buildFooter(),
      ],
    );
  }

  Widget _dropdown({
    required String label,
    required String? value,
    required List<(String, String)> options,
    required ValueChanged<String?> onChanged,
  }) =>
      SizedBox(
        width: 190,
        child: DropdownButtonFormField<String>(
          key: ValueKey('$label-$value-${options.length}'),
          initialValue: value ?? '',
          isDense: true,
          isExpanded: true,
          style: const TextStyle(fontSize: 13, color: AppColors.textDark),
          decoration: appInputDecoration(label),
          items: [
            DropdownMenuItem(value: '', child: Text('All', overflow: TextOverflow.ellipsis)),
            for (final (key, text) in options)
              DropdownMenuItem(value: key, child: Text(text, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
        ),
      );

  Widget _buildFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 200,
          child: OnscreenKeyboardTextField(
            controller: _search,
            style: const TextStyle(fontSize: 13, color: AppColors.textDark),
            decoration: appInputDecoration(
              'Search',
              icon: Icons.search_rounded,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: _search.clear,
                    ),
            ),
          ),
        ),
        _dropdown(
          label: 'Category',
          value: _category,
          options: [for (final c in _categories) (c.key, c.label)],
          onChanged: (v) {
            _category = v;
            _fetch(page: 1);
          },
        ),
        _dropdown(
          label: 'Status',
          value: _status,
          options: [for (final s in _statuses) (s, FileStatus.label(s))],
          onChanged: (v) {
            _status = v;
            _fetch(page: 1);
          },
        ),
        FilterChip(
          label: const Text('Show deleted', style: TextStyle(fontSize: 12)),
          selected: _includeDeleted,
          onSelected: (v) {
            _includeDeleted = v;
            _fetch(page: 1);
          },
        ),
      ],
    );
  }

  Widget _buildList() {
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _fetch);
    if (_loading && _files.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_files.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_open_rounded,
        message: 'No stored file matches. Reports and exports appear here once generated.',
      );
    }
    return Stack(
      children: [
        ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: _files.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
          itemBuilder: (_, i) => _FileRow(file: _files[i], onTap: () => _open(_files[i])),
        ),
        if (_loading)
          const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
      ],
    );
  }

  Widget _buildFooter() {
    final pages = Paging.pageCount(_total, kFilePageSize);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _error != null ? '' : Paging.rangeLabel(_page, kFilePageSize, _total),
              style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: _loading || _page <= 1 ? null : () => _fetch(page: _page - 1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text(
            '$_page / $pages',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.textDark,
            ),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: _loading || _page >= pages ? null : () => _fetch(page: _page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, required this.onTap});

  final ManagedFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final facts = [
      file.categoryLabel,
      'v${file.version}',
      file.sizeLabel,
      DisplayFormat.dateTime(file.createdAt),
      if (file.createdBy != null) file.createdBy!,
      if (file.relatedRecordId != null) file.relatedRecordId!,
    ].join('  •  ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            Icon(
              file.fileType == 'pdf' ? Icons.picture_as_pdf_outlined : Icons.table_view_outlined,
              size: 20,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    file.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                  Text(
                    facts,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill(label: file.statusLabel, color: fileStatusColor(file.fileStatus)),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMedium),
          ],
        ),
      ),
    );
  }
}

/// One stored file: metadata, checksum, version history, electronic
/// signatures and the actions the user's role and the file's status allow.
/// Pops `true` when the file's status was changed.
class FileDetailDialog extends StatefulWidget {
  const FileDetailDialog({super.key, required this.fileId});

  final String fileId;

  @override
  State<FileDetailDialog> createState() => _FileDetailDialogState();
}

class _FileDetailDialogState extends State<FileDetailDialog> {
  FileDetail? _detail;
  String? _error;
  String? _working;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final detail = await FileService.get(widget.fileId);
      if (mounted) setState(() => _detail = detail);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    }
  }

  Future<void> _download(ManagedFile file) async {
    if (_working != null) return;
    setState(() => _working = 'download');
    try {
      final response = await runWithReasonAndPassword(
        context,
        title: 'Reason for Download',
        message: 'Explain why a copy of ${file.fileName} is taken off the instrument. '
            'The download is recorded in the audit trail.',
        confirmLabel: 'Download',
        call: (reason) => FileService.download(file.fileId, reason),
      );
      if (response == null) return;
      final path =
          await saveManagedFile(file.fileName, response.bodyBytes, fallbackExt: file.fileType);
      if (mounted) AppSnack.success(context, 'Saved to $path');
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on FileExportException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (e) {
      AppLog.e('File download failed', e);
      if (mounted) AppSnack.error(context, 'The file could not be saved.');
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  static const Map<String, (String, String)> _actionTexts = {
    'archive': (
      'Archive File',
      'An archived file is kept but taken out of the active list. Explain why.'
    ),
    'restore': ('Restore File', 'The file becomes active again. Explain why.'),
    'delete': (
      'Delete File',
      'The file is hidden, not erased, and can be restored later. Explain why.'
    ),
  };

  Future<void> _change(ManagedFile file, String action) async {
    if (_working != null) return;
    final (title, message) = _actionTexts[action]!;
    setState(() => _working = action);
    try {
      final answer = await runWithReasonAndPassword(
        context,
        title: title,
        message: message,
        confirmLabel: title.split(' ').first,
        call: (reason) => FileService.changeStatus(file.fileId, action, reason),
      );
      if (answer == null || !mounted) return;
      _changed = true;
      AppSnack.success(context, answer);
      await _load();
    } on ApiException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final file = detail?.file;
    final busy = _working != null;
    final canDownload = AuthService.can('file_manager_download');
    final canManage = AuthService.can('file_manager_manage');

    final Widget content;
    if (_error != null && detail == null) {
      content = SizedBox(height: 160, child: ErrorRetry(message: _error!, onRetry: _load));
    } else if (detail == null || file == null) {
      content = const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(_error!, style: const TextStyle(fontSize: 11, color: AppColors.error)),
            ),
          DetailLine('File ID', file.fileId),
          DetailLine('Category', file.categoryLabel),
          DetailLine('Report type', file.reportType),
          DetailLine('Type / size', '${file.fileType.toUpperCase()}  •  ${file.sizeLabel}'),
          DetailLine('Version', 'v${file.version}'),
          DetailLine('Status', file.statusLabel),
          if (file.statusReason != null) DetailLine('Status reason', file.statusReason),
          DetailLine(
            'Created',
            [
              DisplayFormat.dateTime(file.createdAt, seconds: true),
              if (file.createdBy != null) 'by ${file.createdBy}',
              if (file.createdByRole != null)
                '(${AuthService.getRoleDisplayName(file.createdByRole)})',
            ].join(' '),
          ),
          DetailLine('Related record', file.relatedRecordId),
          DetailLine('Sensor', file.sensorId),
          DetailLine('Review stage', detail.reviewStageLabel ?? detail.reviewStage),
          DetailLine('Checksum (SHA-256)', file.checksum),
          if (detail.versions.length > 1) ...[
            const Divider(height: 20, color: AppColors.border),
            const Text(
              'Version history',
              style:
                  TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textDark),
            ),
            const SizedBox(height: 4),
            for (final version in detail.versions)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 36,
                      child: Text(
                        'v${version.version}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: version.fileId == file.fileId
                              ? AppColors.primary
                              : AppColors.textDark,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        [
                          DisplayFormat.dateTime(version.createdAt),
                          if (version.createdBy != null) version.createdBy!,
                          version.fileId,
                        ].join('  •  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                      ),
                    ),
                    const SizedBox(width: 6),
                    StatusPill(
                      label: version.statusLabel,
                      color: fileStatusColor(version.fileStatus),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 10),
          SignaturePanel(
            recordType: 'file',
            recordId: file.fileId,
            onChanged: (_) => _load(),
          ),
        ],
      );
    }

    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) Navigator.of(context).pop(_changed);
      },
      child: AppDialog(
        title: file?.fileName ?? 'File ${widget.fileId}',
        titleTrailing: file == null
            ? null
            : StatusPill(label: file.statusLabel, color: fileStatusColor(file.fileStatus)),
        closeEnabled: !busy,
        onClose: () => Navigator.of(context).pop(_changed),
        actions: [
          if (file != null && canDownload && file.canDownload)
            TextButton.icon(
              onPressed: busy ? null : () => _download(file),
              icon: const Icon(Icons.download_rounded, size: 16),
              label: Text(_working == 'download' ? 'Downloading...' : 'Download'),
            ),
          if (file != null && canManage && file.canArchive)
            TextButton.icon(
              onPressed: busy ? null : () => _change(file, 'archive'),
              icon: const Icon(Icons.archive_outlined, size: 16),
              label: const Text('Archive'),
            ),
          if (file != null && canManage && file.canRestore)
            TextButton.icon(
              onPressed: busy ? null : () => _change(file, 'restore'),
              icon: const Icon(Icons.restore_rounded, size: 16),
              label: const Text('Restore'),
            ),
          if (file != null && canManage && file.canDelete)
            TextButton.icon(
              onPressed: busy ? null : () => _change(file, 'delete'),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: const Text('Delete'),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
            ),
        ],
        child: content,
      ),
    );
  }
}

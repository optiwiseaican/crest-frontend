import '../utils/json_parse.dart';

String? _text(dynamic value) {
  final text = parseStringOrNull(value)?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// The statuses of a managed file, and what may be done in each.
class FileStatus {
  const FileStatus._();

  static const String active = 'ACTIVE';
  static const String archived = 'ARCHIVED';
  static const String superseded = 'SUPERSEDED';
  static const String deleted = 'DELETED';

  static bool canArchive(String status) => status == active || status == superseded;
  static bool canRestore(String status) => status == archived || status == deleted;
  static bool canDelete(String status) => status != deleted;

  /// A deleted file must be restored before a copy can be taken.
  static bool canDownload(String status) => status != deleted;

  /// "ACTIVE" -> "Active".
  static String label(String status) => status.isEmpty
      ? 'Unknown'
      : status[0].toUpperCase() + status.substring(1).toLowerCase();
}

/// A report or export kept by the instrument (read-only, checksummed, versioned).
class ManagedFile {
  final String fileId;
  final String fileName;
  final String fileType;
  final String category;
  final String categoryLabel;
  final String? reportType;
  final int fileSize;
  final String? checksum;
  final String? createdBy;
  final String? createdByRole;
  final String? createdAt;
  final String? relatedRecordId;
  final String? sensorId;
  final int version;
  final String fileStatus;
  final String? statusReason;

  const ManagedFile({
    required this.fileId,
    required this.fileName,
    required this.fileType,
    required this.category,
    required this.categoryLabel,
    this.reportType,
    this.fileSize = 0,
    this.checksum,
    this.createdBy,
    this.createdByRole,
    this.createdAt,
    this.relatedRecordId,
    this.sensorId,
    this.version = 1,
    required this.fileStatus,
    this.statusReason,
  });

  /// Throws [FormatException] for a row without an id.
  factory ManagedFile.fromJson(Map<String, dynamic> json) {
    final id = _text(json['file_id']);
    if (id == null) throw const FormatException('file without file_id');
    final category = parseString(json['category']);
    return ManagedFile(
      fileId: id,
      fileName: _text(json['file_name']) ?? id,
      fileType: parseString(json['file_type']).toLowerCase(),
      category: category,
      categoryLabel: _text(json['category_label']) ?? category,
      reportType: _text(json['report_type']),
      fileSize: parseInt(json['file_size']),
      checksum: _text(json['checksum']),
      createdBy: _text(json['created_by_username']),
      createdByRole: _text(json['created_by_role']),
      createdAt: _text(json['created_at']),
      relatedRecordId: _text(json['related_record_id']),
      sensorId: _text(json['sensor_id']),
      version: parseInt(json['version'], fallback: 1),
      fileStatus: (_text(json['file_status']) ?? '').toUpperCase(),
      statusReason: _text(json['status_reason']),
    );
  }

  bool get canArchive => FileStatus.canArchive(fileStatus);
  bool get canRestore => FileStatus.canRestore(fileStatus);
  bool get canDelete => FileStatus.canDelete(fileStatus);
  bool get canDownload => FileStatus.canDownload(fileStatus);

  String get statusLabel => FileStatus.label(fileStatus);
  String get sizeLabel => formatBytes(fileSize);
}

/// `{key, label}` of a file category.
class FileCategory {
  final String key;
  final String label;

  const FileCategory(this.key, this.label);

  factory FileCategory.fromJson(Map<String, dynamic> json) {
    final key = _text(json['key']);
    if (key == null) throw const FormatException('category without key');
    return FileCategory(key, _text(json['label']) ?? key);
  }
}

/// One page of `GET /api/files`.
class FileListPage {
  final List<ManagedFile> files;
  final int total;
  final List<FileCategory> categories;
  final List<String> statuses;

  const FileListPage({
    required this.files,
    required this.total,
    required this.categories,
    required this.statuses,
  });

  factory FileListPage.fromJson(Map<String, dynamic> json) {
    final files = parseList(json['files'], ManagedFile.fromJson, label: 'file');
    return FileListPage(
      files: files,
      total: parseInt(json['total'], fallback: files.length),
      categories: parseList(json['categories'], FileCategory.fromJson, label: 'category'),
      statuses: parseStringList(json['statuses']),
    );
  }
}

/// `GET /api/files/{file_id}`: the file, its versions and its review stage.
class FileDetail {
  final ManagedFile file;
  final List<ManagedFile> versions;
  final String? reviewStage;
  final String? reviewStageLabel;

  const FileDetail({
    required this.file,
    required this.versions,
    this.reviewStage,
    this.reviewStageLabel,
  });

  factory FileDetail.fromJson(Map<String, dynamic> json) => FileDetail(
        file: ManagedFile.fromJson(asJsonMap(json['file'])),
        versions: parseList(json['versions'], ManagedFile.fromJson, label: 'file version'),
        reviewStage: _text(json['review_stage']),
        reviewStageLabel: _text(json['review_stage_label']),
      );
}

/// Result of `GET /api/files/verify`.
class FileVerification {
  final bool valid;
  final int verifiedFiles;
  final List<String> failedFileIds;

  const FileVerification({
    required this.valid,
    required this.verifiedFiles,
    required this.failedFileIds,
  });

  factory FileVerification.fromJson(Map<String, dynamic> json) {
    final failed = parseStringList(json['failed_file_ids']);
    return FileVerification(
      // Never report "valid" when failures are listed.
      valid: parseBool(json['valid']) && failed.isEmpty,
      verifiedFiles: parseInt(json['verified_files']),
      failedFileIds: failed,
    );
  }

  String get headline => valid
      ? 'All $verifiedFiles stored files match their checksum.'
      : '${failedFileIds.length} of $verifiedFiles stored files are changed or missing.';
}

/// "0 B", "812 B", "1.4 KB", "3.2 MB", "1.1 GB".
String formatBytes(num? bytes) {
  if (bytes == null || bytes < 0) return '--';
  if (bytes < 1024) return '${bytes.toInt()} B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(1)} ${units[unit]}';
}

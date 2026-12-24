import '../utils/json_parse.dart';

String? _text(dynamic value) {
  final text = parseStringOrNull(value)?.trim();
  return text == null || text.isEmpty ? null : text;
}

/// One backup package on the instrument.
class BackupItem {
  final String backupId;
  final String fileName;

  /// `FULL_MANUAL`, `FULL_SCHEDULED` or `PRE_RESTORE_SAFETY`.
  final String backupType;
  final String? createdAt;
  final String? createdBy;
  final int sizeBytes;
  final String? schemaVersion;
  final int fileCount;
  final String? checksum;
  final String? status;

  /// True for the copy made automatically just before a restore.
  final bool safetyCopy;

  const BackupItem({
    required this.backupId,
    required this.fileName,
    required this.backupType,
    this.createdAt,
    this.createdBy,
    this.sizeBytes = 0,
    this.schemaVersion,
    this.fileCount = 0,
    this.checksum,
    this.status,
    this.safetyCopy = false,
  });

  /// Throws [FormatException] for a row without an id.
  factory BackupItem.fromJson(Map<String, dynamic> json) {
    final id = _text(json['backup_id']);
    if (id == null) throw const FormatException('backup without backup_id');
    final type = _text(json['backup_type']) ?? 'UNKNOWN';
    return BackupItem(
      backupId: id,
      fileName: _text(json['file_name']) ?? id,
      backupType: type,
      createdAt: _text(json['created_at']),
      createdBy: _text(json['created_by']),
      sizeBytes: parseInt(json['size_bytes']),
      schemaVersion: _text(json['schema_version']),
      fileCount: parseInt(json['file_count']),
      checksum: _text(json['checksum']),
      status: _text(json['status']),
      safetyCopy: parseBool(json['safety_copy'], fallback: type == 'PRE_RESTORE_SAFETY'),
    );
  }

  String get typeLabel {
    switch (backupType) {
      case 'FULL_MANUAL':
        return 'Manual';
      case 'FULL_SCHEDULED':
        return 'Scheduled';
      case 'PRE_RESTORE_SAFETY':
        return 'Safety copy';
      default:
        return backupType;
    }
  }

  /// Name and extension for saving a copy.
  (String, String) get saveName {
    final dot = fileName.lastIndexOf('.');
    if (dot > 0 && dot < fileName.length - 1) {
      return (fileName.substring(0, dot), fileName.substring(dot + 1));
    }
    return (fileName, 'zip');
  }
}

/// The automatic backup schedule.
class BackupSchedule {
  final bool enabled;
  final String frequency;

  /// 24-hour `HH:mm`.
  final String startTime;
  final int keepCount;

  /// The folder configured (empty = the default one).
  final String directory;

  /// The folder actually used.
  final String? effectiveDirectory;
  final String? lastScheduledRun;
  final String? nextRun;
  final List<String> frequencies;

  const BackupSchedule({
    this.enabled = false,
    this.frequency = 'DAILY',
    this.startTime = '02:00',
    this.keepCount = 7,
    this.directory = '',
    this.effectiveDirectory,
    this.lastScheduledRun,
    this.nextRun,
    this.frequencies = defaultFrequencies,
  });

  static const List<String> defaultFrequencies = ['DAILY', 'WEEKLY', 'MONTHLY'];
  static const int minKeepCount = 1;
  static const int maxKeepCount = 999;

  factory BackupSchedule.fromJson(Map<String, dynamic> json) {
    final frequencies = parseStringList(json['frequencies']);
    return BackupSchedule(
      enabled: parseBool(json['enabled']),
      frequency: (_text(json['frequency']) ?? 'DAILY').toUpperCase(),
      startTime: _text(json['start_time']) ?? '02:00',
      keepCount: parseInt(json['keep_count'], fallback: 7),
      directory: parseString(json['directory']).trim(),
      effectiveDirectory: _text(json['effective_directory']),
      lastScheduledRun: _text(json['last_scheduled_run']),
      nextRun: _text(json['next_run']),
      frequencies: frequencies.isEmpty ? defaultFrequencies : frequencies,
    );
  }

  /// "DAILY" -> "Daily".
  static String frequencyLabel(String frequency) => frequency.isEmpty
      ? frequency
      : frequency[0].toUpperCase() + frequency.substring(1).toLowerCase();

  static final RegExp _time = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$');

  /// An error message, or null when [text] is a 24-hour time like `02:00`.
  static String? validateStartTime(String text) =>
      _time.hasMatch(text.trim()) ? null : 'Enter a 24-hour time like 02:00.';

  /// `2:5` is not accepted; `2:05` becomes `02:05`.
  static String normaliseStartTime(String text) {
    final match = _time.firstMatch(text.trim());
    if (match == null) return text.trim();
    return '${match.group(1)!.padLeft(2, '0')}:${match.group(2)}';
  }

  static String? validateKeepCount(String text) {
    final value = int.tryParse(text.trim());
    if (value == null || value < minKeepCount || value > maxKeepCount) {
      return 'Enter a whole number from $minKeepCount to $maxKeepCount.';
    }
    return null;
  }

  /// The keys of the edited form that differ from this schedule, as they are
  /// sent to `PUT /api/backup/schedule`. Empty when nothing changed.
  Map<String, dynamic> changedFrom({
    required bool enabled,
    required String frequency,
    required String startTime,
    required int keepCount,
    required String directory,
  }) {
    final time = normaliseStartTime(startTime);
    return {
      if (enabled != this.enabled) 'enabled': enabled,
      if (frequency != this.frequency) 'frequency': frequency,
      if (time != normaliseStartTime(this.startTime)) 'start_time': time,
      if (keepCount != this.keepCount) 'keep_count': keepCount,
      if (directory.trim() != this.directory) 'directory': directory.trim(),
    };
  }
}

/// `GET /api/backup`.
class BackupOverview {
  final List<BackupItem> backups;
  final BackupSchedule schedule;
  final bool backupInProgress;
  final bool restoreInProgress;

  /// Backup packages are not encrypted unless the backend says otherwise.
  final bool encrypted;

  const BackupOverview({
    required this.backups,
    required this.schedule,
    this.backupInProgress = false,
    this.restoreInProgress = false,
    this.encrypted = false,
  });

  factory BackupOverview.fromJson(Map<String, dynamic> json) => BackupOverview(
        backups: parseList(json['backups'], BackupItem.fromJson, label: 'backup'),
        schedule: BackupSchedule.fromJson(asJsonMap(json['schedule'])),
        backupInProgress: parseBool(json['backup_in_progress']),
        restoreInProgress: parseBool(json['restore_in_progress']),
        encrypted: parseBool(json['encrypted']),
      );
}

/// Result of `GET /api/backup/{id}/verify`.
class BackupVerification {
  final bool valid;
  final List<String> problems;

  const BackupVerification({required this.valid, required this.problems});

  factory BackupVerification.fromJson(Map<String, dynamic> json) {
    final problems = parseStringList(json['problems']);
    return BackupVerification(
      // Never report "valid" when problems are listed.
      valid: parseBool(json['valid']) && problems.isEmpty,
      problems: problems,
    );
  }
}

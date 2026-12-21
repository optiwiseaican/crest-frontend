import 'package:http/http.dart' as http;

import '../models/backup.dart';
import '../models/managed_file.dart';
import '../models/probe.dart';
import '../models/system_health.dart';
import '../utils/json_parse.dart';
import 'api_client.dart';

/// Probe registry (`/api/probes`). Reading needs `view_device_status`,
/// changes need `manage_probes`. Methods throw [ApiException].
class ProbeService {
  const ProbeService._();

  /// `(probes, statuses)`.
  static Future<(List<Probe>, List<ProbeStatusInfo>)> list() async {
    final data = await ApiClient.getMap('/api/probes');
    return (
      parseList(data['probes'], Probe.fromJson, label: 'probe'),
      parseList(data['statuses'], ProbeStatusInfo.fromJson, label: 'probe status'),
    );
  }

  /// `(probe, events)`; events are the probe's append-only history.
  static Future<(Probe, List<ProbeEvent>)> get(String probeId) async {
    final data = await ApiClient.getMap('/api/probes/${Uri.encodeComponent(probeId)}');
    return (
      Probe.fromJson(asJsonMap(data['probe'])),
      parseList(data['events'], ProbeEvent.fromJson, label: 'probe event'),
    );
  }

  /// Records a new probe; it starts as Registered. 409 when the id or the
  /// serial number is already registered.
  static Future<Probe> register({
    required String probeId,
    required String serialNumber,
    String? manufacturer,
    String? model,
    String? sensorId,
    String? notes,
  }) async {
    String? clean(String? value) {
      final text = value?.trim() ?? '';
      return text.isEmpty ? null : text;
    }

    final data = asJsonMap(await ApiClient.post('/api/probes', body: {
      'probe_id': probeId.trim(),
      'serial_number': serialNumber.trim(),
      if (clean(manufacturer) != null) 'manufacturer': clean(manufacturer),
      if (clean(model) != null) 'model': clean(model),
      if (clean(sensorId) != null) 'sensor_id': clean(sensorId),
      if (clean(notes) != null) 'notes': clean(notes),
    }));
    return Probe.fromJson(asJsonMap(data['probe']));
  }

  /// Returns the backend's message ("Probe is now Active").
  static Future<String> changeStatus(String probeId, String status, String reason) async {
    final data = asJsonMap(await ApiClient.put(
      '/api/probes/${Uri.encodeComponent(probeId)}/status',
      body: {'status': status, 'reason': reason.trim()},
    ));
    return parseString(data['message'], fallback: 'Probe is now $status');
  }

  /// Moves an out-of-service probe to [sensorId] (null = no sensor).
  static Future<String> assign(String probeId, String? sensorId, String reason) async {
    final data = asJsonMap(await ApiClient.put(
      '/api/probes/${Uri.encodeComponent(probeId)}/assignment',
      body: {'sensor_id': sensorId, 'reason': reason.trim()},
    ));
    return parseString(data['message'], fallback: 'Probe assignment updated');
  }
}

/// File manager (`/api/files`): `file_manager_view` to list and inspect,
/// `file_manager_download` to take a copy, `file_manager_manage` to archive,
/// restore or delete. Download and the manage actions also need a recent
/// password confirmation - call them through `Reauth.run`.
class FileService {
  const FileService._();

  static Future<FileListPage> list({
    String? category,
    String? status,
    String? search,
    bool includeDeleted = false,
    int limit = 50,
    int offset = 0,
  }) async {
    final text = search?.trim() ?? '';
    return FileListPage.fromJson(await ApiClient.getMap('/api/files', query: {
      'category': category,
      'status': status,
      'search': text.isEmpty ? null : text,
      if (includeDeleted) 'include_deleted': true,
      'limit': limit,
      'offset': offset,
    }));
  }

  static Future<FileDetail> get(String fileId) async =>
      FileDetail.fromJson(await ApiClient.getMap('/api/files/${Uri.encodeComponent(fileId)}'));

  /// Checks every stored file against its checksum.
  static Future<FileVerification> verifyAll() async => FileVerification.fromJson(
      await ApiClient.getMap('/api/files/verify', timeout: ApiClient.exportTimeout));

  /// The file's bytes, after the instrument verified its checksum.
  static Future<http.Response> download(String fileId, String reason) => ApiClient.download(
        '/api/files/${Uri.encodeComponent(fileId)}/download',
        query: {'reason': reason.trim()},
      );

  /// [action] is `archive`, `restore` or `delete`. Returns the backend's
  /// message ("File is now ARCHIVED").
  static Future<String> changeStatus(String fileId, String action, String reason) async {
    assert(const ['archive', 'restore', 'delete'].contains(action));
    final data = asJsonMap(await ApiClient.post(
      '/api/files/${Uri.encodeComponent(fileId)}/$action',
      body: {'reason': reason.trim()},
    ));
    return parseString(data['message'], fallback: 'File updated');
  }

  /// Generates the signed PDF report of one calibration record (needs
  /// `export_data`). Every generation is also kept in the file manager; the
  /// response headers `x-report-id` and `x-file-id` name it.
  static Future<http.Response> calibrationReport(String calibrationId) => ApiClient.download(
      '/api/calibration/history/${Uri.encodeComponent(calibrationId)}/report');
}

/// Backup and restore (`/api/backup`, needs `backup_restore_data`). Download,
/// delete and restore also need a recent password confirmation - call them
/// through `Reauth.run`.
class BackupService {
  const BackupService._();

  static Future<BackupOverview> overview() async =>
      BackupOverview.fromJson(await ApiClient.getMap('/api/backup'));

  /// Creates and verifies a full backup now. Can take minutes.
  static Future<String> create() async {
    final data = asJsonMap(await ApiClient.post('/api/backup', timeout: ApiClient.longTimeout));
    return parseString(data['message'], fallback: 'Backup created');
  }

  static Future<BackupVerification> verify(String backupId) async =>
      BackupVerification.fromJson(await ApiClient.getMap(
        '/api/backup/${Uri.encodeComponent(backupId)}/verify',
        timeout: ApiClient.longTimeout,
      ));

  static Future<http.Response> download(String backupId, String reason) => ApiClient.download(
        '/api/backup/${Uri.encodeComponent(backupId)}/download',
        query: {'reason': reason.trim()},
        timeout: ApiClient.longTimeout,
      );

  static Future<String> delete(String backupId, String reason) async {
    final data = asJsonMap(await ApiClient.post(
      '/api/backup/${Uri.encodeComponent(backupId)}/delete',
      body: {'reason': reason.trim()},
    ));
    return parseString(data['message'], fallback: 'Backup deleted');
  }

  /// Replaces ALL current data with the backup. Everyone is signed out
  /// afterwards, so the caller must send the user to the login screen.
  /// Returns the backend's message.
  static Future<String> restore(String backupId, String reason) async {
    final data = asJsonMap(await ApiClient.post(
      '/api/backup/${Uri.encodeComponent(backupId)}/restore',
      body: {'reason': reason.trim()},
      timeout: ApiClient.longTimeout,
    ));
    return parseString(data['message'],
        fallback: 'Restore completed. Everyone has been signed out; log in again.');
  }

  /// Send only the keys that changed. Returns the schedule now in force.
  static Future<BackupSchedule> updateSchedule({
    required String reason,
    required Map<String, dynamic> settings,
  }) async {
    final data = asJsonMap(await ApiClient.put('/api/backup/schedule', body: {
      'reason': reason.trim(),
      'settings': settings,
    }));
    return BackupSchedule.fromJson(asJsonMap(data['schedule']));
  }
}

/// System health (`/api/system/health`, needs `view_system_logs`).
class HealthService {
  const HealthService._();

  /// With [refresh] the checks run now; otherwise the last report is
  /// returned (the backend runs them itself when it has none yet).
  static Future<SystemHealth> get({bool refresh = true}) async =>
      SystemHealth.fromJson(await ApiClient.getMap(
        '/api/system/health',
        query: {if (!refresh) 'refresh': false},
        timeout: const Duration(seconds: 30),
      ));
}

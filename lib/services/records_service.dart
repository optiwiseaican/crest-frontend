import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/backup.dart';
import '../models/managed_file.dart';
import '../models/probe.dart';
import '../models/system_health.dart';
import '../utils/json_parse.dart';
import 'api_client.dart';

/// Probe management (`/api/probes`). Reading needs `view_device_status`,
/// changes need `manage_probes`; see the backend's `probe_routes.py` for the
/// rest. Methods throw [ApiException].
class ProbeService {
  const ProbeService._();

  static String _path(String probeId, [String suffix = '']) =>
      '/api/probes/${Uri.encodeComponent(probeId)}$suffix';

  /// `(probes, statuses)`.
  static Future<(List<Probe>, List<ProbeStatusInfo>)> list() async {
    final data = await ApiClient.getMap('/api/probes');
    return (
      parseList(data['probes'], Probe.fromJson, label: 'probe'),
      parseList(data['statuses'], ProbeStatusInfo.fromJson, label: 'probe status'),
    );
  }

  static Future<ProbeProfile> get(String probeId) async =>
      ProbeProfile.fromJson(await ApiClient.getMap(_path(probeId)));

  static Future<ProbeAuditPage> auditTrail(String probeId, {int page = 0}) async =>
      ProbeAuditPage.fromJson(
          await ApiClient.getMap(_path(probeId, '/audit'), query: {'page': page}));

  /// Records a new probe; it starts as Registered. Without `probe_id` the
  /// instrument gives the next free one. 409 when the id or the serial number
  /// is already registered.
  static Future<Probe> register(Map<String, Object?> details) async {
    final data = asJsonMap(await ApiClient.post('/api/probes', body: {
      for (final MapEntry(:key, :value) in details.entries)
        if (value != null && value != '') key: value,
    }));
    return Probe.fromJson(asJsonMap(data['probe']));
  }

  /// Changes master data; send only the fields that changed.
  static Future<String> update(
      String probeId, Map<String, Object?> changes, String reason) async {
    final data = asJsonMap(
        await ApiClient.put(_path(probeId), body: {...changes, 'reason': reason.trim()}));
    return parseString(data['message'], fallback: 'Probe $probeId updated');
  }

  /// Returns the backend's message ("Probe is now Active").
  static Future<String> changeStatus(String probeId, String status, String reason) async {
    final data = asJsonMap(await ApiClient.put(_path(probeId, '/status'),
        body: {'status': status, 'reason': reason.trim()}));
    return parseString(data['message'], fallback: 'Probe is now $status');
  }

  /// Moves a probe to [sensorId] (null = no sensor).
  static Future<String> assign(String probeId, String? sensorId, String reason) async {
    final data = asJsonMap(await ApiClient.put(_path(probeId, '/assignment'),
        body: {'sensor_id': sensorId, 'reason': reason.trim()}));
    return parseString(data['message'], fallback: 'Probe assignment updated');
  }

  /// The probes that may be named for a calibration of [sensorId].
  static Future<List<Probe>> selectable(String sensorId) async {
    final data =
        await ApiClient.getMap('/api/probes/selectable', query: {'sensor_id': sensorId});
    return parseList(data['probes'], Probe.fromJson, label: 'probe');
  }

  /// Names the probe connected to [sensorId]; a different one replaces it.
  static Future<String> select(String sensorId, String probeId,
      {required bool forCalibration}) async {
    final data = asJsonMap(await ApiClient.post('/api/probes/select', body: {
      'sensor_id': sensorId,
      'probe_id': probeId,
      'for_calibration': forCalibration,
    }));
    return parseString(data['message'], fallback: 'Probe $probeId selected');
  }

  /// Goes on with the expired probe of [sensorId] while its page stays open.
  static Future<String> overrideUse(String sensorId, String reason) async {
    final data = asJsonMap(await ApiClient.post('/api/probes/override',
        body: {'sensor_id': sensorId, 'reason': reason.trim()}));
    return parseString(data['message'], fallback: 'Override recorded.');
  }

  /// The page of [sensorId] was opened: `(session, heartbeat interval)`. The
  /// session is null when no probe is in service there.
  static Future<(int?, Duration)> startUsage(String sensorId) async {
    final data =
        asJsonMap(await ApiClient.post('/api/probes/usage', body: {'sensor_id': sensorId}));
    return (
      parseIntOrNull(data['session_id']),
      Duration(seconds: parseInt(data['heartbeat_seconds'], fallback: 50)),
    );
  }

  /// Keeps a session alive, or ends it. False when it is over.
  static Future<bool> touchUsage(int sessionId, {bool end = false}) async => parseBool(asJsonMap(
      await ApiClient.put('/api/probes/usage/$sessionId',
          query: end ? {'end': true} : null))['open']);

  static Future<Uint8List> photo(String probeId) async =>
      (await ApiClient.download(_path(probeId, '/photo'))).bodyBytes;

  static Future<String> savePhoto(String probeId, Uint8List image) async {
    final data = asJsonMap(await ApiClient.put(_path(probeId, '/photo'),
        body: {'image_base64': base64Encode(image)}, timeout: ApiClient.exportTimeout));
    return parseString(data['message'], fallback: 'Probe photo saved');
  }

  /// The Probe Details Report (PDF); a copy is kept in the file manager.
  static Future<http.Response> report(String probeId) =>
      ApiClient.download(_path(probeId, '/report'));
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

import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../config/constants.dart';
import '../../models/device_data.dart';
import '../../services/auth_service.dart';
import '../../services/websocket_service.dart';
import '../../state/device_store.dart';
import '../../utils/json_parse.dart';
import '../../widgets/glass.dart';
import 'backup_screen.dart';
import 'calibration_acceptance_screen.dart';
import 'password_policy_screen.dart';
import 'system_health_screen.dart';

/// Device information: live sensor status and details of this installation.
/// Shown inside the dashboard shell (no Scaffold of its own). Everything on
/// it comes from the live data store or from named constants. Users with
/// `manage_users` can open the password policy from here, users with
/// `configure_device` the calibration acceptance limits, users with
/// `backup_restore_data` backup and restore, and users with
/// `view_system_logs` the system health report.
class SettingsScreenWrapper extends StatefulWidget {
  const SettingsScreenWrapper({super.key});

  @override
  State<SettingsScreenWrapper> createState() => _SettingsScreenWrapperState();
}

class _SettingsScreenWrapperState extends State<SettingsScreenWrapper> {
  bool _showPasswordPolicy = false;
  bool _showAcceptance = false;
  bool _showBackup = false;
  bool _showHealth = false;

  @override
  Widget build(BuildContext context) {
    final canManagePolicy = AuthService.can('manage_users');
    final canConfigure = AuthService.can('configure_device');
    if (_showPasswordPolicy && canManagePolicy) {
      return PasswordPolicyScreen(onBack: () => setState(() => _showPasswordPolicy = false));
    }
    if (_showAcceptance && canConfigure) {
      return CalibrationAcceptanceScreen(onBack: () => setState(() => _showAcceptance = false));
    }
    final canBackup = AuthService.can('backup_restore_data');
    final canViewHealth = AuthService.can('view_system_logs');
    if (_showBackup && canBackup) {
      return BackupRestoreScreen(onBack: () => setState(() => _showBackup = false));
    }
    if (_showHealth && canViewHealth) {
      return SystemHealthScreen(onBack: () => setState(() => _showHealth = false));
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Device Information',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textDark),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<Map<String, DeviceData>>(
            valueListenable: DeviceStore.I.sensors,
            builder: (context, sensors, _) => _SensorsCard(sensors: sensors),
          ),
          const SizedBox(height: 12),
          const _SystemCard(),
          if (canConfigure) ...[
            const SizedBox(height: 12),
            _LinkCard(
              icon: Icons.rule_rounded,
              title: 'Calibration acceptance',
              subtitle: 'Slope, offset and deviation limits, calibration frequency',
              onTap: () => setState(() => _showAcceptance = true),
            ),
          ],
          if (canManagePolicy) ...[
            const SizedBox(height: 12),
            _LinkCard(
              icon: Icons.password_rounded,
              title: 'Password policy',
              subtitle: 'Password rules, expiry and account lockout',
              onTap: () => setState(() => _showPasswordPolicy = true),
            ),
          ],
          if (canBackup) ...[
            const SizedBox(height: 12),
            _LinkCard(
              icon: Icons.backup_outlined,
              title: 'Backup & restore',
              subtitle: 'Make, check, download and restore backups; backup schedule',
              onTap: () => setState(() => _showBackup = true),
            ),
          ],
          if (canViewHealth) ...[
            const SizedBox(height: 12),
            _LinkCard(
              icon: Icons.monitor_heart_outlined,
              title: 'System health',
              subtitle: 'Database, storage, audit trail, backups, sensors and clock',
              onTap: () => setState(() => _showHealth = true),
            ),
          ],
        ],
      ),
    );
  }
}

/// Entry to a settings sub-screen.
class _LinkCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LinkCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: EdgeInsets.zero,
      borderRadius: 14,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _SensorsCard extends StatelessWidget {
  final Map<String, DeviceData> sensors;

  const _SensorsCard({required this.sensors});

  @override
  Widget build(BuildContext context) {
    final ids = sensors.keys.toList()..sort();
    final online = sensors.values.where((s) => s.isOnline).length;
    final allOffline = online == 0;
    final statusColor = allOffline ? AppColors.error : AppColors.success;

    return GlassContainer(
      padding: EdgeInsets.zero,
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  allOffline ? Icons.sensors_off_rounded : Icons.sensors_rounded,
                  color: statusColor,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ids.isEmpty
                            ? 'No sensor data received'
                            : '$online of ${ids.length} sensors online',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                      Text(
                        allOffline
                            ? 'Check the probe and cable connections'
                            : 'Receiving live readings',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMedium),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final id in ids) ...[
            const Divider(height: 1, color: AppColors.border),
            _sensorRow(id, sensors[id]!),
          ],
        ],
      ),
    );
  }

  Widget _sensorRow(String id, DeviceData sensor) {
    final online = sensor.isOnline;
    final color = online ? AppColors.success : AppColors.textLight;
    final ph = sensor.phValue;
    final temp = sensor.tempValue;
    final name = sensor.friendlyName;

    final reading = !online
        ? 'Offline'
        : [
            ph == null ? 'pH ${sensor.pH}' : 'pH ${ph.toStringAsFixed(2)}',
            if (temp != null)
              '${temp.toStringAsFixed(1)} °C${sensor.tempIsFallback ? ' (default)' : ''}',
          ].join('  •  ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name == null || name.isEmpty || name == id ? id : '$name ($id)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ),
          Text(
            reading,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: online ? AppColors.textDark : AppColors.textMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard();

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;
    final username = parseStringOrNull(user?['username']) ?? '-';
    final role = parseStringOrNull(user?['role_display_name']) ??
        AuthService.getRoleDisplayName(parseStringOrNull(user?['role']));

    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      borderRadius: 14,
      child: Column(
        children: [
          _row('App version', AppConstants.appVersion, Icons.system_update_rounded),
          const Divider(height: 1, color: AppColors.border),
          _row('Instrument service', AppConstants.baseUrl, Icons.dns_rounded),
          const Divider(height: 1, color: AppColors.border),
          ValueListenableBuilder<bool>(
            valueListenable: WSService.I.connected,
            builder: (context, connected, _) => _row(
              'Live data link',
              connected ? 'Connected' : 'Not connected',
              Icons.sync_alt_rounded,
              valueColor: connected ? AppColors.success : AppColors.error,
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          _row('Signed in as', '$username ($role)', Icons.person_outline_rounded),
        ],
      ),
    );
  }

  Widget _row(String label, String value, IconData icon, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 12),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textMedium,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: valueColor ?? AppColors.textDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

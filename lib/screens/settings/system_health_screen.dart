import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../models/system_health.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/records_service.dart';
import '../../utils/display_format.dart';
import '../../widgets/admin_kit.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/glass.dart';

/// The state of each part of the system: database, storage, audit trail,
/// backups, sensors and clock. Needs `view_system_logs`; the backend enforces
/// it. Opened from the settings page and shown inside the dashboard shell.
class SystemHealthScreen extends StatefulWidget {
  /// Returns to the settings page.
  final VoidCallback onBack;

  const SystemHealthScreen({super.key, required this.onBack});

  @override
  State<SystemHealthScreen> createState() => _SystemHealthScreenState();
}

class _SystemHealthScreenState extends State<SystemHealthScreen> {
  SystemHealth? _health;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Opening the page shows the last report; "Run check" runs the checks now.
    if (AuthService.can('view_system_logs')) _load(refresh: false);
  }

  Future<void> _load({required bool refresh}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final health = await HealthService.get(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _health = health;
        _loading = false;
      });
      if (refresh) AppSnack.info(context, 'Health check completed: ${health.overall}');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.userMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.can('view_system_logs')) {
      return const NoAccess(what: 'viewing the system health');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'System Health',
          onBack: widget.onBack,
          backTooltip: 'Back to settings',
          actions: [
            PrimaryActionButton(
              label: _loading ? 'Checking...' : 'Run check',
              icon: Icons.monitor_heart_outlined,
              busy: _loading,
              onPressed: () => _load(refresh: true),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    final health = _health;
    if (_error != null && health == null) {
      return ErrorRetry(message: _error!, onRetry: () => _load(refresh: true));
    }
    if (health == null) return const Center(child: CircularProgressIndicator());

    final color = HealthLevel.colorOf(health.overall);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (_error != null) InfoNote(_error!, color: AppColors.error),
        GlassContainer(
          padding: const EdgeInsets.all(14),
          borderRadius: 14,
          color: color.withValues(alpha: 0.10),
          borderColor: color.withValues(alpha: 0.55),
          child: Row(
            children: [
              Icon(HealthLevel.iconOf(health.overall), size: 34, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      health.overall,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color),
                    ),
                    Text(
                      health.summary,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    Text(
                      'Last check: ${DisplayFormat.dateTime(health.checkedAt, seconds: true)}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textMedium),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final component in health.components) ...[
          _componentCard(component),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _componentCard(HealthComponent component) {
    final color = HealthLevel.colorOf(component.status);
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderRadius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(HealthLevel.iconOf(component.status), size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  component.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              StatusPill(label: component.status, color: color),
            ],
          ),
          if (component.message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                component.message,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: component.status == HealthLevel.healthy ? AppColors.textDark : color,
                ),
              ),
            ),
          if (component.details.isNotEmpty) const SizedBox(height: 4),
          for (final (label, value) in component.details) DetailLine(label, value),
        ],
      ),
    );
  }
}

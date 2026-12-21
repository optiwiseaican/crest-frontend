import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config/app_theme.dart';
import '../../utils/json_parse.dart';
import 'audit_models.dart';
import 'audit_trail.dart';

/// Read-only view of everything one audit record carries.
class AuditDetailDialog extends StatelessWidget {
  final Map<String, dynamic> row;

  const AuditDetailDialog({super.key, required this.row});

  static Future<void> show(BuildContext context, Map<String, dynamic> row) => showDialog<void>(
        context: context,
        builder: (_) => AuditDetailDialog(row: row),
      );

  static final DateFormat _timeFormat = DateFormat('dd MMM yyyy, HH:mm:ss');

  String? _text(String key) {
    final value = parseString(row[key]).trim();
    return value.isEmpty ? null : value;
  }

  @override
  Widget build(BuildContext context) {
    final at = parseDateTime(row['timestamp']);
    final result = auditResultLabel(row);
    final resultColor = auditResultColor(result);
    final changes = auditChanges(row);
    final entity = [_text('entity_type'), _text('entity_id')].whereType<String>().join(' / ');
    final action = _text('action');

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _text('sequence') ?? 'Audit record',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  AuditResultPill(result: result, color: resultColor),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _line('Timestamp', at == null ? _text('timestamp') : _timeFormat.format(at)),
                      _line('Timestamp (UTC)', _text('timestamp_utc')),
                      _line('User', auditUserLabel(row)),
                      _line('Name', _text('performed_by_name')),
                      _line('Role', _text('performed_by_role')),
                      _line('Module', _text('module') == null ? null : auditModuleLabel(row['module'])),
                      _line('Category', _text('category')),
                      _line('Action', action == null ? null : auditActionLabel(action)),
                      _line('Entity', entity.isEmpty ? null : entity),
                      _line('Sensor', _text('sensor_id')),
                      _line('Result', result),
                      _line('Error', _text('error_message')),
                      _line('Reason', _text('reason')),
                      _line('Old value', _text('old_value')),
                      _line('New value', _text('new_value')),
                      if (changes.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        const Text('Changes', style: _labelStyle),
                        const SizedBox(height: 4),
                        _changesTable(changes),
                        const SizedBox(height: 6),
                      ],
                      _line('IP address', _text('ip_address')),
                      _line('Session', _text('session_id')),
                      _line('Time source', _text('time_source')),
                      _line('Clock integrity', _text('clock_integrity')),
                      _line('Integrity', _text('integrity')),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  ),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const TextStyle _labelStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: AppColors.textMedium,
  );

  static const TextStyle _valueStyle = TextStyle(fontSize: 12, color: AppColors.textDark);

  Widget _line(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(label, style: _labelStyle)),
          Expanded(child: Text(value ?? '-', style: _valueStyle)),
        ],
      ),
    );
  }

  Widget _changesTable(List<AuditChange> changes) {
    Widget cell(String text, {bool header = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(text, style: header ? _labelStyle : _valueStyle),
        );

    return Table(
      border: TableBorder.all(color: AppColors.border, borderRadius: BorderRadius.circular(8)),
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: FlexColumnWidth(3),
        2: FlexColumnWidth(3),
      },
      children: [
        TableRow(
          decoration: const BoxDecoration(color: AppColors.surfaceVariant),
          children: [
            cell('Field', header: true),
            cell('Old', header: true),
            cell('New', header: true),
          ],
        ),
        for (final change in changes)
          TableRow(
            children: [cell(change.field), cell(change.oldValue), cell(change.newValue)],
          ),
      ],
    );
  }
}

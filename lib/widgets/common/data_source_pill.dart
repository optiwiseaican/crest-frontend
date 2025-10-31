import 'package:flutter/material.dart';

class DataSourcePill extends StatelessWidget {
  final String dataSource; // 'real_sensor' | 'dummy' | 'fallback_dummy' | 'unknown'
  const DataSourcePill({super.key, required this.dataSource});

  @override
  Widget build(BuildContext context) {
    late Color c;
    late String text;
    late IconData icon;

    switch (dataSource) {
      case 'real_sensor':
        c = Colors.green;   text = 'Real';      icon = Icons.sensors;
        break;
      case 'dummy':
        c = Colors.blue;    text = 'Simulated'; icon = Icons.science;
        break;
      case 'fallback_dummy':
        c = Colors.orange;  text = 'Fallback';  icon = Icons.warning_amber;
        break;
      default:
        c = Colors.grey;    text = 'Unknown';   icon = Icons.help_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        border: Border.all(color: c, width: 1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 11)),
        ],
      ),
    );
  }
}

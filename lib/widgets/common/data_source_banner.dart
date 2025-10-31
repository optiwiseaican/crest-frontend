import 'package:flutter/material.dart';

class DataSourceBanner extends StatelessWidget {
  final String dataSource;

  const DataSourceBanner({
    super.key,
    required this.dataSource,
  });

  @override
  Widget build(BuildContext context) {
    Color bannerColor;
    IconData bannerIcon;
    String bannerText;

    switch (dataSource) {
      case 'dummy':
        bannerColor = Colors.blue;
        bannerIcon = Icons.science;
        bannerText = 'Using Simulated Data';
        break;
      case 'real_sensor':
        bannerColor = Colors.green;
        bannerIcon = Icons.sensors;
        bannerText = 'Using Real Sensor Data';
        break;
      case 'fallback_dummy':
        bannerColor = Colors.orange;
        bannerIcon = Icons.warning_amber;
        bannerText = 'Sensor Not Found - Using Dummy Data';
        break;
      default:
        bannerColor = Colors.grey;
        bannerIcon = Icons.help_outline;
        bannerText = 'Unknown Data Source';
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bannerColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bannerColor, width: 2),
      ),
      child: Row(
        children: [
          Icon(bannerIcon, color: bannerColor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              bannerText,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: bannerColor,
              ),
            ),
          ),
          if (dataSource == 'fallback_dummy')
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: bannerColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: bannerColor.withOpacity(0.5),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

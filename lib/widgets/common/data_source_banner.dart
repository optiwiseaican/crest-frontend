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
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bannerColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: bannerColor.withOpacity(0.6), width: 1),
      ),
      child: Row(
        children: [
          Icon(bannerIcon, color: bannerColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              bannerText,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: bannerColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (dataSource == 'fallback_dummy')
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: bannerColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: bannerColor.withOpacity(0.4),
                    blurRadius: 6,
                    spreadRadius: 1,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

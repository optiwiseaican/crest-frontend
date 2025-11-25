import 'package:flutter/material.dart';

class DataSourceBanner extends StatelessWidget {
  final String dataSource;
  final bool isOnline;

  const DataSourceBanner({
    Key? key,
    required this.dataSource,
    required this.isOnline,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (isOnline) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      color: Colors.red.shade100,
      child: Row(
        children: [
          Icon(Icons.warning, color: Colors.red.shade900, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'SENSOR OFFLINE - Check hardware connection',
              style: TextStyle(
                color: Colors.red.shade900,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';

class DataSourcePill extends StatelessWidget {
  final String dataSource;
  final bool isOnline;

  const DataSourcePill({
    Key? key,
    required this.dataSource,
    required this.isOnline,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Color bgColor;
    Color textColor;
    String displayText;

    if (!isOnline) {
      bgColor = Colors.red.shade100;
      textColor = Colors.red.shade900;
      displayText = 'OFFLINE';
    } else {
      bgColor = Colors.green.shade100;
      textColor = Colors.green.shade900;
      displayText = 'REAL SENSOR';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        displayText,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
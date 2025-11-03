import 'package:flutter/material.dart';

import '../../../models/device_data.dart';
import '../../../widgets/common/data_source_banner.dart';

class PhTab extends StatelessWidget {
  final DeviceData data;

  const PhTab({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Basic responsive breakpoints tuned for RPi displays (e.g., 1366x768 or smaller windows)
        final bool isNarrow = constraints.maxWidth < 980;
        final bool isVeryNarrow = constraints.maxWidth < 720;
        final bool isShort = constraints.maxHeight < 700;

        final EdgeInsets pagePadding =
        const EdgeInsets.symmetric(horizontal: 16, vertical: 12);

        return Container(
          color: Colors.grey.shade50,
          child: SafeArea(
            // Scroll to avoid overflow on short screens
            child: SingleChildScrollView(
              padding: pagePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DataSourceBanner(dataSource: data.dataSource),
                  const SizedBox(height: 12),
                  _MainPhCard(
                    data: data,
                    isNarrow: isNarrow || isShort,
                    isVeryNarrow: isVeryNarrow,
                  ),
                  const SizedBox(height: 16),
                  _BottomCards(
                    data: data,
                    isNarrow: isNarrow || isShort,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MainPhCard extends StatelessWidget {
  final DeviceData data;
  final bool isNarrow;
  final bool isVeryNarrow;

  const _MainPhCard({
    required this.data,
    required this.isNarrow,
    required this.isVeryNarrow,
  });

  @override
  Widget build(BuildContext context) {
    final cardPadding = EdgeInsets.all(isVeryNarrow ? 16 : 20);

    final card = Container(
      padding: cardPadding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: isNarrow ? _stackedContent(context) : _wideContent(context),
    );

    return card;
  }

  Widget _wideContent(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // pH Color Bar
        Container(
          width: 42,
          height: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.red,
                Colors.orange,
                Colors.yellow,
                Colors.green,
                Colors.cyan,
                Colors.blue,
                Colors.purple,
              ],
            ),
          ),
        ),
        const SizedBox(width: 20),
        // pH value area
        Expanded(
          child: data.calibrationActive
              ? _CalibrationDisplay(data: data, compact: false)
              : _NormalDisplay(data: data, compact: false),
        ),
        const SizedBox(width: 20),
        // Right info chips
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _infoCard(
                'Temperature',
                '${data.temperature.toStringAsFixed(1)} °C',
                Icons.thermostat,
                Colors.orange,
              ),
              const SizedBox(height: 10),
              _infoCard(
                'Voltage',
                data.calibrationActive
                    ? '${data.voltageMv.toStringAsFixed(2)} mV'
                    : '${(data.voltage * 1000).toStringAsFixed(1)} mV',
                Icons.bolt,
                Colors.blue,
              ),
              const SizedBox(height: 10),
              _slopeCard(data.slope),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stackedContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top row: bar + value
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 120,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.red,
                    Colors.orange,
                    Colors.yellow,
                    Colors.green,
                    Colors.cyan,
                    Colors.blue,
                    Colors.purple,
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Value area
            Expanded(
              child: data.calibrationActive
                  ? _CalibrationDisplay(data: data, compact: true)
                  : _NormalDisplay(data: data, compact: true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Info chips flow under on small screens
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 10,
          runSpacing: 10,
          children: [
            _infoCard(
              'Temperature',
              '${data.temperature.toStringAsFixed(1)} °C',
              Icons.thermostat,
              Colors.orange,
            ),
            _infoCard(
              'Voltage',
              data.calibrationActive
                  ? '${data.voltageMv.toStringAsFixed(2)} mV'
                  : '${(data.voltage * 1000).toStringAsFixed(1)} mV',
              Icons.bolt,
              Colors.blue,
            ),
            _slopeCard(data.slope),
          ],
        ),
      ],
    );
  }
}

class _BottomCards extends StatelessWidget {
  final DeviceData data;
  final bool isNarrow;

  const _BottomCards({
    required this.data,
    required this.isNarrow,
  });

  @override
  Widget build(BuildContext context) {
    // Using Wrap so cards stack on small widths
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        _bottomCard(
          title: 'Device Status',
          width: _cardWidth(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detailRow(
                'Battery',
                '${data.battery.toStringAsFixed(1)}%',
                Icons.battery_full,
                _getBatteryColor(data.battery),
              ),
              const Divider(height: 28),
              _detailRow(
                'Connection',
                data.isConnected ? 'Connected' : 'Disconnected',
                data.isConnected ? Icons.wifi : Icons.wifi_off,
                data.isConnected ? Colors.green : Colors.red,
              ),
              const Divider(height: 28),
              _detailRow(
                'Device ID',
                data.deviceId,
                Icons.memory,
                Colors.blue,
              ),
            ],
          ),
        ),
        _bottomCard(
          title: 'Calibration',
          width: _cardWidth(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detailRow(
                'Slope',
                '${data.slope.toStringAsFixed(1)}%',
                Icons.trending_up,
                _getSlopeColor(data.slope),
              ),
              const Divider(height: 28),
              _detailRow(
                'Status',
                data.calibrationActive ? 'Calibrating...' : 'Ready',
                data.calibrationActive ? Icons.science : Icons.check_circle,
                data.calibrationActive ? Colors.orange : Colors.green,
              ),
              const Divider(height: 28),
              _detailRow('Offset', '--', Icons.tune, Colors.grey),
            ],
          ),
        ),
      ],
    );
  }

  double _cardWidth(BuildContext context) {
    final maxW = MediaQuery.of(context).size.width;
    // Try to keep two columns on larger screens, single column on narrow
    if (maxW >= 1100) return (maxW - 16 * 3) / 2;
    if (maxW >= 900) return (maxW - 16 * 3) / 2;
    return maxW - 16 * 2; // full width on small
  }

  Widget _bottomCard({
    required String title,
    required Widget child,
    required double width,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: width,
        // min width to look nice when wrapping
        minWidth: width.clamp(280, double.infinity),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// Normal pH display
class _NormalDisplay extends StatelessWidget {
  final DeviceData data;
  final bool compact;

  const _NormalDisplay({required this.data, required this.compact});

  @override
  Widget build(BuildContext context) {
    final bigSize = compact ? 56.0 : 72.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'pH',
              style: TextStyle(
                fontSize: 22,
                color: Colors.black54,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: data.isConnected ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
                boxShadow: data.isConnected
                    ? [
                  BoxShadow(
                    color: Colors.green.withOpacity(0.5),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ]
                    : [],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              data.isConnected ? 'LIVE' : 'OFFLINE',
              style: TextStyle(
                fontSize: 10.5,
                color: data.isConnected ? Colors.green : Colors.grey,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          data.ph.toStringAsFixed(2),
          maxLines: 1,
          overflow: TextOverflow.fade,
          softWrap: false,
          style: TextStyle(
            fontSize: bigSize,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        ),
      ],
    );
  }
}

/// Calibration mode display
class _CalibrationDisplay extends StatelessWidget {
  final DeviceData data;
  final bool compact;

  const _CalibrationDisplay({required this.data, required this.compact});

  @override
  Widget build(BuildContext context) {
    final valueSize = compact ? 44.0 : 56.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'CALIBRATING',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.orange.withOpacity(0.5),
                    blurRadius: 8,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (data.expectedBufferPh != null) ...[
          Text(
            'Expected: pH ${data.expectedBufferPh!.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 15,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Icon(Icons.bolt, color: Colors.blue, size: 28),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                data.voltageMv.toStringAsFixed(2),
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  fontSize: valueSize,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text(
                'mV',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  color: Colors.black54,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Live voltage reading',
          style: TextStyle(
            fontSize: 12.5,
            color: Colors.grey.shade500,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

Widget _infoCard(String label, String value, IconData icon, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withOpacity(0.28), width: 1),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ],
    ),
  );
}

Widget _slopeCard(double slope) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.purple.shade50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: Colors.purple.shade200,
        width: 1.5,
      ),
    ),
    child: Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.trending_up,
              size: 16,
              color: Colors.purple.shade700,
            ),
            const SizedBox(width: 6),
            const Text(
              'Avg. Slope',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${slope.toStringAsFixed(1)}%',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.purple.shade700,
          ),
        ),
      ],
    ),
  );
}

Widget _detailRow(String label, String value, IconData icon, Color color) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Color _getBatteryColor(double battery) {
  if (battery > 50) return Colors.green;
  if (battery > 20) return Colors.orange;
  return Colors.red;
}

Color _getSlopeColor(double slope) {
  if (slope >= 95 && slope <= 105) return Colors.green;
  if (slope >= 90 && slope <= 110) return Colors.orange;
  return Colors.red;
}

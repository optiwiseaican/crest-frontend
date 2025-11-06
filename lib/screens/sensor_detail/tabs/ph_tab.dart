import 'package:flutter/material.dart';
import '../../../models/device_data.dart';
import '../../../widgets/common/data_source_banner.dart';
import '../../../state/device_store.dart'; // Needed only for PhTile if you keep it inline elsewhere

// -----------------------------------------------------------------------------
// DESIGN TOKENS
// -----------------------------------------------------------------------------
class DS {
  static const radius = 12.0;
  static const gap = 12.0;
  static const cardPad = EdgeInsets.all(14);

  static final grey100 = Colors.grey.shade100;
  static final grey200 = Colors.grey.shade200;
  static final grey300 = Colors.grey.shade300;
  static final grey600 = Colors.grey.shade600;
  static final grey800 = Colors.grey.shade800;

  static const good = Color(0xFF15B37A);
  static const warn = Color(0xFFF59E0B);
  static const bad  = Color(0xFFE53935);
  static const brand = Color(0xFF6236FF);
}

// -----------------------------------------------------------------------------
// MAIN TAB
// -----------------------------------------------------------------------------
class PhTab extends StatelessWidget {
  final DeviceData data;
  const PhTab({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: DS.grey100,
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          DataSourceBanner(dataSource: data.dataSource),
          const SizedBox(height: 10),

          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ========= LEFT COLUMN =========
                Expanded(
                  flex: 5,
                  child: Column(
                    children: [
                      ProCard(
                        child: Row(
                          children: [
                            // Slim pH spectrum bar
                            Container(
                              width: 16,
                              height: 110,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFFF6B6B),
                                    Color(0xFFFFC15E),
                                    Color(0xFFFFEB6E),
                                    Color(0xFF59D98A),
                                    Color(0xFF58C7F3),
                                    Color(0xFF7D6BFF),
                                    Color(0xFFBF69FF),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: DS.gap),
                            // Re-usable pH tile
                            const SizedBox(width: 110, height: 110, child: PhTile()),
                            const SizedBox(width: DS.gap),
                            // Mode + reading details
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        data.calibrationActive
                                            ? Icons.science_outlined
                                            : Icons.stacked_line_chart,
                                        size: 16,
                                        color: DS.grey800,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        data.calibrationActive
                                            ? 'Calibration Mode'
                                            : 'Measurement Mode',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (data.calibrationActive)
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        const Icon(Icons.bolt, color: Colors.blue, size: 18),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${data.voltageMv.toStringAsFixed(1)} mV',
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            height: 1.0,
                                          ),
                                        ),
                                        if (data.expectedBufferPh != null) ...[
                                          const SizedBox(width: 10),
                                          Text(
                                            'Target pH ${data.expectedBufferPh!.toStringAsFixed(2)}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: DS.grey600,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ],
                                    )
                                  else
                                    Text(
                                      'Stable reading stream',
                                      style: TextStyle(fontSize: 12, color: DS.grey600),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: DS.gap),

                      // Stats row
                      ProCard(
                        dense: true,
                        child: Row(
                          children: [
                            Expanded(
                              child: StatTile(
                                icon: Icons.thermostat,
                                label: 'Temperature',
                                value: '${data.temperature.toStringAsFixed(1)}°C',
                                color: DS.warn,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: StatTile(
                                icon: Icons.battery_full,
                                label: 'Battery',
                                value: '${data.battery.toStringAsFixed(0)}%',
                                color: _batteryColor(data.battery),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: StatTile(
                                icon: Icons.bolt,
                                label: 'Voltage',
                                value: data.calibrationActive
                                    ? '${data.voltageMv.toStringAsFixed(0)} mV'
                                    : '${(data.voltage * 1000).toStringAsFixed(0)} mV',
                                color: Colors.blue,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: DS.gap),

                      // Device status grid
                      Expanded(
                        child: ProCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SectionHeader(
                                icon: Icons.devices_other,
                                title: 'Device Status',
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: StatusPane(
                                        title: 'Device ID',
                                        value: data.deviceId,
                                        icon: Icons.memory,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: StatusPane(
                                        title: 'Connection',
                                        value: data.isConnected ? 'Connected' : 'Disconnected',
                                        icon: data.isConnected ? Icons.wifi : Icons.wifi_off,
                                        tint: data.isConnected
                                            ? const Color(0xFFE9F8EF)
                                            : const Color(0xFFFFEFEE),
                                        iconColor:
                                        data.isConnected ? DS.good : DS.bad,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                // ========= RIGHT COLUMN =========
                Expanded(
                  flex: 4,
                  child: ProCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionHeader(
                          icon: Icons.tune,
                          title: 'Calibration Summary',
                        ),
                        const SizedBox(height: 8),
                        // Rows read like a summary sheet
                        SummaryRow(
                          icon: Icons.trending_up,
                          iconBg: const Color(0xFFEFF9F3),
                          iconColor: DS.good,
                          label: 'Slope',
                          value: '${data.slope.toStringAsFixed(1)}%',
                          valueColor: _slopeColor(data.slope),
                          bold: true,
                        ),
                        const Divider(height: 18),
                        SummaryRow(
                          icon: data.calibrationActive
                              ? Icons.science
                              : Icons.verified_outlined,
                          iconBg: data.calibrationActive
                              ? const Color(0xFFFFF4E6)
                              : const Color(0xFFEFF9F3),
                          iconColor:
                          data.calibrationActive ? DS.warn : DS.good,
                          label: 'Status',
                          value: data.calibrationActive ? 'Calibrating' : 'Ready',
                          bold: true,
                        ),
                        const Divider(height: 18),
                        SummaryRow(
                          icon: Icons.timelapse,
                          iconBg: const Color(0xFFF3EEFF),
                          iconColor: DS.brand,
                          label: 'Reading',
                          value: data.calibrationActive
                              ? '${data.voltageMv.toStringAsFixed(1)} mV'
                              : 'pH ${data.ph.toStringAsFixed(2)}',
                        ),
                        const Spacer(),
                        // Legend footer
                        // LegendBar(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Helpers
  static Color _batteryColor(double b) {
    if (b > 50) return DS.good;
    if (b > 20) return DS.warn;
    return DS.bad;
  }

  static Color _slopeColor(double slope) {
    if (slope >= 95 && slope <= 105) return DS.good;
    if (slope >= 90 && slope <= 110) return DS.warn;
    return DS.bad;
  }
}

// -----------------------------------------------------------------------------
// BUILDING BLOCKS
// -----------------------------------------------------------------------------
class ProCard extends StatelessWidget {
  final Widget child;
  final bool dense;
  const ProCard({super.key, required this.child, this.dense = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: dense ? const EdgeInsets.all(10) : DS.cardPad,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(DS.radius),
        border: Border.all(color: DS.grey200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

class SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const SectionHeader({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: DS.grey800),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: .2,
          ),
        ),
        const Expanded(child: Divider(height: 1, indent: 8)),
      ],
    );
  }
}

class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(.28)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withOpacity(.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 10, color: DS.grey600)),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StatusPane extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color? tint;
  final Color? iconColor;

  const StatusPane({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    this.tint,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tint ?? Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DS.grey200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor ?? DS.grey800),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.fade,
                softWrap: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SummaryRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  const SummaryRow({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Icon avatar
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: DS.grey600)),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: valueColor,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class LegendBar extends StatelessWidget {
  const LegendBar({super.key});

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c) =>
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(20)));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: DS.grey100,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DS.grey200),
      ),
      child: Row(
        children: [
          dot(DS.good), const SizedBox(width: 6),
          const Text('Good (95–105%)', style: TextStyle(fontSize: 11)),
          const SizedBox(width: 12),
          dot(DS.warn), const SizedBox(width: 6),
          const Text('OK (90–110%)', style: TextStyle(fontSize: 11)),
          const SizedBox(width: 12),
          dot(DS.bad), const SizedBox(width: 6),
          const Text('Recalibrate', style: TextStyle(fontSize: 11)),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// If you already have PhTile defined elsewhere, remove this stub and import it.
// This keeps the same 110x104 professional tile with LIVE badge & no overflow.
// -----------------------------------------------------------------------------
class PhTile extends StatelessWidget {
  const PhTile({super.key});
  Color _statusColor(bool connected) => connected ? Colors.green : Colors.grey;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: const TextScaler.linear(1.0)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
              Color(0xFFFF6B6B), Color(0xFFFFC15E), Color(0xFFFFEB6E),
              Color(0xFF59D98A), Color(0xFF58C7F3), Color(0xFF7D6BFF), Color(0xFFBF69FF),
            ],
            ),
          ),
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 6, left: 6,
                  child: ValueListenableBuilder(
                    valueListenable: DeviceStore.I.device,
                    builder: (_, deviceData, __) {
                      final isLive = deviceData.isConnected == true;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white.withOpacity(0.18)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7, height: 7,
                              decoration: BoxDecoration(
                                color: _statusColor(isLive), shape: BoxShape.circle,
                                boxShadow: isLive ? [BoxShadow(color: Colors.green.withOpacity(0.6), blurRadius: 6, spreadRadius: .5)] : null,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isLive ? 'LIVE' : 'OFF',
                              style: TextStyle(
                                fontSize: 9.5, letterSpacing: .6, fontWeight: FontWeight.w700,
                                color: Colors.white.withOpacity(.95),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96, maxHeight: 78),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ValueListenableBuilder(
                        valueListenable: DeviceStore.I.device,
                        builder: (_, deviceData, __) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.science, color: Colors.white, size: 14),
                                  SizedBox(width: 6),
                                  Text('pH',
                                    style: TextStyle(
                                      color: Colors.white, fontWeight: FontWeight.w700,
                                      letterSpacing: .3, fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                deviceData.ph.toStringAsFixed(2),
                                maxLines: 1, softWrap: false, overflow: TextOverflow.fade,
                                style: const TextStyle(
                                  color: Colors.white, fontSize: 30,
                                  fontWeight: FontWeight.w800, height: 1.0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${deviceData.temperature.toStringAsFixed(1)}°C',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(.92),
                                  fontSize: 11, fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/connected_device.dart';
import '../../utils/sensor_type.dart';
import 'data_source_pill.dart';

class DeviceBar extends StatelessWidget {
  const DeviceBar({required this.devices, required this.dataSource});

  final List<ConnectedDevice> devices;
  final String dataSource;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      color: Colors.white,
      height: 56,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: devices.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final d = devices[i];
          final bool online = d.online;
          final Color accent = online
              ? const Color(0xFF16A34A)
              : const Color(0xFFDC2626);
          final String statusText = online ? 'Connected' : 'Not connected';

          return InkWell(
            onTap: () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('${d.name} • $statusText'))),
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.black.withOpacity(.08)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    d.type == SensorType.ph
                        ? Icons.science
                        : Icons.water_drop_outlined,
                    size: 18,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    d.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: .2,
                    ),
                  ),
                  const SizedBox(width: 10),
                  DataSourcePill(dataSource: dataSource),
                  const SizedBox(width: 10),
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Text(
                    statusText,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../state/device_store.dart';

class PhTile extends StatelessWidget {
  const PhTile();

  Color _statusColor(bool connected) => connected ? Colors.green : Colors.grey;

  @override
  Widget build(BuildContext context) {
    // Prevent OS text scaling from inflating the tile and causing overflow
    final mq = MediaQuery.of(context);

    return MediaQuery(
      data: mq.copyWith(textScaler: const TextScaler.linear(1.0)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 104,
          width: 110,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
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
          child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            // Use Stack so the LIVE badge doesn't consume vertical space
            child: Stack(
              children: [
                // LIVE badge
                Positioned(
                  top: 6,
                  left: 6,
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
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: _statusColor(isLive),
                                shape: BoxShape.circle,
                                boxShadow: isLive
                                    ? [BoxShadow(color: Colors.green.withOpacity(0.6), blurRadius: 6, spreadRadius: 0.5)]
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isLive ? 'LIVE' : 'OFF',
                              style: TextStyle(
                                fontSize: 9.5,
                                letterSpacing: 0.6,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withOpacity(0.95),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Center content that scales down if needed
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96, maxHeight: 78),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: ValueListenableBuilder(
                        valueListenable: DeviceStore.I.device,
                        builder: (_, deviceData, __) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Label row
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.science, color: Colors.white, size: 14),
                                  SizedBox(width: 6),
                                  Text(
                                    'pH',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              // Big number (upper bound font size; FittedBox scales)
                              Text(
                                deviceData.ph.toStringAsFixed(2),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.fade,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                  height: 1.0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              // Temperature
                              Text(
                                '${deviceData.temperature.toStringAsFixed(1)}°C',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.92),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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

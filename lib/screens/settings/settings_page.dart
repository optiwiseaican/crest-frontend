// settings_page.dart (COMPLETE - LIQUID GLASS UI)
import 'dart:ui'; // Required for ImageFilter
import 'package:flutter/material.dart';

import '../../models/device_data.dart';
import '../../state/device_store.dart';

// --- VISUAL CONSTANTS ---
const Color kLiquidPrimary = Color(0xFF2563EB);
const Color kTextDark = Color(0xFF1E293B);
const Color kTextLight = Color(0xFF64748B);

// --- REUSABLE GLASS COMPONENTS ---

class MeshGradientBackground extends StatelessWidget {
  const MeshGradientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
      ),
      child: Stack(
        children: [
          _buildOrb(top: -100, left: -100, color: Colors.blue.shade200, size: 600, opacity: 0.15),
          _buildOrb(bottom: -100, right: -100, color: Colors.purple.shade200, size: 700, opacity: 0.15),
          _buildOrb(top: MediaQuery.of(context).size.height * 0.4, left: MediaQuery.of(context).size.width * 0.3, color: Colors.cyan.shade100, size: 400, opacity: 0.2),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
            child: Container(color: Colors.white.withOpacity(0.4)),
          ),
        ],
      ),
    );
  }

  Widget _buildOrb({double? top, double? bottom, double? left, double? right, required Color color, required double size, required double opacity}) {
    return Positioned(
      top: top, bottom: bottom, left: left, right: right,
      child: Container(
        width: size, height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(opacity), Colors.transparent],
            radius: 0.6,
          ),
        ),
      ),
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double surfaceOpacity;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(24),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 24,
    this.surfaceOpacity = 0.65,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
            spreadRadius: -2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(surfaceOpacity),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: Colors.white.withOpacity(0.6),
                width: 1.0,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class SettingsScreenWrapper extends StatelessWidget {
  const SettingsScreenWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    // This wrapper allows the SettingsPage to be used directly or within your navigation system
    // assuming DeviceData is available via DeviceStore.
    // If you need to pass it explicitly, modify the constructor.
    return ValueListenableBuilder<DeviceData>(
      valueListenable: DeviceStore.I.device,
      builder: (_, deviceData, __) {
        return SettingsPage(deviceData: deviceData);
      },
    );
  }
}

class SettingsPage extends StatefulWidget {
  final DeviceData deviceData;
  const SettingsPage({super.key, required this.deviceData});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) {
    final deviceData = widget.deviceData;

    // Status Logic
    final bool isOnline = deviceData.sensorsConnected.ph;
    final String statusText = isOnline ? 'Sensor Online' : 'Sensor Offline';
    final String statusSubtext = isOnline ? 'Receiving data from ADS1115' : 'Check hardware connection';
    final Color statusColor = isOnline ? Colors.green : Colors.red;
    final IconData statusIcon = isOnline ? Icons.sensors_rounded : Icons.sensors_off_rounded;

    // Battery Logic
    final double batVal = double.tryParse(deviceData.bat) ?? 0.0;
    final Color batColor = batVal > 3.5 ? Colors.green : (batVal > 3.2 ? Colors.orange : Colors.red);

    return Scaffold(
      body: Stack(
        children: [
          // 1. Background
          const Positioned.fill(child: MeshGradientBackground()),

          // 2. Main Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // --- Header ---
                  const Text('Device Settings', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.5)),
                  const SizedBox(height: 4),
                  const Text('Hardware status and information', style: TextStyle(fontSize: 14, color: kTextLight, fontWeight: FontWeight.w500)),

                  const SizedBox(height: 24),

                  // --- Card 1: Connection Status (Fixed Height) ---
                  GlassContainer(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        // Icon Circle
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.1),
                            shape: BoxShape.circle,
                            border: Border.all(color: statusColor.withOpacity(0.2)),
                          ),
                          child: Icon(statusIcon, color: statusColor, size: 24),
                        ),
                        const SizedBox(width: 16),
                        // Text Info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(statusText, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kTextDark)),
                              const SizedBox(height: 2),
                              Text(statusSubtext, style: const TextStyle(fontSize: 12, color: kTextLight)),
                            ],
                          ),
                        ),
                        // Status Pill
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: statusColor.withOpacity(0.2)),
                          ),
                          child: Row(
                            children: [
                              Container(width: 6, height: 6, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
                              const SizedBox(width: 6),
                              Text(isOnline ? 'ACTIVE' : 'ERROR', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // --- Card 2: Detailed Info (Expanded) ---
                  Expanded(
                    child: GlassContainer(
                      width: double.infinity,
                      padding: const EdgeInsets.all(0), // Padding inside scroll view
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Card Header
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Row(
                              children: [
                                const Icon(Icons.memory_rounded, color: kLiquidPrimary, size: 20),
                                const SizedBox(width: 8),
                                const Text('System Information', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kTextDark)),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: kTextLight.withOpacity(0.2)),

                          // List Items
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.all(20),
                              children: [
                                _buildInfoRow('Device ID', deviceData.device, Icons.fingerprint_rounded, Colors.blueGrey),
                                _buildDivider(),
                                _buildInfoRow('System Status', deviceData.status, Icons.hub_rounded, deviceData.calibrationActive ? Colors.orange : Colors.green),
                                _buildDivider(),
                                _buildInfoRow('Battery Level', '${deviceData.bat}V', Icons.battery_charging_full_rounded, batColor),
                                _buildDivider(),
                                _buildInfoRow('Temperature', '${deviceData.temp}°C', Icons.thermostat_rounded, Colors.orangeAccent),
                                _buildDivider(),
                                _buildInfoRow('Firmware', 'v2.4.1 (Stable)', Icons.system_update_rounded, Colors.purple),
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
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Icon Box
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 16),

          // Label
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: kTextLight, fontWeight: FontWeight.w500),
            ),
          ),

          // Value
          Text(
            value,
            style: const TextStyle(fontSize: 14, color: kTextDark, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Divider(height: 24, color: kTextLight.withOpacity(0.1));
  }
}
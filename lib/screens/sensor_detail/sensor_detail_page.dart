// /* -------------------- Sensor Detail Page (Compact Top Bar) -------------------- */
//
// import 'dart:async';
//
// import 'package:crest_ui/config/constants.dart';
// import 'package:crest_ui/screens/sensor_detail/tabs/calibrate_tab.dart';
// import 'package:crest_ui/screens/sensor_detail/tabs/graph_tab.dart';
// import 'package:crest_ui/screens/sensor_detail/tabs/log_tab.dart';
// import 'package:crest_ui/screens/sensor_detail/tabs/ph_tab.dart';
// import 'package:flutter/material.dart';
//
// import '../../models/device_data.dart';
// import '../../services/websocket_service.dart';
// import '../../utils/sensor_type.dart';
//
// class SensorDetailPage extends StatefulWidget {
//   final SensorType sensorType;
//   final DeviceData deviceData;
//
//   const SensorDetailPage({
//     super.key,
//     required this.sensorType,
//     required this.deviceData,
//   });
//
//   @override
//   State<SensorDetailPage> createState() => _SensorDetailPageState();
// }
//
// class _SensorDetailPageState extends State<SensorDetailPage> {
//   int _currentTab = 0;
//   late final WSService _ws;
//   StreamSubscription<Map<String, dynamic>>? _sub;
//   late DeviceData deviceData;
//
//   @override
//   void initState() {
//     super.initState();
//     deviceData = widget.deviceData;
//
//     _ws = WSService(AppConstants.wsUrl)..connect();
//     _sub = _ws.stream.listen((data) {
//       if (!mounted) return;
//       setState(() {
//         Map<SensorType, bool> sensorsMap = {
//           SensorType.ph: false,
//           SensorType.ec: false,
//         };
//         if (data['sensors_connected'] != null) {
//           final sc = data['sensors_connected'];
//           sensorsMap = {
//             SensorType.ph: sc['ph'] ?? false,
//             SensorType.ec: sc['ec'] ?? false,
//           };
//         }
//
//         deviceData = deviceData.copyWith(
//           ph: _parseDouble(data['pH']) ?? deviceData.ph,
//           temperature: _parseDouble(data['temp']) ?? deviceData.temperature,
//           voltage: _parseDouble(data['adc']?['volt']) ?? deviceData.voltage,
//           voltageMv: _parseDouble(data['voltage_mv']) ?? deviceData.voltageMv,
//           battery: _parseDouble(data['bat']) ?? deviceData.battery,
//           slope: _parseDouble(data['slope_total']) ?? deviceData.slope,
//           isConnected: true,
//           calibrationActive: data['calibration_active'] ?? false,
//           status: data['status']?.toString() ?? deviceData.status,
//           calibrationStep: data['calibration_step'] != null
//               ? _parseCalibrationStep(data['calibration_step'])
//               : null,
//           expectedBufferPh: _parseDouble(data['expected_buffer_ph']),
//           sensorsConnected: sensorsMap,
//           dataSource: data['data_source']?.toString() ?? deviceData.dataSource,
//         );
//       });
//     });
//   }
//
//   double? _parseDouble(dynamic value) {
//     if (value == null) return null;
//     if (value is num) return value.toDouble();
//     if (value is String) {
//       if (value == 'CAL' ||
//           value == '---' ||
//           value.toLowerCase() == 'calibrating') {
//         return null;
//       }
//       return double.tryParse(value);
//     }
//     return null;
//   }
//
//   int? _parseCalibrationStep(dynamic value) {
//     if (value == null) return null;
//     if (value is int) return value;
//     if (value is String) {
//       final parts = value.split('/');
//       if (parts.isNotEmpty) return int.tryParse(parts[0]);
//     }
//     return null;
//   }
//
//   @override
//   void dispose() {
//     _sub?.cancel();
//     _ws.dispose();
//     super.dispose();
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final double topInset = MediaQuery.of(context).padding.top;
//
//     return Scaffold(
//       body: Column(
//         children: [
//           // -------- Compact Top Status Bar --------
//           Container(
//             height: topInset + 44, // fixed compact height (status bar + 44)
//             padding: EdgeInsets.only(top: topInset),
//             decoration: BoxDecoration(
//               gradient: LinearGradient(
//                 colors: [Colors.red.shade500, Colors.red.shade600],
//               ),
//             ),
//             child: Row(
//               children: [
//                 // Compact back button
//                 Padding(
//                   padding: const EdgeInsets.symmetric(horizontal: 6.0),
//                   child: IconButton(
//                     icon: const Icon(
//                       Icons.arrow_back,
//                       color: Colors.white,
//                       size: 20,
//                     ),
//                     padding: EdgeInsets.zero,
//                     constraints: const BoxConstraints.tightFor(
//                       width: 36,
//                       height: 36,
//                     ),
//                     onPressed: () => Navigator.pop(context),
//                   ),
//                 ),
//
//                 // Socket status
//                 const SizedBox(width: 2),
//                 Text(
//                   deviceData.isConnected ? "Connected" : "Disconnected",
//                   style: const TextStyle(
//                     color: Colors.white,
//                     fontWeight: FontWeight.w600,
//                     fontSize: 12.5,
//                   ),
//                 ),
//
//                 // Compact Connect button
//                 const SizedBox(width: 8),
//                 if (!deviceData.isConnected)
//                   TextButton(
//                     onPressed: () => _ws.connect(),
//                     style: TextButton.styleFrom(
//                       foregroundColor: Colors.white,
//                       padding: const EdgeInsets.symmetric(
//                         horizontal: 10,
//                         vertical: 6,
//                       ),
//                       minimumSize: Size.zero,
//                       tapTargetSize: MaterialTapTargetSize.shrinkWrap,
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(6),
//                         side: BorderSide(color: Colors.white.withOpacity(0.6)),
//                       ),
//                     ),
//                     child: const Text(
//                       'Connect',
//                       style: TextStyle(fontSize: 12),
//                     ),
//                   ),
//                 const SizedBox(width: 10),
//
//                 Flexible(
//                   child: Text(
//                     'Device ID: ${deviceData.deviceId}',
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: const TextStyle(color: Colors.white, fontSize: 12),
//                   ),
//                 ),
//
//                 // Calibrating pill (compact)
//                 if (deviceData.calibrationActive)
//                   Container(
//                     padding: const EdgeInsets.symmetric(
//                       horizontal: 8,
//                       vertical: 4,
//                     ),
//                     decoration: BoxDecoration(
//                       color: Colors.orange,
//                       borderRadius: BorderRadius.circular(10),
//                     ),
//                     child: Text(
//                       deviceData.calibrationStep != null
//                           ? 'CAL ${deviceData.calibrationStep}/5'
//                           : 'CALIBRATING',
//                       style: const TextStyle(
//                         color: Colors.white,
//                         fontWeight: FontWeight.bold,
//                         fontSize: 11,
//                       ),
//                     ),
//                   ),
//                 const SizedBox(width: 8),
//
//                 // WiFi icon (compact)
//                 Padding(
//                   padding: const EdgeInsets.only(right: 8.0),
//                   child: Icon(
//                     deviceData.isConnected ? Icons.wifi : Icons.wifi_off,
//                     color: Colors.white,
//                     size: 18,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//
//           // -------- Tab Bar (unchanged; still fairly compact) --------
//           Container(
//             color: Colors.white,
//             child: Row(
//               children: [
//                 _buildTab(0, 'pH'),
//                 _buildTab(1, 'Calibrate'),
//                 _buildTab(2, 'Log'),
//                 _buildTab(3, 'Graph'),
//               ],
//             ),
//           ),
//
//           // -------- Tab Content --------
//           Expanded(
//             child: IndexedStack(
//               index: _currentTab,
//               children: [
//                 PhTab(data: deviceData),
//                 CalibrateTab(data: deviceData),
//                 LogTab(),
//                 GraphTab(data: deviceData),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildTab(int index, String label) {
//     final isActive = _currentTab == index;
//     return Expanded(
//       child: GestureDetector(
//         onTap: () => setState(() => _currentTab = index),
//         child: Container(
//           padding: const EdgeInsets.symmetric(vertical: 10), // slightly smaller
//           decoration: BoxDecoration(
//             color: isActive ? const Color(0xFF4A148C) : Colors.white,
//             borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
//           ),
//           child: Text(
//             label,
//             textAlign: TextAlign.center,
//             style: TextStyle(
//               color: isActive ? Colors.white : Colors.grey.shade700,
//               fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
//               fontSize: 14, // a bit smaller
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }

// import 'dart:async';
// import 'package:crest_ui/screens/sensor_detail/tabs/new_calib_tab.dart';
// import 'package:flutter/material.dart';
// import '../../models/device_data.dart';
// import '../../utils/sensor_type.dart';
// import '../../services/api_service.dart';
//
// // Import your tabs
// import 'tabs/calibrate_tab.dart';
// import 'tabs/data_log.dart';
// import 'tabs/graph_tab.dart';
// import 'tabs/new_measurement_tab.dart';
// import 'tabs/settings_tab.dart';
//
// class SensorDetailWithTabs extends StatefulWidget {
//   final SensorType sensorType;
//   final DeviceData deviceData;
//   final VoidCallback onBack;
//
//   const SensorDetailWithTabs({
//     Key? key,
//     required this.sensorType,
//     required this.deviceData,
//     required this.onBack,
//   }) : super(key: key);
//
//   @override
//   State<SensorDetailWithTabs> createState() => _SensorDetailWithTabsState();
// }
//
// class _SensorDetailWithTabsState extends State<SensorDetailWithTabs>
//     with SingleTickerProviderStateMixin {
//   late TabController _tabController;
//
//   // LIFTED STATE: This ID is shared across the header and all tabs
//   String _currentDeviceId = "Loading...";
//
//   @override
//   void initState() {
//     super.initState();
//     _tabController = TabController(length: 5, vsync: this);
//     _initializeDeviceId();
//   }
//
//   /// Initial fetch of the Device ID
//   Future<void> _initializeDeviceId() async {
//     try {
//       final id = await ApiService.getDeviceId();
//       if (mounted) {
//         setState(() => _currentDeviceId = id);
//       }
//     } catch (e) {
//       if (mounted) {
//         setState(() => _currentDeviceId = "EPT2006"); // Fallback
//       }
//     }
//   }
//
//   /// Callback function to be passed to SettingsTab
//   void _updateGlobalDeviceId(String newId) {
//     setState(() {
//       _currentDeviceId = newId;
//     });
//   }
//
//   @override
//   void dispose() {
//     _tabController.dispose();
//     super.dispose();
//   }
//
//   String get _sensorName {
//     switch (widget.sensorType) {
//       case SensorType.ph: return 'pH Sensor';
//       case SensorType.ec: return 'EC Sensor';
//       case SensorType.dox: return 'DO Sensor';
//     }
//   }
//
//   String get _sensorSubtitle {
//     switch (widget.sensorType) {
//       case SensorType.ph: return 'Electrode PH-701';
//       case SensorType.ec: return 'Conductivity EC-301';
//       case SensorType.dox: return 'Dissolved Oxygen DO-501';
//     }
//   }
//
//   bool get _isConnected {
//     switch (widget.sensorType) {
//       case SensorType.ph: return widget.deviceData.sensorsConnected.ph;
//       case SensorType.ec: return widget.deviceData.sensorsConnected.ec;
//       case SensorType.dox: return widget.deviceData.sensorsConnected.doSensor;
//     }
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Column(
//       children: [
//         // --- TOP HEADER AREA ---
//         Container(
//           color: Colors.white,
//           padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
//           child: Row(
//             children: [
//               IconButton(
//                 icon: const Icon(Icons.arrow_back),
//                 onPressed: widget.onBack,
//                 iconSize: 18,
//                 padding: const EdgeInsets.all(0),
//                 constraints: const BoxConstraints(),
//               ),
//               const SizedBox(width: 8),
//               Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Row(
//                     children: [
//                       Text(
//                         _sensorName,
//                         style: const TextStyle(
//                           fontSize: 13,
//                           fontWeight: FontWeight.bold,
//                           color: Color(0xFF1F2937),
//                         ),
//                       ),
//                       const SizedBox(width: 8),
//                       // DISPLAYING DEVICE ID IN HEADER
//                       Container(
//                         padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
//                         decoration: BoxDecoration(
//                           color: Colors.blue.shade50,
//                           borderRadius: BorderRadius.circular(4),
//                         ),
//                         child: Text(
//                           _currentDeviceId,
//                           style: TextStyle(
//                             fontSize: 10,
//                             fontWeight: FontWeight.w600,
//                             color: Colors.blue.shade700,
//                           ),
//                         ),
//                       ),
//                     ],
//                   ),
//                   const SizedBox(height: 5),
//                   Text(
//                     _sensorSubtitle,
//                     style: TextStyle(
//                       fontSize: 11,
//                       color: Colors.grey.shade600,
//                       height: 1.0,
//                     ),
//                   ),
//                 ],
//               ),
//               const Spacer(),
//               _buildConnectionStatus(),
//             ],
//           ),
//         ),
//
//         // --- TAB BAR ---
//         Container(
//           decoration: BoxDecoration(
//             color: Colors.white,
//             border: Border(bottom: BorderSide(color: Colors.grey.shade200, width: 1)),
//           ),
//           child: TabBar(
//             controller: _tabController,
//             labelColor: const Color(0xFF2563EB),
//             unselectedLabelColor: Colors.grey.shade600,
//             indicatorColor: const Color(0xFF2563EB),
//             labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
//             tabAlignment: TabAlignment.start,
//             isScrollable: true,
//             tabs: const [
//               Tab(height: 32, text: 'Measurement'),
//               Tab(height: 32, text: 'Graph'),
//               Tab(height: 32, text: 'Data Log'),
//               Tab(height: 32, text: 'Calibration'),
//               Tab(height: 32, text: 'Settings'),
//             ],
//           ),
//         ),
//
//         // --- TAB CONTENT ---
//         Expanded(
//           child: TabBarView(
//             controller: _tabController,
//             children: [
//               // Pass _currentDeviceId to any tab that needs to display it
//               MeasurementTab(deviceData: widget.deviceData),
//               GraphTab(data: widget.deviceData),
//               DataLogTab(),
//               CalibrationTab(
//                 sensorType: widget.sensorType,
//                 deviceData: widget.deviceData,
//               ),
//               // Pass the callback to SettingsTab to update the UI
//               SettingsTab(
//                 onDeviceIdUpdated: _updateGlobalDeviceId,
//               ),
//             ],
//           ),
//         ),
//       ],
//     );
//   }
//
//   Widget _buildConnectionStatus() {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
//       decoration: BoxDecoration(
//         color: _isConnected ? Colors.green.shade50 : Colors.red.shade50,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(
//           color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
//         ),
//       ),
//       child: Row(
//         children: [
//           Icon(Icons.circle, size: 6, color: _isConnected ? Colors.green.shade700 : Colors.red.shade700),
//           const SizedBox(width: 4),
//           Text(
//             _isConnected ? 'Connected' : 'Offline',
//             style: TextStyle(
//               color: _isConnected ? Colors.green.shade700 : Colors.red.shade700,
//               fontWeight: FontWeight.w600,
//               fontSize: 10,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
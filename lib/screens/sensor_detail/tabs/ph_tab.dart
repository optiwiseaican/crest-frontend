// // ph_tab.dart
// import 'package:flutter/material.dart';
// import '../../../models/device_data.dart';
// import '../../../widgets/common/data_source_banner.dart';
// import '../../../state/device_store.dart';
//
// import 'package:flutter/material.dart';
// import 'package:intl/intl.dart';
// import '../../../models/device_data.dart';
// import '../../../widgets/common/data_source_banner.dart';
// import '../../../state/device_store.dart';
// import '../../../services/calibration_history_service.dart';
// import '../../../models/calibration_row.dart';
//
// class DS {
//   static const radius = 12.0;
//   static const gap = 12.0;
//   static const cardPad = EdgeInsets.all(14);
//
//   static final grey100 = Colors.grey.shade100;
//   static final grey200 = Colors.grey.shade200;
//   static final grey300 = Colors.grey.shade300;
//   static final grey600 = Colors.grey.shade600;
//   static final grey800 = Colors.grey.shade800;
//
//   static const good = Color(0xFF15B37A);
//   static const warn = Color(0xFFF59E0B);
//   static const bad = Color(0xFFE53935);
//   static const brand = Color(0xFF6236FF);
// }
//
// class PhTab extends StatefulWidget {
//   final DeviceData data;
//   const PhTab({super.key, required this.data});
//
//   @override
//   State<PhTab> createState() => _PhTabState();
// }
//
// class _PhTabState extends State<PhTab> {
//   String _lastCalDateText = "Loading...";
//   bool _isLoadingHistory = true;
//
//   @override
//   void initState() {
//     super.initState();
//     _fetchLastCalibration();
//   }
//
//   // Fetch real data from the database
//   Future<void> _fetchLastCalibration() async {
//     try {
//       final history = await CalibrationHistoryService.getAllCalibrations();
//       if (mounted) {
//         setState(() {
//           if (history.isNotEmpty) {
//             // Get the most recent calibration
//             final lastCal = history.first;
//             final date = DateTime.parse(lastCal.timestamp);
//             _lastCalDateText = DateFormat('MMM dd, yyyy').format(date);
//           } else {
//             _lastCalDateText = "Never";
//           }
//           _isLoadingHistory = false;
//         });
//       }
//     } catch (e) {
//       if (mounted) {
//         setState(() {
//           _lastCalDateText = "Error";
//           _isLoadingHistory = false;
//         });
//       }
//     }
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       color: DS.grey100,
//       padding: const EdgeInsets.all(10),
//       child: Column(
//         children: [
//           DataSourceBanner(
//             dataSource: widget.data.dataSource,
//             isOnline: widget.data.sensorsConnected.ph,
//           ),
//           const SizedBox(height: 10),
//           Expanded(
//             child: Row(
//               crossAxisAlignment: CrossAxisAlignment.stretch,
//               children: [
//                 // Left Column: Reading & Stats
//                 Expanded(
//                   flex: 5,
//                   child: Column(
//                     children: [
//                       _buildMainReadingCard(),
//                       const SizedBox(height: DS.gap),
//                       _buildQuickStatsCard(),
//                       const SizedBox(height: DS.gap),
//                       Expanded(child: _buildDeviceStatusCard()),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(width: 10),
//                 // Right Column: Calibration Summary
//                 Expanded(
//                   flex: 4,
//                   child: _buildCalibrationSummaryCard(),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildMainReadingCard() {
//     return ProCard(
//       child: Row(
//         children: [
//           Container(
//             width: 16,
//             height: 110,
//             decoration: BoxDecoration(
//               borderRadius: BorderRadius.circular(10),
//               gradient: const LinearGradient(
//                 begin: Alignment.topCenter,
//                 end: Alignment.bottomCenter,
//                 colors: [
//                   Color(0xFFFF6B6B),
//                   Color(0xFFFFC15E),
//                   Color(0xFFFFEB6E),
//                   Color(0xFF59D98A),
//                   Color(0xFF58C7F3),
//                   Color(0xFF7D6BFF),
//                   Color(0xFFBF69FF),
//                 ],
//               ),
//             ),
//           ),
//           const SizedBox(width: DS.gap),
//           const SizedBox(width: 110, height: 110, child: PhTile()),
//           const SizedBox(width: DS.gap),
//           Expanded(
//             child: Column(
//               mainAxisAlignment: MainAxisAlignment.center,
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Row(
//                   children: [
//                     Icon(
//                       widget.data.calibrationActive
//                           ? Icons.science_outlined
//                           : Icons.stacked_line_chart,
//                       size: 16,
//                       color: DS.grey800,
//                     ),
//                     const SizedBox(width: 6),
//                     Text(
//                       widget.data.calibrationActive
//                           ? 'Calibration Mode'
//                           : 'Measurement Mode',
//                       style: const TextStyle(
//                         fontSize: 12,
//                         fontWeight: FontWeight.w700,
//                       ),
//                     ),
//                   ],
//                 ),
//                 const SizedBox(height: 8),
//                 if (widget.data.calibrationActive)
//                   Row(
//                     crossAxisAlignment: CrossAxisAlignment.end,
//                     children: [
//                       const Icon(Icons.bolt, color: Colors.blue, size: 18),
//                       const SizedBox(width: 6),
//                       Text(
//                         '${double.tryParse(widget.data.voltageDisplay)?.toStringAsFixed(1) ?? '0.0'} mV',
//                         style: const TextStyle(
//                           fontSize: 22,
//                           fontWeight: FontWeight.w800,
//                           height: 1.0,
//                         ),
//                       ),
//                     ],
//                   )
//                 else
//                   Text(
//                     'Stable reading stream',
//                     style: TextStyle(fontSize: 12, color: DS.grey600),
//                   ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildQuickStatsCard() {
//     return ProCard(
//       dense: true,
//       child: Row(
//         children: [
//           Expanded(
//             child: StatTile(
//               icon: Icons.thermostat,
//               label: 'Temperature',
//               value: '${double.tryParse(widget.data.temp)?.toStringAsFixed(1) ?? '0.0'}°C',
//               color: DS.warn,
//             ),
//           ),
//           const SizedBox(width: 8),
//           Expanded(
//             child: StatTile(
//               icon: Icons.battery_full,
//               label: 'Battery',
//               value: '${widget.data.bat}V',
//               color: _batteryColor(double.tryParse(widget.data.bat) ?? 0.0),
//             ),
//           ),
//           const SizedBox(width: 8),
//           Expanded(
//             child: StatTile(
//               icon: Icons.bolt,
//               label: 'Voltage',
//               value: '${double.tryParse(widget.data.voltageDisplay)?.toStringAsFixed(0) ?? '0'} mV',
//               color: Colors.blue,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildDeviceStatusCard() {
//     return ProCard(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           const SectionHeader(
//             icon: Icons.devices_other,
//             title: 'Device Status',
//           ),
//           const SizedBox(height: 8),
//           Expanded(
//             child: Row(
//               children: [
//                 Expanded(
//                   child: StatusPane(
//                     title: 'Device ID',
//                     value: widget.data.device,
//                     icon: Icons.memory,
//                   ),
//                 ),
//                 const SizedBox(width: 10),
//                 Expanded(
//                   child: StatusPane(
//                     title: 'Connection',
//                     value: widget.data.sensorsConnected.ph ? 'Connected' : 'Disconnected',
//                     icon: widget.data.sensorsConnected.ph ? Icons.wifi : Icons.wifi_off,
//                     tint: widget.data.sensorsConnected.ph
//                         ? const Color(0xFFE9F8EF)
//                         : const Color(0xFFFFEFEE),
//                     iconColor: widget.data.sensorsConnected.ph ? DS.good : DS.bad,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildCalibrationSummaryCard() {
//     return ProCard(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           const SectionHeader(
//             icon: Icons.tune,
//             title: 'Calibration Summary',
//           ),
//           const SizedBox(height: 12),
//
//           // REAL LAST CALIBRATION DATE
//           SummaryRow(
//             icon: Icons.calendar_today_outlined,
//             iconBg: const Color(0xFFF3F4F6),
//             iconColor: DS.grey800,
//             label: 'Last Calibration',
//             value: _lastCalDateText,
//             bold: true,
//           ),
//           const Divider(height: 24),
//
//           SummaryRow(
//             icon: Icons.trending_up,
//             iconBg: const Color(0xFFEFF9F3),
//             iconColor: DS.good,
//             label: 'Slope Efficiency',
//             value: '${widget.data.slopeTotal.toStringAsFixed(1)}%',
//             valueColor: _slopeColor(widget.data.slopeTotal),
//             bold: true,
//           ),
//           const Divider(height: 24),
//
//           SummaryRow(
//             icon: widget.data.calibrationActive ? Icons.science : Icons.verified_outlined,
//             iconBg: widget.data.calibrationActive
//                 ? const Color(0xFFFFF4E6)
//                 : const Color(0xFFEFF9F3),
//             iconColor: widget.data.calibrationActive ? DS.warn : DS.good,
//             label: 'System Status',
//             value: widget.data.calibrationActive ? 'Never' : 'Calibrated',
//             bold: true,
//             valueColor: widget.data.calibrationActive ? DS.warn : DS.good,
//           ),
//
//           const Spacer(),
//
//           // Next Due Hint
//           if (_lastCalDateText != "Never" && _lastCalDateText != "Loading...")
//             Container(
//               padding: const EdgeInsets.all(10),
//               decoration: BoxDecoration(
//                 color: Colors.blue.shade50,
//                 borderRadius: BorderRadius.circular(8),
//               ),
//               child: Row(
//                 children: [
//                   Icon(Icons.info_outline, size: 14, color: Colors.blue.shade700),
//                   const SizedBox(width: 8),
//                   const Expanded(
//                     child: Text(
//                       'Calibration is valid for 30 days.',
//                       style: TextStyle(fontSize: 10, color: Color(0xFF1E40AF)),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//         ],
//       ),
//     );
//   }
//
//   static Color _batteryColor(double b) {
//     if (b > 3.5) return DS.good;
//     if (b > 3.2) return DS.warn;
//     return DS.bad;
//   }
//
//   static Color _slopeColor(double slope) {
//     if (slope >= 95 && slope <= 105) return DS.good;
//     if (slope >= 90 && slope <= 110) return DS.warn;
//     return DS.bad;
//   }
// }
//
// class ProCard extends StatelessWidget {
//   final Widget child;
//   final bool dense;
//   const ProCard({super.key, required this.child, this.dense = false});
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: dense ? const EdgeInsets.all(10) : DS.cardPad,
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(DS.radius),
//         border: Border.all(color: DS.grey200),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.03),
//             blurRadius: 10,
//             offset: const Offset(0, 3),
//           ),
//         ],
//       ),
//       child: child,
//     );
//   }
// }
//
// class SectionHeader extends StatelessWidget {
//   final IconData icon;
//   final String title;
//   const SectionHeader({super.key, required this.icon, required this.title});
//
//   @override
//   Widget build(BuildContext context) {
//     return Row(
//       children: [
//         Icon(icon, size: 16, color: DS.grey800),
//         const SizedBox(width: 6),
//         Text(
//           title,
//           style: const TextStyle(
//             fontSize: 13,
//             fontWeight: FontWeight.w800,
//             letterSpacing: .2,
//           ),
//         ),
//         const Expanded(child: Divider(height: 1, indent: 8)),
//       ],
//     );
//   }
// }
//
// class StatTile extends StatelessWidget {
//   final IconData icon;
//   final String label;
//   final String value;
//   final Color color;
//   const StatTile({
//     super.key,
//     required this.icon,
//     required this.label,
//     required this.value,
//     required this.color,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       height: 64,
//       padding: const EdgeInsets.symmetric(horizontal: 12),
//       decoration: BoxDecoration(
//         color: color.withOpacity(.06),
//         borderRadius: BorderRadius.circular(10),
//         border: Border.all(color: color.withOpacity(.28)),
//       ),
//       child: Row(
//         children: [
//           Container(
//             width: 28,
//             height: 28,
//             decoration: BoxDecoration(
//               color: color.withOpacity(.18),
//               borderRadius: BorderRadius.circular(8),
//             ),
//             child: Icon(icon, size: 16, color: color),
//           ),
//           const SizedBox(width: 10),
//           Expanded(
//             child: Column(
//               mainAxisAlignment: MainAxisAlignment.center,
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(label, style: TextStyle(fontSize: 10, color: DS.grey600)),
//                 const SizedBox(height: 3),
//                 Text(
//                   value,
//                   style: const TextStyle(
//                     fontSize: 13,
//                     fontWeight: FontWeight.w800,
//                   ),
//                   overflow: TextOverflow.ellipsis,
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class StatusPane extends StatelessWidget {
//   final String title;
//   final String value;
//   final IconData icon;
//   final Color? tint;
//   final Color? iconColor;
//
//   const StatusPane({
//     super.key,
//     required this.title,
//     required this.value,
//     required this.icon,
//     this.tint,
//     this.iconColor,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.all(12),
//       decoration: BoxDecoration(
//         color: tint ?? Colors.white,
//         borderRadius: BorderRadius.circular(10),
//         border: Border.all(color: DS.grey200),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Icon(icon, size: 16, color: iconColor ?? DS.grey800),
//               const SizedBox(width: 6),
//               Text(
//                 title,
//                 style: const TextStyle(
//                   fontSize: 12,
//                   fontWeight: FontWeight.w700,
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 8),
//           Expanded(
//             child: Align(
//               alignment: Alignment.topLeft,
//               child: Text(
//                 value,
//                 style: const TextStyle(
//                   fontSize: 13,
//                   fontWeight: FontWeight.w600,
//                 ),
//                 overflow: TextOverflow.fade,
//                 softWrap: false,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class SummaryRow extends StatelessWidget {
//   final IconData icon;
//   final Color iconBg;
//   final Color iconColor;
//   final String label;
//   final String value;
//   final bool bold;
//   final Color? valueColor;
//
//   const SummaryRow({
//     super.key,
//     required this.icon,
//     required this.iconBg,
//     required this.iconColor,
//     required this.label,
//     required this.value,
//     this.bold = false,
//     this.valueColor,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return Row(
//       children: [
//         Container(
//           width: 30,
//           height: 30,
//           decoration: BoxDecoration(
//             color: iconBg,
//             borderRadius: BorderRadius.circular(8),
//           ),
//           child: Icon(icon, color: iconColor, size: 16),
//         ),
//         const SizedBox(width: 10),
//         Expanded(
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Text(label, style: TextStyle(fontSize: 11, color: DS.grey600)),
//               const SizedBox(height: 2),
//               Text(
//                 value,
//                 style: TextStyle(
//                   fontSize: 13,
//                   fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
//                   color: valueColor,
//                 ),
//                 overflow: TextOverflow.ellipsis,
//               ),
//             ],
//           ),
//         ),
//       ],
//     );
//   }
// }
//
// class PhTile extends StatelessWidget {
//   const PhTile({super.key});
//   Color _statusColor(bool connected) => connected ? Colors.green : Colors.grey;
//
//   @override
//   Widget build(BuildContext context) {
//     final mq = MediaQuery.of(context);
//     return MediaQuery(
//       data: mq.copyWith(textScaler: const TextScaler.linear(1.0)),
//       child: ClipRRect(
//         borderRadius: BorderRadius.circular(12),
//         child: Container(
//           decoration: const BoxDecoration(
//             gradient: LinearGradient(
//               begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
//               Color(0xFFFF6B6B), Color(0xFFFFC15E), Color(0xFFFFEB6E),
//               Color(0xFF59D98A), Color(0xFF58C7F3), Color(0xFF7D6BFF), Color(0xFFBF69FF),
//             ],
//             ),
//           ),
//           child: Container(
//             margin: const EdgeInsets.all(2),
//             decoration: BoxDecoration(
//               color: Colors.black.withOpacity(0.18),
//               borderRadius: BorderRadius.circular(10),
//             ),
//             child: Stack(
//               children: [
//                 Positioned(
//                   top: 6, left: 6,
//                   child: ValueListenableBuilder<DeviceData>(
//                     valueListenable: DeviceStore.I.device,
//                     builder: (_, deviceData, __) {
//                       final isLive = deviceData.sensorsConnected.ph;
//                       return Container(
//                         padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
//                         decoration: BoxDecoration(
//                           color: Colors.black.withOpacity(0.35),
//                           borderRadius: BorderRadius.circular(8),
//                           border: Border.all(color: Colors.white.withOpacity(0.18)),
//                         ),
//                         child: Row(
//                           mainAxisSize: MainAxisSize.min,
//                           children: [
//                             Container(
//                               width: 7, height: 7,
//                               decoration: BoxDecoration(
//                                 color: _statusColor(isLive), shape: BoxShape.circle,
//                                 boxShadow: isLive ? [BoxShadow(color: Colors.green.withOpacity(0.6), blurRadius: 6, spreadRadius: .5)] : null,
//                               ),
//                             ),
//                             const SizedBox(width: 5),
//                             Text(
//                               isLive ? 'LIVE' : 'OFF',
//                               style: TextStyle(
//                                 fontSize: 9.5, letterSpacing: .6, fontWeight: FontWeight.w700,
//                                 color: Colors.white.withOpacity(.95),
//                               ),
//                             ),
//                           ],
//                         ),
//                       );
//                     },
//                   ),
//                 ),
//                 Center(
//                   child: ConstrainedBox(
//                     constraints: const BoxConstraints(maxWidth: 96, maxHeight: 78),
//                     child: FittedBox(
//                       fit: BoxFit.scaleDown,
//                       child: ValueListenableBuilder<DeviceData>(
//                         valueListenable: DeviceStore.I.device,
//                         builder: (_, deviceData, __) {
//                           final phValue = double.tryParse(deviceData.pH) ?? 0.0;
//                           final tempValue = double.tryParse(deviceData.temp) ?? 0.0;
//
//                           return Column(
//                             mainAxisSize: MainAxisSize.min,
//                             children: [
//                               Row(
//                                 mainAxisSize: MainAxisSize.min,
//                                 children: const [
//                                   Icon(Icons.science, color: Colors.white, size: 14),
//                                   SizedBox(width: 6),
//                                   Text('pH',
//                                     style: TextStyle(
//                                       color: Colors.white, fontWeight: FontWeight.w700,
//                                       letterSpacing: .3, fontSize: 11.5,
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                               const SizedBox(height: 4),
//                               Text(
//                                 phValue.toStringAsFixed(2),
//                                 maxLines: 1, softWrap: false, overflow: TextOverflow.fade,
//                                 style: const TextStyle(
//                                   color: Colors.white, fontSize: 30,
//                                   fontWeight: FontWeight.w800, height: 1.0,
//                                 ),
//                               ),
//                               const SizedBox(height: 4),
//                               Text(
//                                 '${tempValue.toStringAsFixed(1)}°C',
//                                 maxLines: 1, overflow: TextOverflow.ellipsis,
//                                 style: TextStyle(
//                                   color: Colors.white.withOpacity(.92),
//                                   fontSize: 11, fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ],
//                           );
//                         },
//                       ),
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }
// import 'package:flutter/material.dart';
// import '../../services/api_service.dart';
// import '../../services/auth_service.dart';
// import 'package:intl/intl.dart';
//
// class CalibrationHistoryScreen extends StatefulWidget {
//   const CalibrationHistoryScreen({Key? key}) : super(key: key);
//
//   @override
//   State<CalibrationHistoryScreen> createState() => _CalibrationHistoryScreenState();
// }
//
// class _CalibrationHistoryScreenState extends State<CalibrationHistoryScreen> {
//   List<dynamic> _calibrations = [];
//   bool _isLoading = true;
//   String? _filterDeviceId;
//   Map<String, dynamic>? _currentUser;
//
//   @override
//   void initState() {
//     super.initState();
//     _loadData();
//   }
//
//   Future<void> _loadData() async {
//     setState(() => _isLoading = true);
//
//     final user = await AuthService.getUser();
//     final calibrations = await ApiService.getCalibrationHistory(
//       deviceId: _filterDeviceId,
//     );
//
//     if (mounted) {
//       setState(() {
//         _currentUser = user;
//         _calibrations = calibrations;
//         _isLoading = false;
//       });
//     }
//   }
//
//   Future<void> _deleteCalibration(int calibrationId, String calibrationName) async {
//     final confirm = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('Delete Calibration'),
//         content: Text('Are you sure you want to delete calibration "$calibrationName"?'),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context, false),
//             child: const Text('Cancel'),
//           ),
//           ElevatedButton(
//             onPressed: () => Navigator.pop(context, true),
//             style: ElevatedButton.styleFrom(
//               backgroundColor: Colors.red,
//               foregroundColor: Colors.white,
//             ),
//             child: const Text('Delete'),
//           ),
//         ],
//       ),
//     );
//
//     if (confirm == true) {
//       try {
//         await ApiService.deleteCalibration(calibrationId);
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             const SnackBar(
//               content: Text('Calibration deleted successfully'),
//               backgroundColor: Colors.green,
//             ),
//           );
//           _loadData();
//         }
//       } catch (e) {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             SnackBar(
//               content: Text('Failed to delete: $e'),
//               backgroundColor: Colors.red,
//             ),
//           );
//         }
//       }
//     }
//   }
//
//   void _showCalibrationDetails(Map<String, dynamic> calibration) {
//     showModalBottomSheet(
//       context: context,
//       isScrollControlled: true,
//       shape: const RoundedRectangleBorder(
//         borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
//       ),
//       builder: (context) => DraggableScrollableSheet(
//         initialChildSize: 0.7,
//         minChildSize: 0.5,
//         maxChildSize: 0.95,
//         expand: false,
//         builder: (context, scrollController) => _buildDetailsSheet(
//           calibration,
//           scrollController,
//         ),
//       ),
//     );
//   }
//
//   Widget _buildDetailsSheet(Map<String, dynamic> cal, ScrollController controller) {
//     final points = cal['points'] as List? ?? [];
//
//     return Container(
//       padding: const EdgeInsets.all(24),
//       child: ListView(
//         controller: controller,
//         children: [
//           // Handle
//           Center(
//             child: Container(
//               width: 40,
//               height: 4,
//               margin: const EdgeInsets.only(bottom: 24),
//               decoration: BoxDecoration(
//                 color: Colors.grey.shade300,
//                 borderRadius: BorderRadius.circular(2),
//               ),
//             ),
//           ),
//
//           // Header
//           Row(
//             children: [
//               Container(
//                 padding: const EdgeInsets.all(12),
//                 decoration: BoxDecoration(
//                   color: Colors.blue.shade100,
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//                 child: const Icon(Icons.science, color: Colors.blue, size: 32),
//               ),
//               const SizedBox(width: 16),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       cal['calibration_id'] ?? 'Unknown',
//                       style: const TextStyle(
//                         fontSize: 20,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                     Text(
//                       'Device: ${cal['device_id'] ?? 'Unknown'}',
//                       style: TextStyle(color: Colors.grey.shade600),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//           const Divider(height: 32),
//
//           // User Info
//           _buildInfoRow('Performed By', cal['performed_by_name'] ?? cal['performed_by_username'] ?? 'Unknown'),
//           _buildInfoRow('Mode', cal['mode']?.toString().toUpperCase() ?? 'Unknown'),
//           _buildInfoRow('Temperature', '${cal['temperature'] ?? 0}°C'),
//           _buildInfoRow('Slope Average', '${cal['slope_average'] ?? 0}%'),
//           _buildInfoRow('Date', _formatDateTime(cal['timestamp'])),
//           _buildInfoRow('Status', cal['status'] ?? 'Unknown'),
//
//           if (cal['notes'] != null && cal['notes'].toString().isNotEmpty) ...[
//             const SizedBox(height: 16),
//             const Text(
//               'Notes',
//               style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
//             ),
//             const SizedBox(height: 8),
//             Container(
//               padding: const EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 color: Colors.grey.shade100,
//                 borderRadius: BorderRadius.circular(8),
//               ),
//               child: Text(cal['notes']),
//             ),
//           ],
//
//           const SizedBox(height: 24),
//           const Text(
//             'Calibration Points',
//             style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
//           ),
//           const SizedBox(height: 12),
//
//           // Points table
//           Table(
//             border: TableBorder.all(color: Colors.grey.shade300),
//             columnWidths: const {
//               0: FlexColumnWidth(1),
//               1: FlexColumnWidth(2),
//               2: FlexColumnWidth(2),
//             },
//             children: [
//               TableRow(
//                 decoration: BoxDecoration(color: Colors.grey.shade100),
//                 children: const [
//                   Padding(
//                     padding: EdgeInsets.all(8),
//                     child: Text('Step', style: TextStyle(fontWeight: FontWeight.bold)),
//                   ),
//                   Padding(
//                     padding: EdgeInsets.all(8),
//                     child: Text('Buffer', style: TextStyle(fontWeight: FontWeight.bold)),
//                   ),
//                   Padding(
//                     padding: EdgeInsets.all(8),
//                     child: Text('Voltage', style: TextStyle(fontWeight: FontWeight.bold)),
//                   ),
//                 ],
//               ),
//               ...points.map((point) => TableRow(
//                 children: [
//                   Padding(
//                     padding: const EdgeInsets.all(8),
//                     child: Text('${point['step'] ?? ''}'),
//                   ),
//                   Padding(
//                     padding: const EdgeInsets.all(8),
//                     child: Text('${point['buffer_name'] ?? point['buffer_ph']}'),
//                   ),
//                   Padding(
//                     padding: const EdgeInsets.all(8),
//                     child: Text('${point['captured_voltage']?.toStringAsFixed(2) ?? ''} mV'),
//                   ),
//                 ],
//               )),
//             ],
//           ),
//
//           const SizedBox(height: 24),
//
//           // Delete button (Admin only)
//           if (_currentUser != null && AuthService.hasPermission(_currentUser!['role'], 'admin'))
//             ElevatedButton.icon(
//               onPressed: () {
//                 Navigator.pop(context);
//                 _deleteCalibration(cal['id'], cal['calibration_id']);
//               },
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: Colors.red,
//                 foregroundColor: Colors.white,
//                 padding: const EdgeInsets.all(16),
//               ),
//               icon: const Icon(Icons.delete),
//               label: const Text('Delete Calibration'),
//             ),
//         ],
//       ),
//     );
//   }
//
//   Widget _buildInfoRow(String label, String value) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 8),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           SizedBox(
//             width: 140,
//             child: Text(
//               label,
//               style: TextStyle(
//                 color: Colors.grey.shade600,
//                 fontWeight: FontWeight.w500,
//               ),
//             ),
//           ),
//           Expanded(
//             child: Text(
//               value,
//               style: const TextStyle(fontWeight: FontWeight.w600),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   String _formatDateTime(dynamic dateTime) {
//     if (dateTime == null) return 'Unknown';
//     try {
//       final dt = DateTime.parse(dateTime.toString());
//       return DateFormat('MMM dd, yyyy HH:mm').format(dt);
//     } catch (e) {
//       return dateTime.toString();
//     }
//   }
//
//   Color _getRoleColor(String role) {
//     final colorHex = AuthService.getRoleColor(role);
//     return Color(int.parse(colorHex.substring(1), radix: 16) + 0xFF000000);
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('Calibration History'),
//         backgroundColor: Colors.green.shade700,
//         foregroundColor: Colors.white,
//         actions: [
//           IconButton(
//             icon: const Icon(Icons.refresh),
//             onPressed: _loadData,
//           ),
//         ],
//       ),
//       body: _isLoading
//           ? const Center(child: CircularProgressIndicator())
//           : RefreshIndicator(
//         onRefresh: _loadData,
//         child: _calibrations.isEmpty
//             ? const Center(
//           child: Column(
//             mainAxisAlignment: MainAxisAlignment.center,
//             children: [
//               Icon(Icons.history, size: 64, color: Colors.grey),
//               SizedBox(height: 16),
//               Text(
//                 'No calibration history',
//                 style: TextStyle(color: Colors.grey, fontSize: 16),
//               ),
//             ],
//           ),
//         )
//             : ListView.builder(
//           padding: const EdgeInsets.all(16),
//           itemCount: _calibrations.length,
//           itemBuilder: (context, index) {
//             final cal = _calibrations[index];
//             final performedBy = cal['performed_by_name'] ??
//                 cal['performed_by_username'] ??
//                 'Unknown';
//
//             return Card(
//               margin: const EdgeInsets.only(bottom: 12),
//               child: InkWell(
//                 onTap: () => _showCalibrationDetails(cal),
//                 borderRadius: BorderRadius.circular(12),
//                 child: Padding(
//                   padding: const EdgeInsets.all(16),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Row(
//                         children: [
//                           Container(
//                             padding: const EdgeInsets.all(8),
//                             decoration: BoxDecoration(
//                               color: Colors.green.shade100,
//                               borderRadius: BorderRadius.circular(8),
//                             ),
//                             child: Icon(
//                               Icons.science,
//                               color: Colors.green.shade700,
//                             ),
//                           ),
//                           const SizedBox(width: 12),
//                           Expanded(
//                             child: Column(
//                               crossAxisAlignment: CrossAxisAlignment.start,
//                               children: [
//                                 Text(
//                                   cal['calibration_id'] ?? 'Unknown',
//                                   style: const TextStyle(
//                                     fontWeight: FontWeight.bold,
//                                     fontSize: 16,
//                                   ),
//                                 ),
//                                 Text(
//                                   'Device: ${cal['device_id'] ?? 'Unknown'}',
//                                   style: TextStyle(
//                                     color: Colors.grey.shade600,
//                                     fontSize: 13,
//                                   ),
//                                 ),
//                               ],
//                             ),
//                           ),
//                           Container(
//                             padding: const EdgeInsets.symmetric(
//                               horizontal: 12,
//                               vertical: 6,
//                             ),
//                             decoration: BoxDecoration(
//                               color: Colors.blue.shade50,
//                               borderRadius: BorderRadius.circular(16),
//                               border: Border.all(color: Colors.blue.shade200),
//                             ),
//                             child: Text(
//                               '${cal['slope_average']?.toStringAsFixed(1) ?? 0}%',
//                               style: TextStyle(
//                                 color: Colors.blue.shade700,
//                                 fontWeight: FontWeight.bold,
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                       const SizedBox(height: 12),
//                       Row(
//                         children: [
//                           Icon(Icons.person, size: 16, color: Colors.grey.shade600),
//                           const SizedBox(width: 4),
//                           Text(
//                             performedBy,
//                             style: TextStyle(
//                               color: Colors.grey.shade700,
//                               fontSize: 13,
//                             ),
//                           ),
//                           const Spacer(),
//                           Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
//                           const SizedBox(width: 4),
//                           Text(
//                             _formatDateTime(cal['timestamp']),
//                             style: TextStyle(
//                               color: Colors.grey.shade700,
//                               fontSize: 13,
//                             ),
//                           ),
//                         ],
//                       ),
//                       const SizedBox(height: 8),
//                       Row(
//                         children: [
//                           _buildInfoChip(
//                             cal['mode']?.toString().toUpperCase() ?? 'Unknown',
//                             Colors.purple,
//                           ),
//                           const SizedBox(width: 8),
//                           _buildInfoChip(
//                             '${cal['temperature'] ?? 0}°C',
//                             Colors.orange,
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             );
//           },
//         ),
//       ),
//     );
//   }
//
//   Widget _buildInfoChip(String label, Color color) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
//       decoration: BoxDecoration(
//         color: color.withOpacity(0.1),
//         borderRadius: BorderRadius.circular(8),
//         border: Border.all(color: color.withOpacity(0.3)),
//       ),
//       child: Text(
//         label,
//         style: TextStyle(
//           fontSize: 11,
//           fontWeight: FontWeight.w600,
//         ),
//       ),
//     );
//   }
// }
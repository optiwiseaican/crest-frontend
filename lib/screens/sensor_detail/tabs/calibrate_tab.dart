// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:pdf/pdf.dart';
// import 'package:pdf/widgets.dart' as pw;
// import 'package:printing/printing.dart';
// import 'package:intl/intl.dart';
//
// import '../../../models/calibration_row.dart';
// import '../../../models/device_data.dart';
// import '../../../services/api_service.dart';
// import '../../../services/calibration_history_service.dart';
// import '../../../state/device_store.dart';
//
// // ============================================================================
// // Design Tokens
// // ============================================================================
// class DS {
//   static const double radius = 12;
//   static const double gap = 10;
//   static const double pad = 12;
//
//   static final cBorder = Colors.grey.shade200;
//   static final cBg = Colors.grey.shade50;
//   static final cMutedText = Colors.grey.shade600;
//   static final cTitle = Colors.grey.shade900;
//
//   static const brand = Color(0xFF6236FF);
//   static const good = Color(0xFF16A34A);
//   static const warn = Color(0xFFF59E0B);
//   static const bad = Color(0xFFE53935);
// }
//
// // ============================================================================
// // Calibrate Tab
// // ============================================================================
// class CalibrateTab extends StatefulWidget {
//   final DeviceData data;
//
//   const CalibrateTab({super.key, required this.data});
//
//   @override
//   State<CalibrateTab> createState() => _CalibrateTabState();
// }
//
// class _CalibrateTabState extends State<CalibrateTab> {
//   String calibrationMode = '5_point';
//   bool isCalibrating = false;
//   int currentStep = 0;
//   int nextStepToCapture = 0;
//   List<CalibrationRow> rows = [];
//   String statusMessage = 'Ready to start calibration';
//   bool isCapturing = false;
//
//   Timer? _captureTimer;
//   int _captureCountdown = 30;
//   int _captureDelaySeconds = 30;
//   bool _timerRunning = false;
//
//   final List<double> buffers5Point = [4.01, 6.86, 7.00, 9.18, 10.01];
//   final List<String> bufferNames5Point = const [
//     'pH 4.01 (Acidic)',
//     'pH 6.86 (Near Neutral)',
//     'pH 7.00 (Neutral)',
//     'pH 9.18 (Alkaline)',
//     'pH 10.01 (Alkaline)',
//   ];
//
//   @override
//   void initState() {
//     super.initState();
//     _initializeRows();
//     _loadLastCalibration();
//   }
//
//   void _initializeRows() {
//     rows = List.generate(
//       5,
//           (i) => CalibrationRow(index: i, bufferPh: buffers5Point[i]),
//     );
//     nextStepToCapture = 0;
//   }
//
//   Future<void> _loadLastCalibration() async {
//     try {
//       final lastCal = await CalibrationHistoryService.getLastCalibration();
//       if (lastCal != null && lastCal.points.length == 5 && mounted) {
//         setState(() {
//           rows = lastCal.points
//               .map((p) => CalibrationRow(
//             index: p.step,
//             bufferPh: p.bufferPh,
//             capturedVoltage: p.capturedVoltage,
//             dateTime: p.datetime,
//             phAfterCal: p.capturedVoltage,
//           ))
//               .toList()
//             ..sort((a, b) => a.index.compareTo(b.index));
//
//           nextStepToCapture = rows.where((r) => r.isCaptured).length;
//           statusMessage =
//           'Previous calibration loaded • ${lastCal.timestamp.substring(0, 16)}';
//         });
//         _showCalibrationLoadedDialog(lastCal);
//       }
//     } catch (e) {
//       debugPrint('Error loading last calibration: $e');
//     }
//   }
//
//   void _showCalibrationLoadedDialog(CalibrationData data) {
//     showDialog(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('📋 Previous Calibration'),
//         content: Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Text('Mode: ${data.mode == "5_point" ? "5-Point" : "3-Point"}'),
//             Text('Device: ${data.deviceId}'),
//             Text('Date: ${data.timestamp.substring(0, 16)}'),
//             const SizedBox(height: 8),
//             Row(
//               children: [
//                 const Icon(Icons.trending_up, size: 16),
//                 const SizedBox(width: 6),
//                 Text(
//                   'Slope: ${data.slopeAverage.toStringAsFixed(1)}%',
//                   style: TextStyle(
//                     fontWeight: FontWeight.w700,
//                     color: _getSlopeColor(data.slopeAverage),
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),
//         actions: [
//           TextButton(
//               onPressed: () => Navigator.pop(context), child: const Text('OK')),
//           TextButton(
//             onPressed: () {
//               Navigator.pop(context);
//               _viewCalibrationHistory();
//             },
//             child: const Text('View History'),
//           ),
//         ],
//       ),
//     );
//   }
//
//   void _showEditTimerDialog() {
//     final c = TextEditingController(text: _captureDelaySeconds.toString());
//     showDialog(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('⏱️ Auto-Capture Timer'),
//         content: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             const Text('Set countdown before capture (1–300 s)'),
//             const SizedBox(height: 12),
//             TextField(
//               controller: c,
//               keyboardType: TextInputType.number,
//               decoration: const InputDecoration(
//                 labelText: 'Seconds',
//                 border: OutlineInputBorder(),
//                 suffixText: 's',
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           TextButton(
//               onPressed: () => Navigator.pop(context),
//               child: const Text('Cancel')),
//           TextButton(
//             onPressed: () {
//               final v = int.tryParse(c.text);
//               if (v != null && v > 0 && v <= 300) {
//                 setState(() => _captureDelaySeconds = v);
//                 Navigator.pop(context);
//                 ScaffoldMessenger.of(context).showSnackBar(
//                   SnackBar(content: Text('Timer set to $_captureDelaySeconds s')),
//                 );
//               } else {
//                 ScaffoldMessenger.of(context).showSnackBar(
//                   const SnackBar(
//                       content: Text('Please enter a value between 1–300 s')),
//                 );
//               }
//             },
//             child: const Text('Save'),
//           ),
//         ],
//       ),
//     );
//   }
//
//   // ========== PDF PRINTING METHODS ==========
//
//   Future<void> _showPrintDialog() async {
//     final choice = await showDialog<String>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: Row(
//           children: const [
//             Icon(Icons.picture_as_pdf, color: Colors.red),
//             SizedBox(width: 8),
//             Text('Print Calibration PDF'),
//           ],
//         ),
//         content: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             ListTile(
//               leading: const Icon(Icons.check_circle, color: Colors.green),
//               title: const Text('Current Calibration'),
//               subtitle: const Text('Print loaded calibration data'),
//               onTap: () => Navigator.pop(context, 'current'),
//             ),
//             const Divider(),
//             ListTile(
//               leading: const Icon(Icons.date_range, color: Colors.blue),
//               title: const Text('Calibration History'),
//               subtitle: const Text('Select date range'),
//               onTap: () => Navigator.pop(context, 'date_range'),
//             ),
//           ],
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context),
//             child: const Text('Cancel'),
//           ),
//         ],
//       ),
//     );
//
//     if (choice == 'current') {
//       await _printCurrentCalibration();
//     } else if (choice == 'date_range') {
//       await _printCalibrationsByDateRange();
//     }
//   }
//
//   Future<void> _printCurrentCalibration() async {
//     if (rows.where((r) => r.isCaptured).isEmpty) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//           content: Text('No calibration data to print'),
//           backgroundColor: Colors.orange,
//         ),
//       );
//       return;
//     }
//
//     try {
//       // Get last calibration for complete data
//       final lastCal = await CalibrationHistoryService.getLastCalibration();
//
//       if (lastCal == null) {
//         throw Exception('No calibration data available');
//       }
//
//       final pdf = await _generateCalibrationPdf(
//         calibrations: [lastCal],
//         title: 'Current Calibration Report',
//       );
//
//       await Printing.layoutPdf(
//         onLayout: (PdfPageFormat format) async => pdf.save(),
//       );
//     } catch (e) {
//       if (!mounted) return;
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Error generating PDF: $e'),
//           backgroundColor: Colors.red,
//         ),
//       );
//     }
//   }
//
//   Future<void> _printCalibrationsByDateRange() async {
//     DateTimeRange? dateRange = await showDateRangePicker(
//       context: context,
//       firstDate: DateTime(2020),
//       lastDate: DateTime.now(),
//       initialDateRange: DateTimeRange(
//         start: DateTime.now().subtract(const Duration(days: 30)),
//         end: DateTime.now(),
//       ),
//       builder: (context, child) {
//         return Theme(
//           data: Theme.of(context).copyWith(
//             colorScheme: const ColorScheme.light(
//               primary: Color(0xFF6A1B9A),
//               onPrimary: Colors.white,
//               surface: Colors.white,
//               onSurface: Colors.black,
//             ),
//           ),
//           child: child!,
//         );
//       },
//     );
//
//     if (dateRange == null) return;
//
//     // Show loading dialog
//     if (!mounted) return;
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (context) => const Center(
//         child: Card(
//           child: Padding(
//             padding: EdgeInsets.all(20),
//             child: Column(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 CircularProgressIndicator(),
//                 SizedBox(height: 16),
//                 Text('Loading calibrations...'),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//
//     try {
//       // Fetch calibrations from service
//       final allCalibrations =
//       await CalibrationHistoryService.getAllCalibrations();
//
//       // Filter by date range
//       final filteredCalibrations = allCalibrations.where((cal) {
//         try {
//           final calDate = DateTime.parse(cal.timestamp);
//           final calDateOnly =
//           DateTime(calDate.year, calDate.month, calDate.day);
//           final startDateOnly = DateTime(
//               dateRange.start.year, dateRange.start.month, dateRange.start.day);
//           final endDateOnly = DateTime(
//               dateRange.end.year, dateRange.end.month, dateRange.end.day, 23, 59, 59);
//
//           return (calDateOnly.isAtSameMomentAs(startDateOnly) ||
//               calDateOnly.isAfter(startDateOnly)) &&
//               (calDateOnly.isBefore(endDateOnly) ||
//                   calDateOnly.isAtSameMomentAs(endDateOnly));
//         } catch (e) {
//           return false;
//         }
//       }).toList();
//
//       if (!mounted) return;
//       Navigator.pop(context); // Close loading dialog
//
//       if (filteredCalibrations.isEmpty) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//                 'No calibrations found between ${DateFormat('MMM dd, yyyy').format(dateRange.start)} and ${DateFormat('MMM dd, yyyy').format(dateRange.end)}'),
//             backgroundColor: Colors.orange,
//             duration: const Duration(seconds: 3),
//           ),
//         );
//         return;
//       }
//
//       // Show success message
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Found ${filteredCalibrations.length} calibrations'),
//           backgroundColor: Colors.green,
//           duration: const Duration(seconds: 2),
//         ),
//       );
//
//       final dateFormat = DateFormat('MMM dd, yyyy');
//       final pdf = await _generateCalibrationPdf(
//         calibrations: filteredCalibrations,
//         title: 'Calibration History Report',
//         subtitle:
//         '${dateFormat.format(dateRange.start)} - ${dateFormat.format(dateRange.end)}',
//       );
//
//       await Printing.layoutPdf(
//         onLayout: (PdfPageFormat format) async => pdf.save(),
//       );
//     } catch (e) {
//       if (!mounted) return;
//       Navigator.pop(context); // Close loading dialog
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Error: $e'),
//           backgroundColor: Colors.red,
//         ),
//       );
//     }
//   }
//
//   Future<pw.Document> _generateCalibrationPdf({
//     required List<CalibrationData> calibrations,
//     required String title,
//     String? subtitle,
//   }) async {
//     final pdf = pw.Document();
//
//     pdf.addPage(
//       pw.MultiPage(
//         pageFormat: PdfPageFormat.a4,
//         margin: const pw.EdgeInsets.all(32),
//         build: (pw.Context context) {
//           return [
//             // Header
//             pw.Column(
//               crossAxisAlignment: pw.CrossAxisAlignment.start,
//               children: [
//                 pw.Text(
//                   title,
//                   style: pw.TextStyle(
//                     fontSize: 24,
//                     fontWeight: pw.FontWeight.bold,
//                     color: PdfColors.purple900,
//                   ),
//                 ),
//                 if (subtitle != null) ...[
//                   pw.SizedBox(height: 4),
//                   pw.Text(
//                     subtitle,
//                     style: pw.TextStyle(
//                       fontSize: 14,
//                       color: PdfColors.grey700,
//                     ),
//                   ),
//                 ],
//                 pw.SizedBox(height: 4),
//                 pw.Text(
//                   'Generated: ${DateFormat('MMM dd, yyyy - hh:mm a').format(DateTime.now())}',
//                   style: pw.TextStyle(
//                     fontSize: 10,
//                     color: PdfColors.grey600,
//                   ),
//                 ),
//                 pw.SizedBox(height: 4),
//                 pw.Text(
//                   'Total Calibrations: ${calibrations.length}',
//                   style: pw.TextStyle(
//                     fontSize: 10,
//                     fontWeight: pw.FontWeight.bold,
//                     color: PdfColors.grey700,
//                   ),
//                 ),
//                 pw.SizedBox(height: 16),
//                 pw.Divider(thickness: 2, color: PdfColors.purple900),
//                 pw.SizedBox(height: 16),
//               ],
//             ),
//
//             // Calibrations
//             ...calibrations.asMap().entries.map((entry) {
//               final index = entry.key;
//               final cal = entry.value;
//
//               return pw.Column(
//                 crossAxisAlignment: pw.CrossAxisAlignment.start,
//                 children: [
//                   if (index > 0) pw.SizedBox(height: 20),
//
//                   // Calibration Header
//                   pw.Container(
//                     padding: const pw.EdgeInsets.all(10),
//                     decoration: pw.BoxDecoration(
//                       color: PdfColors.purple50,
//                       borderRadius: pw.BorderRadius.circular(8),
//                     ),
//                     child: pw.Row(
//                       mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
//                       children: [
//                         pw.Column(
//                           crossAxisAlignment: pw.CrossAxisAlignment.start,
//                           children: [
//                             pw.Text(
//                               'Calibration ${index + 1}',
//                               style: pw.TextStyle(
//                                 fontSize: 16,
//                                 fontWeight: pw.FontWeight.bold,
//                                 color: PdfColors.purple900,
//                               ),
//                             ),
//                             pw.SizedBox(height: 4),
//                             pw.Text(
//                               'Device: ${cal.deviceId}',
//                               style: pw.TextStyle(
//                                 fontSize: 10,
//                                 color: PdfColors.grey700,
//                               ),
//                             ),
//                             pw.Text(
//                               'Date: ${DateFormat('MMM dd, yyyy - hh:mm a').format(DateTime.parse(cal.timestamp))}',
//                               style: pw.TextStyle(
//                                 fontSize: 10,
//                                 color: PdfColors.grey700,
//                               ),
//                             ),
//                           ],
//                         ),
//                         pw.Column(
//                           crossAxisAlignment: pw.CrossAxisAlignment.end,
//                           children: [
//                             pw.Text(
//                               'Slope: ${cal.slopeAverage.toStringAsFixed(1)}%',
//                               style: pw.TextStyle(
//                                 fontSize: 14,
//                                 fontWeight: pw.FontWeight.bold,
//                                 color: _getPdfSlopeColor(cal.slopeAverage),
//                               ),
//                             ),
//                             pw.SizedBox(height: 4),
//                             pw.Text(
//                               'Temp: ${cal.temperature.toStringAsFixed(1)}°C',
//                               style: pw.TextStyle(
//                                 fontSize: 10,
//                                 color: PdfColors.grey700,
//                               ),
//                             ),
//                             pw.Text(
//                               'Mode: ${cal.mode == "5_point" ? "5-Point" : "3-Point"}',
//                               style: pw.TextStyle(
//                                 fontSize: 10,
//                                 color: PdfColors.grey700,
//                               ),
//                             ),
//                           ],
//                         ),
//                       ],
//                     ),
//                   ),
//
//                   pw.SizedBox(height: 12),
//
//                   // Calibration Points Table
//                   pw.Table(
//                     border:
//                     pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
//                     columnWidths: {
//                       0: const pw.FixedColumnWidth(40),
//                       1: const pw.FixedColumnWidth(60),
//                       2: const pw.FlexColumnWidth(2),
//                       3: const pw.FixedColumnWidth(80),
//                       4: const pw.FixedColumnWidth(80),
//                     },
//                     children: [
//                       // Header row
//                       pw.TableRow(
//                         decoration: pw.BoxDecoration(
//                           color: PdfColors.purple900,
//                         ),
//                         children: [
//                           'Step',
//                           'pH',
//                           'Buffer',
//                           'Voltage (mV)',
//                           'Time'
//                         ].map((header) {
//                           return pw.Padding(
//                             padding: const pw.EdgeInsets.all(6),
//                             child: pw.Text(
//                               header,
//                               style: pw.TextStyle(
//                                 fontSize: 9,
//                                 fontWeight: pw.FontWeight.bold,
//                                 color: PdfColors.white,
//                               ),
//                             ),
//                           );
//                         }).toList(),
//                       ),
//                       // Data rows
//                       ...cal.points.asMap().entries.map((pointEntry) {
//                         final pointIndex = pointEntry.key;
//                         final point = pointEntry.value;
//                         final isEven = pointIndex.isEven;
//
//                         return pw.TableRow(
//                           decoration: pw.BoxDecoration(
//                             color: isEven
//                                 ? PdfColors.grey100
//                                 : PdfColors.white,
//                           ),
//                           children: [
//                             pw.Padding(
//                               padding: const pw.EdgeInsets.all(6),
//                               child: pw.Text(
//                                 '${point.step + 1}',
//                                 style: const pw.TextStyle(fontSize: 8),
//                               ),
//                             ),
//                             pw.Padding(
//                               padding: const pw.EdgeInsets.all(6),
//                               child: pw.Text(
//                                 point.bufferPh.toStringAsFixed(2),
//                                 style: const pw.TextStyle(fontSize: 8),
//                               ),
//                             ),
//                             pw.Padding(
//                               padding: const pw.EdgeInsets.all(6),
//                               child: pw.Text(
//                                 point.bufferName,
//                                 style: const pw.TextStyle(fontSize: 8),
//                                 overflow: pw.TextOverflow.clip,
//                               ),
//                             ),
//                             pw.Padding(
//                               padding: const pw.EdgeInsets.all(6),
//                               child: pw.Text(
//                                 point.capturedVoltage.toStringAsFixed(2),
//                                 style: const pw.TextStyle(fontSize: 8),
//                               ),
//                             ),
//                             pw.Padding(
//                               padding: const pw.EdgeInsets.all(6),
//                               child: pw.Text(
//                                 DateFormat('HH:mm:ss').format(
//                                     DateTime.parse(point.datetime)),
//                                 style: const pw.TextStyle(fontSize: 8),
//                               ),
//                             ),
//                           ],
//                         );
//                       }),
//                     ],
//                   ),
//
//                   if (index < calibrations.length - 1)
//                     pw.Divider(height: 20, color: PdfColors.grey300),
//                 ],
//               );
//             }),
//           ];
//         },
//         footer: (pw.Context context) {
//           return pw.Container(
//             alignment: pw.Alignment.centerRight,
//             margin: const pw.EdgeInsets.only(top: 16),
//             child: pw.Text(
//               'Page ${context.pageNumber} of ${context.pagesCount}',
//               style: pw.TextStyle(
//                 fontSize: 10,
//                 color: PdfColors.grey600,
//               ),
//             ),
//           );
//         },
//       ),
//     );
//
//     return pdf;
//   }
//
//   PdfColor _getPdfSlopeColor(double slope) {
//     if (slope >= 95 && slope <= 105) return PdfColors.green700;
//     if (slope >= 90 && slope <= 110) return PdfColors.orange700;
//     return PdfColors.red700;
//   }
//
//   Future<void> _viewCalibrationHistory() async {
//     try {
//       final history = await CalibrationHistoryService.getAllCalibrations();
//       if (!mounted) return;
//
//       showDialog(
//         context: context,
//         builder: (context) => AlertDialog(
//           title: const Text('📚 Calibration History'),
//           content: SizedBox(
//             width: double.maxFinite,
//             height: 420,
//             child: history.isEmpty
//                 ? const Center(child: Text('No calibration history found.'))
//                 : ListView.builder(
//               itemCount: history.length,
//               itemBuilder: (context, i) {
//                 final cal = history[i];
//                 return Card(
//                   margin: const EdgeInsets.symmetric(vertical: 4),
//                   child: ListTile(
//                     leading: Icon(Icons.science,
//                         color: _getSlopeColor(cal.slopeAverage)),
//                     title: Text(
//                         '${cal.mode == "5_point" ? "5-Point" : "3-Point"} Calibration'),
//                     subtitle: Text(
//                       '${cal.timestamp.substring(0, 16)}\nSlope: ${cal.slopeAverage.toStringAsFixed(1)}%',
//                     ),
//                     isThreeLine: true,
//                     trailing: IconButton(
//                       icon: const Icon(Icons.delete,
//                           color: Colors.red, size: 20),
//                       onPressed: () async {
//                         await CalibrationHistoryService
//                             .deleteCalibration(cal.id);
//                         Navigator.pop(context);
//                         _viewCalibrationHistory();
//                       },
//                     ),
//                     onTap: () => _showCalibrationDetails(cal),
//                   ),
//                 );
//               },
//             ),
//           ),
//           actions: [
//             TextButton(
//                 onPressed: () => Navigator.pop(context),
//                 child: const Text('Close')),
//             TextButton(
//               onPressed: () async {
//                 await CalibrationHistoryService.clearAllHistory();
//                 if (!mounted) return;
//                 Navigator.pop(context);
//                 ScaffoldMessenger.of(context).showSnackBar(
//                   const SnackBar(content: Text('All history cleared')),
//                 );
//               },
//               child:
//               const Text('Clear All', style: TextStyle(color: Colors.red)),
//             ),
//           ],
//         ),
//       );
//     } catch (e) {
//       if (!mounted) return;
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(content: Text('Error loading history: $e')),
//       );
//     }
//   }
//
//   void _showCalibrationDetails(CalibrationData cal) {
//     showDialog(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('Calibration Details'),
//         content: SingleChildScrollView(
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               _kv('Device', cal.deviceId),
//               _kv('Mode', cal.mode),
//               _kv('Timestamp', cal.timestamp),
//               _kv('Temperature', '${cal.temperature.toStringAsFixed(1)} °C'),
//               Row(
//                 children: [
//                   const Text('Slope: ',
//                       style: TextStyle(fontSize: 14)),
//                   Text(
//                     '${cal.slopeAverage.toStringAsFixed(1)}%',
//                     style: TextStyle(
//                       fontSize: 14,
//                       fontWeight: FontWeight.bold,
//                       color: _getSlopeColor(cal.slopeAverage),
//                     ),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 12),
//               const Text('Calibration Points:',
//                   style:
//                   TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
//               const SizedBox(height: 6),
//               ...cal.points.map(
//                     (p) => Padding(
//                   padding: const EdgeInsets.only(left: 6, top: 4),
//                   child: Text(
//                     'Step ${p.step + 1}: ${p.bufferName}\n  → ${p.capturedVoltage.toStringAsFixed(2)} mV at ${p.datetime}',
//                     style: const TextStyle(fontSize: 12),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//         actions: [
//           TextButton(
//               onPressed: () => Navigator.pop(context),
//               child: const Text('Close')),
//         ],
//       ),
//     );
//   }
//
//   @override
//   void didUpdateWidget(CalibrateTab oldWidget) {
//     super.didUpdateWidget(oldWidget);
//     if (isCalibrating && currentStep < rows.length && !isCapturing) {
//       setState(() {
//         rows[currentStep].livePhReading = widget.data.voltageMv;
//       });
//     }
//   }
//
//   @override
//   void dispose() {
//     _stopCaptureTimer();
//     super.dispose();
//   }
//
//   Future<void> _startCalibration() async {
//     setState(() {
//       isCalibrating = true;
//       currentStep = 0;
//       nextStepToCapture = 0;
//       _initializeRows();
//       statusMessage = 'Calibration started. Click "Start Step 1".';
//     });
//
//     try {
//       await ApiService.startCalibration(calibrationMode);
//     } catch (e) {
//       setState(() {
//         statusMessage = 'Error starting calibration: $e';
//         isCalibrating = false;
//       });
//     }
//   }
//
//   void _startStepTimer(int stepIndex) {
//     if (stepIndex != nextStepToCapture) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Please complete Step ${nextStepToCapture + 1} first'),
//           backgroundColor: Colors.orange,
//         ),
//       );
//       return;
//     }
//
//     if (stepIndex >= rows.length || rows[stepIndex].isCaptured) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//             content: Text('Step ${stepIndex + 1} already captured or invalid')),
//       );
//       return;
//     }
//
//     setState(() {
//       currentStep = stepIndex;
//       _timerRunning = true;
//       statusMessage = 'Timer started • ${bufferNames5Point[stepIndex]}';
//     });
//     _startCaptureTimer();
//   }
//
//   Future<void> _captureBuffer() async {
//     if (currentStep >= rows.length) return;
//     if (rows[currentStep].isCaptured) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(content: Text('Step ${currentStep + 1} already captured!')),
//       );
//       return;
//     }
//
//     _stopCaptureTimer();
//     setState(() {
//       isCapturing = true;
//       _timerRunning = false;
//       statusMessage = 'Capturing • ${bufferNames5Point[currentStep]}...';
//     });
//
//     try {
//       final response = await ApiService.captureBuffer(
//         currentStep,
//         rows[currentStep].bufferPh,
//       );
//       if (response['error'] != null) throw Exception(response['error']);
//
//       setState(() {
//         rows[currentStep].capturedVoltage = response['captured_voltage'];
//         rows[currentStep].dateTime =
//             DateTime.now().toString().substring(0, 19);
//         rows[currentStep].phAfterCal = widget.data.voltageMv;
//         rows[currentStep].livePhReading = null;
//         isCapturing = false;
//
//         nextStepToCapture = currentStep + 1;
//       });
//
//       if (currentStep == rows.length - 1) {
//         await Future.delayed(const Duration(milliseconds: 300));
//         await _finalizeCalibration();
//       } else {
//         setState(() {
//           statusMessage =
//           'Step ${currentStep + 1} captured • Start Step ${currentStep + 2}';
//         });
//       }
//     } catch (e) {
//       setState(() {
//         statusMessage = 'Error: $e';
//         isCapturing = false;
//         _timerRunning = false;
//       });
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text('Failed to capture: $e'),
//             backgroundColor: Colors.red,
//             duration: const Duration(seconds: 4),
//           ),
//         );
//       }
//     }
//   }
//
//   Future<void> _finalizeCalibration() async {
//     setState(() => statusMessage = 'Finalizing calibration...');
//     try {
//       final response = await ApiService.finalizeCalibration();
//       if (response['error'] != null) throw Exception(response['error']);
//
//       final slopeAverage = (response['slope_average'] ?? 0).toDouble();
//
//       await CalibrationHistoryService.saveCalibration(
//         deviceId: widget.data.deviceId,
//         mode: calibrationMode,
//         temperature: widget.data.temperature,
//         slopeAverage: slopeAverage,
//         points: rows,
//       );
//
//       setState(() {
//         isCalibrating = false;
//         currentStep = 0;
//         nextStepToCapture = 0;
//         statusMessage =
//         'Calibration complete • Slope ${slopeAverage.toStringAsFixed(1)}%';
//       });
//
//       if (!mounted) return;
//       showDialog(
//         context: context,
//         builder: (context) => AlertDialog(
//           title: const Text('✅ Calibration Complete'),
//           content: Column(
//             mainAxisSize: MainAxisSize.min,
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Row(
//                 children: [
//                   const Icon(Icons.trending_up, size: 16),
//                   const SizedBox(width: 8),
//                   Text(
//                     'Average Slope: ${slopeAverage.toStringAsFixed(1)}%',
//                     style: const TextStyle(
//                         fontSize: 16, fontWeight: FontWeight.w700),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 8),
//               const Text('Coefficients saved successfully.'),
//             ],
//           ),
//           actions: [
//             TextButton(
//                 onPressed: () => Navigator.pop(context),
//                 child: const Text('OK')),
//             TextButton(
//               onPressed: () {
//                 Navigator.pop(context);
//                 _viewCalibrationHistory();
//               },
//               child: const Text('View History'),
//             ),
//           ],
//         ),
//       );
//     } catch (e) {
//       setState(() {
//         statusMessage = 'Error finalizing: $e';
//         isCalibrating = false;
//       });
//
//       if (!mounted) return;
//       showDialog(
//         context: context,
//         builder: (context) => AlertDialog(
//           title: Row(
//             children: [
//               Icon(Icons.warning_amber, color: Colors.orange.shade700),
//               const SizedBox(width: 8),
//               const Text('Finalization Error'),
//             ],
//           ),
//           content: Text('$e'),
//           actions: [
//             TextButton(
//                 onPressed: () => Navigator.pop(context),
//                 child: const Text('OK')),
//             ElevatedButton(
//               onPressed: () {
//                 Navigator.pop(context);
//                 _resetCalibration();
//               },
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: Colors.orange,
//                 foregroundColor: Colors.white,
//               ),
//               child: const Text('Reset & Try Again'),
//             ),
//           ],
//         ),
//       );
//     }
//   }
//
//   void _resetCalibration() {
//     _stopCaptureTimer();
//     setState(() {
//       isCalibrating = false;
//       currentStep = 0;
//       nextStepToCapture = 0;
//       _timerRunning = false;
//       _initializeRows();
//       statusMessage = 'Calibration reset • Ready to start.';
//     });
//   }
//
//   void _startCaptureTimer() {
//     _stopCaptureTimer();
//     _captureCountdown = _captureDelaySeconds;
//     _captureTimer = Timer.periodic(const Duration(seconds: 1), (t) {
//       if (!mounted) {
//         t.cancel();
//         return;
//       }
//       setState(() {
//         _captureCountdown--;
//         if (_captureCountdown <= 0) {
//           t.cancel();
//           _captureBuffer();
//         }
//       });
//     });
//   }
//
//   void _stopCaptureTimer() {
//     _captureTimer?.cancel();
//     _captureTimer = null;
//   }
//
//   Color _getSlopeColor(double slope) {
//     if (slope >= 95 && slope <= 105) return DS.good;
//     if (slope >= 90 && slope <= 110) return DS.warn;
//     return DS.bad;
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       color: DS.cBg,
//       padding: const EdgeInsets.all(10),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           SizedBox(
//             width: 340,
//             child: ListView(
//               padding: EdgeInsets.zero,
//               children: [
//                 const _PhTileCard(),
//                 const SizedBox(height: DS.gap),
//                 ProCard(
//                   child: Column(
//                     children: [
//                       const SectionHeader(icon: Icons.speed, title: 'Readings'),
//                       const SizedBox(height: 8),
//                       if (isCalibrating)
//                         Row(
//                           children: [
//                             const Icon(Icons.bolt, color: Colors.blue, size: 20),
//                             const SizedBox(width: 8),
//                             Text(
//                               '${widget.data.voltageMv.toStringAsFixed(1)} mV',
//                               style: const TextStyle(
//                                   fontSize: 28, fontWeight: FontWeight.w800),
//                             ),
//                           ],
//                         )
//                       else
//                         Row(
//                           children: [
//                             const Icon(Icons.thermostat,
//                                 color: Colors.orange, size: 18),
//                             const SizedBox(width: 8),
//                             Text(
//                               'Temperature ${widget.data.temperature.toStringAsFixed(1)} °C',
//                               style: TextStyle(
//                                   fontSize: 12.5,
//                                   color: DS.cTitle,
//                                   fontWeight: FontWeight.w600),
//                             ),
//                           ],
//                         ),
//                       const SizedBox(height: 10),
//                       if (isCalibrating && currentStep < rows.length) ...[
//                         _chip(
//                           color: Colors.orange,
//                           title: 'Step ${currentStep + 1} / ${rows.length}',
//                           subtitle:
//                           'pH ${rows[currentStep].bufferPh.toStringAsFixed(2)} • ${bufferNames5Point[currentStep]}',
//                         ),
//                         const SizedBox(height: 8),
//                       ],
//                       if (_timerRunning && !isCapturing)
//                         _timerPill(_captureCountdown),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: DS.gap),
//                 ProCard(
//                   dense: true,
//                   child: Row(
//                     children: [
//                       Expanded(
//                         child: _statTile(
//                           icon: Icons.thermostat,
//                           label: 'Temp',
//                           value:
//                           '${widget.data.temperature.toStringAsFixed(0)}°C',
//                           color: DS.warn,
//                         ),
//                       ),
//                       const SizedBox(width: 8),
//                       Expanded(
//                         child: _statTile(
//                           icon: Icons.battery_full,
//                           label: 'Battery',
//                           value: '${widget.data.battery.toStringAsFixed(0)}%',
//                           color: _batteryColor(widget.data.battery),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: DS.gap),
//                 ProCard(
//                   child: Column(
//                     children: [
//                       _statusBanner(isCalibrating, statusMessage),
//                       const SizedBox(height: 10),
//                       Row(
//                         children: [
//                           if (!isCalibrating)
//                             Expanded(
//                               child: ElevatedButton.icon(
//                                 onPressed: _startCalibration,
//                                 icon: const Icon(Icons.play_arrow, size: 16),
//                                 label: const Text('Start'),
//                                 style: ElevatedButton.styleFrom(
//                                   backgroundColor: DS.good,
//                                   foregroundColor: Colors.white,
//                                   padding:
//                                   const EdgeInsets.symmetric(vertical: 10),
//                                 ),
//                               ),
//                             ),
//                           if (!isCalibrating) const SizedBox(width: 8),
//                           Expanded(
//                             child: OutlinedButton.icon(
//                               onPressed: _resetCalibration,
//                               icon: const Icon(Icons.refresh, size: 16),
//                               label: const Text('Reset'),
//                               style: OutlinedButton.styleFrom(
//                                 foregroundColor: DS.bad,
//                                 side: BorderSide(color: DS.bad.withOpacity(.3)),
//                                 padding:
//                                 const EdgeInsets.symmetric(vertical: 10),
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                       const SizedBox(height: 8),
//                       Row(
//                         children: [
//                           _tinyIconButton(
//                             tooltip: 'Edit Timer',
//                             icon: Icons.edit,
//                             color: DS.brand,
//                             onTap: _showEditTimerDialog,
//                           ),
//                           const SizedBox(width: 6),
//                           Text('⏱️ ${_captureDelaySeconds}s',
//                               style: const TextStyle(
//                                   fontWeight: FontWeight.w700,
//                                   color: DS.brand)),
//                           const Spacer(),
//                           _tinyIconButton(
//                             tooltip: 'History',
//                             icon: Icons.history,
//                             color: Colors.purple,
//                             onTap: _viewCalibrationHistory,
//                           ),
//                           const SizedBox(width: 6),
//                           _tinyIconButton(
//                             tooltip: 'Print PDF',
//                             icon: Icons.picture_as_pdf,
//                             color: Colors.red,
//                             onTap: _showPrintDialog,
//                           ),
//                           const SizedBox(width: 6),
//                           const Text('5-Point',
//                               style: TextStyle(
//                                   fontWeight: FontWeight.w700,
//                                   color: Colors.purple)),
//                         ],
//                       ),
//                       const SizedBox(height: 8),
//                       if (isCalibrating)
//                         _progressBar(rows, currentStep, _timerRunning),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: DS.gap),
//               ],
//             ),
//           ),
//           const SizedBox(width: DS.gap),
//           Expanded(
//             child: ProCard(
//               child: Column(
//                 children: [
//                   _tableHeaderBar(isCalibrating: isCalibrating),
//                   Expanded(
//                     child: ListView.builder(
//                       itemCount: rows.length,
//                       itemBuilder: (context, index) {
//                         final row = rows[index];
//                         final isCurrent = index == currentStep && _timerRunning;
//                         final isCaptured = row.isCaptured;
//                         final canStart = isCalibrating &&
//                             index == nextStepToCapture &&
//                             !isCaptured &&
//                             !_timerRunning &&
//                             !isCapturing;
//
//                         return Container(
//                           padding: const EdgeInsets.symmetric(vertical: 10),
//                           decoration: BoxDecoration(
//                             color: isCurrent
//                                 ? Colors.orange.shade50
//                                 : (index.isEven ? Colors.white : DS.cBg),
//                             border: Border(bottom: BorderSide(color: DS.cBorder)),
//                           ),
//                           child: Row(
//                             children: [
//                               _tableCell('${index + 1}', flex: 1),
//                               _tableCell(row.bufferPh.toStringAsFixed(2),
//                                   flex: 1),
//                               _tableCell(
//                                 isCaptured
//                                     ? (row.phAfterCal?.toStringAsFixed(1) ?? '--')
//                                     : (isCurrent && row.livePhReading != null
//                                     ? row.livePhReading!.toStringAsFixed(1)
//                                     : '--'),
//                                 flex: 2,
//                                 isLive: isCurrent && !isCaptured,
//                               ),
//                               _tableCell(bufferNames5Point[index],
//                                   flex: 2, small: true),
//                               _tableCell(
//                                   row.capturedVoltage?.toStringAsFixed(1) ?? '--',
//                                   flex: 2),
//                               _tableCell(
//                                   row.dateTime?.substring(11, 16) ?? '--',
//                                   flex: 2,
//                                   small: true),
//                               _tableAction(
//                                   isCaptured, isCurrent, canStart, index,
//                                   flex: 2),
//                             ],
//                           ),
//                         );
//                       },
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   static Color _batteryColor(double b) {
//     if (b > 50) return DS.good;
//     if (b > 20) return DS.warn;
//     return DS.bad;
//   }
//
//   Widget _statTile({
//     required IconData icon,
//     required String label,
//     required String value,
//     required Color color,
//   }) {
//     return Container(
//       height: 58,
//       padding: const EdgeInsets.symmetric(horizontal: 12),
//       decoration: BoxDecoration(
//         color: color.withOpacity(.06),
//         border: Border.all(color: color.withOpacity(.28)),
//         borderRadius: BorderRadius.circular(10),
//       ),
//       child: Row(
//         children: [
//           Container(
//             width: 26,
//             height: 26,
//             decoration: BoxDecoration(
//               color: color.withOpacity(.18),
//               borderRadius: BorderRadius.circular(8),
//             ),
//             child: Icon(icon, color: color, size: 16),
//           ),
//           const SizedBox(width: 8),
//           Expanded(
//             child: Column(
//               mainAxisAlignment: MainAxisAlignment.center,
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(label,
//                     style: TextStyle(fontSize: 10, color: DS.cMutedText)),
//                 const SizedBox(height: 2),
//                 Text(value,
//                     style: const TextStyle(
//                         fontSize: 13, fontWeight: FontWeight.w800),
//                     overflow: TextOverflow.ellipsis),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _statusBanner(bool active, String msg) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
//       decoration: BoxDecoration(
//         color: active ? Colors.blue.shade50 : Colors.white,
//         border: Border.all(
//             color: active ? Colors.blue.shade200 : DS.cBorder),
//         borderRadius: BorderRadius.circular(8),
//       ),
//       child: Row(
//         children: [
//           Icon(
//               active ? Icons.info_outline : Icons.check_circle_outline,
//               size: 16,
//               color: active ? Colors.blue : DS.cMutedText),
//           const SizedBox(width: 8),
//           Expanded(
//             child: Text(
//               msg,
//               style: TextStyle(
//                   fontSize: 11.5,
//                   fontWeight: FontWeight.w600,
//                   color: active ? Colors.blue.shade900 : DS.cTitle),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _tinyIconButton({
//     required IconData icon,
//     required Color color,
//     required VoidCallback onTap,
//     required String tooltip,
//   }) {
//     return Tooltip(
//       message: tooltip,
//       child: InkWell(
//         borderRadius: BorderRadius.circular(8),
//         onTap: onTap,
//         child: Container(
//           width: 28,
//           height: 28,
//           decoration: BoxDecoration(
//             color: color.withOpacity(0.08),
//             borderRadius: BorderRadius.circular(8),
//             border: Border.all(color: color.withOpacity(0.4)),
//           ),
//           child: Icon(icon, size: 16, color: color),
//         ),
//       ),
//     );
//   }
//
//   Widget _chip(
//       {required Color color, required String title, required String subtitle}) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
//       decoration: BoxDecoration(
//         color: color.withOpacity(0.08),
//         borderRadius: BorderRadius.circular(10),
//         border: Border.all(color: color.withOpacity(0.45)),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(title,
//               style: TextStyle(
//                   fontSize: 11.5, fontWeight: FontWeight.w800, color: color)),
//           const SizedBox(height: 2),
//           Text(subtitle,
//               style: TextStyle(fontSize: 11, color: color.withOpacity(0.9))),
//         ],
//       ),
//     );
//   }
//
//   Widget _timerPill(int seconds) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
//       decoration: BoxDecoration(
//         color: Colors.orange.shade50,
//         border: Border.all(color: Colors.orange),
//         borderRadius: BorderRadius.circular(10),
//       ),
//       child: Row(
//         children: [
//           const Icon(Icons.timer, color: Colors.orange),
//           const SizedBox(width: 8),
//           Text(
//             '$seconds s',
//             style: TextStyle(
//                 color: Colors.orange.shade800,
//                 fontSize: 18,
//                 fontWeight: FontWeight.w800),
//           ),
//           const Spacer(),
//           Text('Auto-capture',
//               style: TextStyle(
//                   color: Colors.orange.shade800, fontWeight: FontWeight.w700)),
//         ],
//       ),
//     );
//   }
//
//   Widget _progressBar(List<CalibrationRow> rows, int current, bool timerRunning) {
//     return Row(
//       children: List.generate(
//         rows.length,
//             (i) => Expanded(
//           child: Container(
//             height: 6,
//             margin: const EdgeInsets.symmetric(horizontal: 2),
//             decoration: BoxDecoration(
//               color: rows[i].isCaptured
//                   ? DS.good
//                   : (i == current && timerRunning ? DS.warn : DS.cBorder),
//               borderRadius: BorderRadius.circular(3),
//             ),
//           ),
//         ),
//       ),
//     );
//   }
//
//   Widget _tableHeaderBar({required bool isCalibrating}) {
//     return Container(
//       height: 38,
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
//         border: Border(bottom: BorderSide(color: DS.cBorder)),
//       ),
//       child: Row(
//         children: [
//           _tableHeader('Step', flex: 1),
//           _tableHeader('pH', flex: 1),
//           _tableHeader(isCalibrating ? 'Live (mV)' : 'Live', flex: 2),
//           _tableHeader('Buffer', flex: 2),
//           _tableHeader('Captured (mV)', flex: 2),
//           _tableHeader('Time', flex: 2),
//           _tableHeader('Action', flex: 2),
//         ],
//       ),
//     );
//   }
//
//   Widget _tableHeader(String text, {int flex = 1}) {
//     return Expanded(
//       flex: flex,
//       child: Padding(
//         padding: const EdgeInsets.symmetric(horizontal: 6),
//         child: Align(
//           alignment: Alignment.centerLeft,
//           child: Text(text,
//               style:
//               const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
//               overflow: TextOverflow.ellipsis),
//         ),
//       ),
//     );
//   }
//
//   Widget _tableCell(String text,
//       {int flex = 1, bool isLive = false, bool small = false}) {
//     return Expanded(
//       flex: flex,
//       child: Row(
//         children: [
//           if (isLive)
//             Container(
//               width: 6,
//               height: 6,
//               margin: const EdgeInsets.only(right: 6),
//               decoration:
//               const BoxDecoration(color: Colors.orange, shape: BoxShape.circle),
//             ),
//           Expanded(
//             child: Text(
//               text,
//               style: TextStyle(
//                 fontSize: small ? 10 : 11.5,
//                 fontWeight: isLive ? FontWeight.w700 : FontWeight.w400,
//                 color: isLive ? Colors.orange.shade800 : DS.cTitle,
//               ),
//               overflow: TextOverflow.ellipsis,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   Widget _tableAction(bool isCaptured, bool isCurrentStep, bool canStart,
//       int stepIndex,
//       {int flex = 1}) {
//     Widget pill(String label, Color color) => Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
//       decoration: BoxDecoration(
//         color: color.withOpacity(0.1),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: color),
//       ),
//       child: Text(label,
//           style: TextStyle(
//               color: color, fontWeight: FontWeight.w700, fontSize: 11)),
//     );
//
//     return Expanded(
//       flex: flex,
//       child: Align(
//         alignment: Alignment.centerLeft,
//         child: isCaptured
//             ? pill('Captured', DS.good)
//             : isCurrentStep
//             ? pill('Timing…', DS.warn)
//             : canStart
//             ? SizedBox(
//           height: 30,
//           child: ElevatedButton(
//             onPressed: () => _startStepTimer(stepIndex),
//             style: ElevatedButton.styleFrom(
//               backgroundColor: DS.brand,
//               foregroundColor: Colors.white,
//               padding: const EdgeInsets.symmetric(
//                   horizontal: 12, vertical: 6),
//               tapTargetSize: MaterialTapTargetSize.shrinkWrap,
//             ),
//             child: Text('Start ${stepIndex + 1}',
//                 style: const TextStyle(fontSize: 11.5)),
//           ),
//         )
//             : pill('--', Colors.grey),
//       ),
//     );
//   }
//
//   Widget _kv(String k, String v) => Padding(
//     padding: const EdgeInsets.only(bottom: 2),
//     child: Row(
//       children: [
//         SizedBox(
//             width: 90,
//             child: Text('$k:', style: const TextStyle(fontSize: 14))),
//         Expanded(child: Text(v, style: const TextStyle(fontSize: 14))),
//       ],
//     ),
//   );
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
//       padding: dense
//           ? const EdgeInsets.all(10)
//           : const EdgeInsets.all(DS.pad),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(DS.radius),
//         border: Border.all(color: DS.cBorder),
//         boxShadow: [
//           BoxShadow(
//               color: Colors.black.withOpacity(0.03),
//               blurRadius: 10,
//               offset: const Offset(0, 3)),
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
//         Icon(icon, size: 16, color: DS.cTitle),
//         const SizedBox(width: 6),
//         Text(title,
//             style: const TextStyle(
//                 fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: .2)),
//         const Expanded(child: Divider(height: 1, indent: 8)),
//       ],
//     );
//   }
// }
//
// class _PhTileCard extends StatelessWidget {
//   const _PhTileCard();
//
//   @override
//   Widget build(BuildContext context) {
//     return ProCard(
//       dense: true,
//       child: Row(
//         children: const [
//           SizedBox(width: 110, height: 104, child: PhTile()),
//           SizedBox(width: 10),
//           Expanded(
//             child: Text(
//               'Calibration Mode shows mV; otherwise the tile shows live pH and temperature.',
//               style: TextStyle(fontSize: 12, color: Colors.black54),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class PhTile extends StatelessWidget {
//   const PhTile({super.key});
//
//   Color _statusColor(bool connected) =>
//       connected ? Colors.green : Colors.grey;
//
//   @override
//   Widget build(BuildContext context) {
//     final mq = MediaQuery.of(context);
//     return MediaQuery(
//       data: mq.copyWith(textScaler: const TextScaler.linear(1.0)),
//       child: ClipRRect(
//         borderRadius: BorderRadius.circular(12),
//         child: Container(
//           height: 104,
//           width: 110,
//           decoration: const BoxDecoration(
//             gradient: LinearGradient(
//               begin: Alignment.topLeft,
//               end: Alignment.bottomRight,
//               colors: [
//                 Color(0xFFFF6B6B),
//                 Color(0xFFFFC15E),
//                 Color(0xFFFFEB6E),
//                 Color(0xFF59D98A),
//                 Color(0xFF58C7F3),
//                 Color(0xFF7D6BFF),
//                 Color(0xFFBF69FF),
//               ],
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
//                   top: 6,
//                   left: 6,
//                   child: ValueListenableBuilder(
//                     valueListenable: DeviceStore.I.device,
//                     builder: (_, deviceData, __) {
//                       final isLive = deviceData.isConnected == true;
//                       return Container(
//                         padding:
//                         const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
//                         decoration: BoxDecoration(
//                           color: Colors.black.withOpacity(0.35),
//                           borderRadius: BorderRadius.circular(8),
//                           border: Border.all(
//                               color: Colors.white.withOpacity(0.18)),
//                         ),
//                         child: Row(
//                           mainAxisSize: MainAxisSize.min,
//                           children: [
//                             Container(
//                               width: 7,
//                               height: 7,
//                               decoration: BoxDecoration(
//                                 color: _statusColor(isLive),
//                                 shape: BoxShape.circle,
//                                 boxShadow: isLive
//                                     ? [
//                                   BoxShadow(
//                                       color: Colors.green
//                                           .withOpacity(0.6),
//                                       blurRadius: 6,
//                                       spreadRadius: 0.5)
//                                 ]
//                                     : null,
//                               ),
//                             ),
//                             const SizedBox(width: 5),
//                             Text(
//                               isLive ? 'LIVE' : 'OFF',
//                               style: TextStyle(
//                                   fontSize: 9.5,
//                                   letterSpacing: 0.6,
//                                   fontWeight: FontWeight.w700,
//                                   color: Colors.white.withOpacity(0.95)),
//                             ),
//                           ],
//                         ),
//                       );
//                     },
//                   ),
//                 ),
//                 Center(
//                   child: ConstrainedBox(
//                     constraints:
//                     const BoxConstraints(maxWidth: 96, maxHeight: 78),
//                     child: FittedBox(
//                       fit: BoxFit.scaleDown,
//                       alignment: Alignment.center,
//                       child: ValueListenableBuilder(
//                         valueListenable: DeviceStore.I.device,
//                         builder: (_, deviceData, __) {
//                           return Column(
//                             mainAxisSize: MainAxisSize.min,
//                             children: [
//                               Row(
//                                 mainAxisSize: MainAxisSize.min,
//                                 children: const [
//                                   Icon(Icons.science,
//                                       color: Colors.white, size: 14),
//                                   SizedBox(width: 6),
//                                   Text('pH',
//                                       style: TextStyle(
//                                           color: Colors.white,
//                                           fontWeight: FontWeight.w700,
//                                           letterSpacing: 0.3,
//                                           fontSize: 11.5)),
//                                 ],
//                               ),
//                               const SizedBox(height: 4),
//                               Text(
//                                 deviceData.ph.toStringAsFixed(2),
//                                 maxLines: 1,
//                                 softWrap: false,
//                                 overflow: TextOverflow.fade,
//                                 style: const TextStyle(
//                                     color: Colors.white,
//                                     fontSize: 30,
//                                     fontWeight: FontWeight.w800,
//                                     height: 1.0),
//                               ),
//                               const SizedBox(height: 4),
//                               Text(
//                                 '${deviceData.temperature.toStringAsFixed(1)}°C',
//                                 maxLines: 1,
//                                 overflow: TextOverflow.ellipsis,
//                                 style: TextStyle(
//                                     color: Colors.white.withOpacity(0.92),
//                                     fontSize: 11,
//                                     fontWeight: FontWeight.w600),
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
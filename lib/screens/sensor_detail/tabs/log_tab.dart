// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:pdf/pdf.dart';
// import 'package:pdf/widgets.dart' as pw;
// import 'package:printing/printing.dart';
// import 'package:intl/intl.dart';
//
// import '../../../models/log_entry.dart';
// import '../../../services/log_service.dart';
// import '../../../state/device_store.dart';
// import '../../../widgets/common/ph_tile.dart';
//
// class LogTab extends StatefulWidget {
//   const LogTab({super.key});
//
//   @override
//   State<LogTab> createState() => _LogTabState();
// }
//
//
// class _LogTabState extends State<LogTab> {
//   Map<String, LogFieldConfig> _fieldConfig = {};
//   final Map<String, TextEditingController> _valueControllers = {};
//   final Map<String, TextEditingController> _labelControllers = {};
//   final TextEditingController _intervalController = TextEditingController(text: '0.1');
//
//   double _logInterval = 0.1;
//   Timer? _autoLogTimer;
//   bool _isAutoLogging = false;
//   bool _logOnStable = false;
//   bool _logOnButton = false;
//   List<LogEntry> _temporaryLogs = [];
//   bool _isLoading = false;
//   final ScrollController _scrollController = ScrollController();
//   final ScrollController _horizontalScrollController = ScrollController();
//
//   @override
//   void initState() {
//     super.initState();
//     _loadConfig();
//     _loadLogs();
//   }
//
//   @override
//   void dispose() {
//     _autoLogTimer?.cancel();
//     for (final c in _valueControllers.values) {
//       c.dispose();
//     }
//     for (final c in _labelControllers.values) {
//       c.dispose();
//     }
//     _intervalController.dispose();
//     _scrollController.dispose();
//     _horizontalScrollController.dispose();
//     super.dispose();
//   }
//
//   Future<void> _loadConfig() async {
//     final config = await LogService.loadFieldConfig();
//     final interval = await LogService.loadLogInterval();
//
//     setState(() {
//       _fieldConfig = config;
//       _logInterval = interval;
//       _intervalController.text = interval.toString();
//     });
//
//     _fieldConfig.forEach((key, cfg) {
//       _valueControllers[key] = TextEditingController(text: cfg.value);
//       _labelControllers[key] = TextEditingController(text: cfg.label);
//     });
//   }
//
//   Future<void> _saveConfig() async {
//     _fieldConfig.forEach((key, _) {
//       _fieldConfig[key] = LogFieldConfig(
//         label: _labelControllers[key]?.text ?? '',
//         value: _valueControllers[key]?.text ?? '',
//       );
//     });
//     await LogService.saveFieldConfig(_fieldConfig);
//   }
//
//   Future<void> _loadLogs() async {
//     setState(() => _isLoading = true);
//     try {
//       final logs = await LogService.getTemporaryLogs();
//       if (!mounted) return;
//       setState(() {
//         _temporaryLogs = logs;
//         _isLoading = false;
//       });
//     } catch (e) {
//       if (!mounted) return;
//       setState(() => _isLoading = false);
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Error loading logs: $e'),
//           backgroundColor: Colors.red,
//         ),
//       );
//     }
//   }
//
//   Future<void> _logSingleEntry() async {
//     await _saveConfig();
//     final deviceData = DeviceStore.I.device.value;
//
//     try {
//       final log = await LogService.createLog(
//         ph: deviceData.ph,
//         temperature: deviceData.temperature,
//         field1: _valueControllers['field1']?.text ?? '',
//         field2: _valueControllers['field2']?.text ?? '',
//         field3: _valueControllers['field3']?.text ?? '',
//         customField1: _valueControllers['customField1']?.text ?? '',
//         customField2: _valueControllers['customField2']?.text ?? '',
//         mode: ""
//       );
//
//       if (!mounted) return;
//       setState(() => _temporaryLogs.insert(0, log));
//       if (_scrollController.hasClients) {
//         _scrollController.animateTo(
//           0,
//           duration: const Duration(milliseconds: 300),
//           curve: Curves.easeOut,
//         );
//       }
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//           content: Text('Log entry created'),
//           backgroundColor: Colors.green,
//           duration: Duration(seconds: 1),
//         ),
//       );
//     } catch (e) {
//       if (!mounted) return;
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
//       );
//     }
//   }
//
//   void _startAutoLogging() {
//     if (_isAutoLogging) return;
//     final interval = double.tryParse(_intervalController.text) ?? 0.1;
//     if (interval <= 0) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//           content: Text('Invalid interval'),
//           backgroundColor: Colors.red,
//         ),
//       );
//       return;
//     }
//
//     setState(() {
//       _isAutoLogging = true;
//       _logInterval = interval;
//     });
//     LogService.saveLogInterval(interval);
//     _autoLogTimer = Timer.periodic(
//       Duration(milliseconds: (interval * 1000).toInt()),
//           (_) => _logSingleEntry(),
//     );
//   }
//
//   void _stopAutoLogging() {
//     _autoLogTimer?.cancel();
//     _autoLogTimer = null;
//     setState(() => _isAutoLogging = false);
//   }
//
//   Future<void> _clearLogs() async {
//     final confirm = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('Clear Logs'),
//         content: const Text('Clear all temporary logs?'),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context, false),
//             child: const Text('Cancel'),
//           ),
//           ElevatedButton(
//             onPressed: () => Navigator.pop(context, true),
//             style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
//             child: const Text('Clear'),
//           ),
//         ],
//       ),
//     );
//
//     if (confirm == true) {
//       try {
//         await LogService.clearTemporaryLogs();
//         setState(() => _temporaryLogs.clear());
//         if (!mounted) return;
//         ScaffoldMessenger.of(context).showSnackBar(
//           const SnackBar(
//             content: Text('Logs cleared'),
//             backgroundColor: Colors.green,
//           ),
//         );
//       } catch (e) {
//         if (!mounted) return;
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
//         );
//       }
//     }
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
//             Text('Print PDF Options'),
//           ],
//         ),
//         content: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             ListTile(
//               leading: const Icon(Icons.receipt_long, color: Colors.green),
//               title: const Text('Print Current Logs'),
//               subtitle: Text('${_temporaryLogs.length} log entries'),
//               onTap: () => Navigator.pop(context, 'current'),
//             ),
//             const Divider(),
//             ListTile(
//               leading: const Icon(Icons.date_range, color: Colors.blue),
//               title: const Text('Print by Date Range'),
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
//       await _printCurrentLogs();
//     } else if (choice == 'date_range') {
//       await _printLogsByDateRange();
//     }
//   }
//
//   Future<void> _printCurrentLogs() async {
//     if (_temporaryLogs.isEmpty) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//           content: Text('No logs to print'),
//           backgroundColor: Colors.orange,
//         ),
//       );
//       return;
//     }
//
//     try {
//       final pdf = await _generatePdf(
//         logs: _temporaryLogs,
//         title: 'Current Logs Report',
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
//   Future<void> _printLogsByDateRange() async {
//     DateTimeRange? dateRange = await showDateRangePicker(
//       context: context,
//       firstDate: DateTime(2020),
//       lastDate: DateTime.now(),
//       initialDateRange: DateTimeRange(
//         start: DateTime.now().subtract(const Duration(days: 7)),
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
//                 Text('Loading logs...'),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//
//     try {
//       // Fetch logs from service
//       final logs = await LogService.getLogsByDateRange(
//         dateRange.start,
//         dateRange.end,
//       );
//
//       if (!mounted) return;
//       Navigator.pop(context); // Close loading dialog
//
//       if (logs.isEmpty) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text('No logs found between ${DateFormat('MMM dd, yyyy').format(dateRange.start)} and ${DateFormat('MMM dd, yyyy').format(dateRange.end)}'),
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
//           content: Text('Found ${logs.length} log entries'),
//           backgroundColor: Colors.green,
//           duration: const Duration(seconds: 2),
//         ),
//       );
//
//       final dateFormat = DateFormat('MMM dd, yyyy');
//       final pdf = await _generatePdf(
//         logs: logs,
//         title: 'Logs Report',
//         subtitle: '${dateFormat.format(dateRange.start)} - ${dateFormat.format(dateRange.end)}',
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
//   Future<pw.Document> _generatePdf({
//     required List<LogEntry> logs,
//     required String title,
//     String? subtitle,
//   }) async {
//     final pdf = pw.Document();
//
//     // Define table headers
//     final headers = [
//       'S.No.',
//       'Date',
//       'Time',
//       'pH',
//       'Temp',
//       _fieldConfig['field1']?.label ?? 'Product',
//       _fieldConfig['field2']?.label ?? 'Batch No',
//       _fieldConfig['field3']?.label ?? 'Batch No',
//       _fieldConfig['customField1']?.label ?? 'Field 1',
//       _fieldConfig['customField2']?.label ?? 'Field 2',
//     ];
//
//     // Prepare table data
//     final data = logs.asMap().entries.map((entry) {
//       final index = entry.key;
//       final log = entry.value;
//       return [
//         '${index + 1}',
//         log.formattedDate,
//         log.formattedTime,
//         log.formattedPh,
//         log.formattedTemp,
//         log.field1,
//         log.field2,
//         log.field3,
//         log.customField1,
//         log.customField2,
//         ""
//       ];
//     }).toList();
//
//     pdf.addPage(
//       pw.MultiPage(
//         pageFormat: PdfPageFormat.a4.landscape,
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
//                   'Total Entries: ${logs.length}',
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
//             // Table
//             pw.Table(
//               border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
//               columnWidths: {
//                 0: const pw.FixedColumnWidth(35),
//                 1: const pw.FixedColumnWidth(55),
//                 2: const pw.FixedColumnWidth(50),
//                 3: const pw.FixedColumnWidth(40),
//                 4: const pw.FixedColumnWidth(40),
//                 5: const pw.FlexColumnWidth(1.5),
//                 6: const pw.FlexColumnWidth(1.5),
//                 7: const pw.FlexColumnWidth(1.5),
//                 8: const pw.FlexColumnWidth(1.5),
//                 9: const pw.FlexColumnWidth(1.5),
//               },
//               children: [
//                 // Header row
//                 pw.TableRow(
//                   decoration: pw.BoxDecoration(
//                     color: PdfColors.purple900,
//                   ),
//                   children: headers.map((header) {
//                     return pw.Padding(
//                       padding: const pw.EdgeInsets.all(6),
//                       child: pw.Text(
//                         header,
//                         style: pw.TextStyle(
//                           fontSize: 9,
//                           fontWeight: pw.FontWeight.bold,
//                           color: PdfColors.white,
//                         ),
//                       ),
//                     );
//                   }).toList(),
//                 ),
//                 // Data rows
//                 ...data.asMap().entries.map((entry) {
//                   final isEven = entry.key.isEven;
//                   final row = entry.value;
//                   return pw.TableRow(
//                     decoration: pw.BoxDecoration(
//                       color: isEven ? PdfColors.grey100 : PdfColors.white,
//                     ),
//                     children: row.map((cell) {
//                       return pw.Padding(
//                         padding: const pw.EdgeInsets.all(6),
//                         child: pw.Text(
//                           cell,
//                           style: const pw.TextStyle(fontSize: 8),
//                           overflow: pw.TextOverflow.clip,
//                         ),
//                       );
//                     }).toList(),
//                   );
//                 }),
//               ],
//             ),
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
//   // ---------- UI ----------
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       color: Colors.grey.shade50,
//       padding: const EdgeInsets.all(10),
//       child: Column(
//         children: [
//           _TopPanel(
//             fieldBuilder: _buildFieldRow,
//             clearLogs: _clearLogs,
//             logNow: _logSingleEntry,
//             export: () {},
//             pdf: _showPrintDialog,
//             intervalController: _intervalController,
//             isAutoLogging: _isAutoLogging,
//             start: _startAutoLogging,
//             stop: _stopAutoLogging,
//             logOnStable: _logOnStable,
//             onStableChanged: (v) => setState(() => _logOnStable = v),
//             logOnButton: _logOnButton,
//             onButtonChanged: (v) => setState(() => _logOnButton = v),
//           ),
//           const SizedBox(height: 10),
//           // Table
//           Expanded(
//             child: Container(
//               decoration: BoxDecoration(
//                 color: Colors.white,
//                 borderRadius: BorderRadius.circular(8),
//               ),
//               child: Column(
//                 children: [
//                   // Header
//                   Container(
//                     height: 36,
//                     decoration: BoxDecoration(
//                       color: Colors.grey.shade100,
//                       borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
//                       border: Border(
//                         bottom: BorderSide(color: Colors.grey.shade300),
//                       ),
//                     ),
//                     child: SingleChildScrollView(
//                       scrollDirection: Axis.horizontal,
//                       controller: _horizontalScrollController,
//                       child: Row(
//                         children: [
//                           _buildTableHeader('S.No.', 60),
//                           _buildTableHeader('Date', 90),
//                           _buildTableHeader('Time', 80),
//                           _buildTableHeader('pH', 70),
//                           _buildTableHeader('Temp', 70),
//                           _buildTableHeader(_fieldConfig['field1']?.label ?? 'Product', 120),
//                           _buildTableHeader(_fieldConfig['field2']?.label ?? 'Batch No', 120),
//                           _buildTableHeader(_fieldConfig['field3']?.label ?? 'Batch No', 120),
//                           _buildTableHeader(_fieldConfig['customField1']?.label ?? '', 120),
//                           _buildTableHeader(_fieldConfig['customField2']?.label ?? '', 120),
//                         ],
//                       ),
//                     ),
//                   ),
//                   // Body
//                   Expanded(
//                     child: _isLoading
//                         ? const Center(child: CircularProgressIndicator())
//                         : _temporaryLogs.isEmpty
//                         ? const Center(
//                       child: Text(
//                         'No logs yet',
//                         style: TextStyle(fontSize: 14, color: Colors.grey),
//                       ),
//                     )
//                         : ListView.builder(
//                       controller: _scrollController,
//                       itemCount: _temporaryLogs.length,
//                       itemBuilder: (context, index) {
//                         final log = _temporaryLogs[index];
//                         return Container(
//                           height: 34,
//                           decoration: BoxDecoration(
//                             color: index.isEven ? Colors.white : Colors.grey.shade50,
//                             border: Border(
//                               bottom: BorderSide(color: Colors.grey.shade200),
//                             ),
//                           ),
//                           child: SingleChildScrollView(
//                             scrollDirection: Axis.horizontal,
//                             child: Row(
//                               children: [
//                                 _buildTableCell((index + 1).toString(), 60),
//                                 _buildTableCell(log.formattedDate, 90),
//                                 _buildTableCell(log.formattedTime, 80),
//                                 _buildTableCell(log.formattedPh, 70),
//                                 _buildTableCell(log.formattedTemp, 70),
//                                 _buildTableCell(log.field1, 120),
//                                 _buildTableCell(log.field2, 120),
//                                 _buildTableCell(log.field3, 120),
//                                 _buildTableCell(log.customField1, 120),
//                                 _buildTableCell(log.customField2, 120),
//                               ],
//                             ),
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
//   // ----- Builders -----
//
//   Widget _buildFieldRow(String key) {
//     return _CompactLabeledField(
//       labelController: _labelControllers[key],
//       valueController: _valueControllers[key],
//       icon: Icons.edit_note,
//       onChanged: _saveConfig,
//     );
//   }
//
//   Widget _buildTableHeader(String text, double width) {
//     return Container(
//       width: width,
//       padding: const EdgeInsets.symmetric(horizontal: 8),
//       alignment: Alignment.centerLeft,
//       child: Text(
//         text,
//         style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
//         overflow: TextOverflow.ellipsis,
//       ),
//     );
//   }
//
//   Widget _buildTableCell(String text, double width) {
//     return Container(
//       width: width,
//       padding: const EdgeInsets.symmetric(horizontal: 8),
//       alignment: Alignment.centerLeft,
//       child: Text(
//         text,
//         style: const TextStyle(fontSize: 10),
//         overflow: TextOverflow.ellipsis,
//       ),
//     );
//   }
// }
//
// /// ===================
// /// Professional Top Panel
// /// ===================
//
// class _TopPanel extends StatelessWidget {
//   const _TopPanel({
//     required this.fieldBuilder,
//     required this.clearLogs,
//     required this.logNow,
//     required this.export,
//     required this.pdf,
//     required this.intervalController,
//     required this.isAutoLogging,
//     required this.start,
//     required this.stop,
//     required this.logOnStable,
//     required this.onStableChanged,
//     required this.logOnButton,
//     required this.onButtonChanged,
//   });
//
//   final Widget Function(String key) fieldBuilder;
//
//   final VoidCallback clearLogs;
//   final VoidCallback logNow;
//   final VoidCallback export;
//   final VoidCallback pdf;
//
//   final TextEditingController intervalController;
//   final bool isAutoLogging;
//   final VoidCallback start;
//   final VoidCallback stop;
//
//   final bool logOnStable;
//   final ValueChanged<bool> onStableChanged;
//   final bool logOnButton;
//   final ValueChanged<bool> onButtonChanged;
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.all(12),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(10),
//       ),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // ---- LEFT: pH Tile (fixed, non-overflow) ----
//           const SizedBox(width: 110, child: PhTile()),
//           const SizedBox(width: 12),
//
//           // ---- CENTER: Field Grid ----
//           Expanded(
//             flex: 5,
//             child: Column(
//               children: [
//                 Row(
//                   children: [
//                     Expanded(child: fieldBuilder('field1')),
//                     const SizedBox(width: 8),
//                     Expanded(child: fieldBuilder('field2')),
//                   ],
//                 ),
//                 const SizedBox(height: 8),
//                 Row(
//                   children: [
//                     Expanded(child: fieldBuilder('field3')),
//                     const SizedBox(width: 8),
//                     Expanded(child: fieldBuilder('customField1')),
//                   ],
//                 ),
//                 const SizedBox(height: 8),
//                 Row(
//                   children: [
//                     Expanded(child: fieldBuilder('customField2')),
//                   ],
//                 ),
//               ],
//             ),
//           ),
//
//           const SizedBox(width: 12),
//
//           // ---- RIGHT: Actions + Automation Card ----
//           Expanded(
//             flex: 3,
//             child: _ControlCard(
//               clearLogs: clearLogs,
//               logNow: logNow,
//               export: export,
//               pdf: pdf,
//               intervalController: intervalController,
//               isAutoLogging: isAutoLogging,
//               start: start,
//               stop: stop,
//               logOnStable: logOnStable,
//               onStableChanged: onStableChanged,
//               logOnButton: logOnButton,
//               onButtonChanged: onButtonChanged,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _ControlCard extends StatelessWidget {
//   const _ControlCard({
//     required this.clearLogs,
//     required this.logNow,
//     required this.export,
//     required this.pdf,
//     required this.intervalController,
//     required this.isAutoLogging,
//     required this.start,
//     required this.stop,
//     required this.logOnStable,
//     required this.onStableChanged,
//     required this.logOnButton,
//     required this.onButtonChanged,
//   });
//
//   final VoidCallback clearLogs;
//   final VoidCallback logNow;
//   final VoidCallback export;
//   final VoidCallback pdf;
//
//   final TextEditingController intervalController;
//   final bool isAutoLogging;
//   final VoidCallback start;
//   final VoidCallback stop;
//
//   final bool logOnStable;
//   final ValueChanged<bool> onStableChanged;
//   final bool logOnButton;
//   final ValueChanged<bool> onButtonChanged;
//
//   @override
//   Widget build(BuildContext context) {
//     final border = BorderRadius.circular(12);
//     return Container(
//       padding: const EdgeInsets.all(12),
//       decoration: BoxDecoration(
//         color: Colors.grey.shade50,
//         borderRadius: border,
//         border: Border.all(color: Colors.grey.shade300),
//       ),
//       child: Column(
//         children: [
//           // --- Row: Actions ---
//           Row(
//             children: [
//               Expanded(
//                 child: _ActionButton(
//                   label: 'Log',
//                   color: Colors.green,
//                   icon: Icons.addchart,
//                   onTap: logNow,
//                 ),
//               ),
//               const SizedBox(width: 8),
//               // Expanded(
//               //   child: _ActionButton(
//               //     label: 'Export',
//               //     color: const Color(0xFF6A1B9A),
//               //     icon: Icons.file_download_outlined,
//               //     onTap: export,
//               //   ),
//               // ),
//               // const SizedBox(width: 8),
//               Expanded(
//                 child: _ActionButton(
//                   label: 'PDF',
//                   color: const Color(0xFF6A1B9A),
//                   icon: Icons.picture_as_pdf_outlined,
//                   onTap: pdf,
//                 ),
//               ),
//             ],
//           ),
//
//           const SizedBox(height: 10),
//
//           // --- Automation ---
//           _SectionHeader(title: 'Automation'),
//           const SizedBox(height: 8),
//           Row(
//             children: [
//               Expanded(
//                 child: _ToggleTile(
//                   title: 'Stable',
//                   value: logOnStable,
//                   onChanged: onStableChanged,
//                   icon: Icons.stacked_line_chart,
//                 ),
//               ),
//               const SizedBox(width: 8),
//               Expanded(
//                 child: _ToggleTile(
//                   title: 'Button',
//                   value: logOnButton,
//                   onChanged: onButtonChanged,
//                   icon: Icons.radio_button_checked,
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 10),
//           Row(
//             children: [
//               Expanded(
//                 child: _IntervalField(controller: intervalController),
//               ),
//               const SizedBox(width: 8),
//               SizedBox(
//                 height: 36,
//                 child: ElevatedButton.icon(
//                   onPressed: isAutoLogging ? stop : start,
//                   icon: Icon(isAutoLogging ? Icons.stop : Icons.play_arrow),
//                   label: Text(isAutoLogging ? 'Stop' : 'Start'),
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: isAutoLogging ? Colors.red : Colors.orange,
//                     foregroundColor: Colors.white,
//                     padding: const EdgeInsets.symmetric(horizontal: 12),
//                     minimumSize: const Size(100, 36),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//
//           const SizedBox(height: 12),
//           // --- Utility / Clear ---
//           SizedBox(
//             height: 36,
//             width: double.infinity,
//             child: OutlinedButton.icon(
//               onPressed: clearLogs,
//               icon: const Icon(Icons.delete_sweep_outlined, size: 18),
//               label: const Text('Clear Logs'),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: Colors.red.shade700,
//                 side: BorderSide(color: Colors.red.shade200),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// /// Reusable bits
//
// class _SectionHeader extends StatelessWidget {
//   const _SectionHeader({required this.title});
//   final String title;
//
//   @override
//   Widget build(BuildContext context) {
//     return Row(
//       children: [
//         const Icon(Icons.tune, size: 16, color: Colors.black54),
//         const SizedBox(width: 6),
//         Text(
//           title,
//           style: const TextStyle(
//             fontSize: 12.5,
//             fontWeight: FontWeight.w700,
//             color: Colors.black87,
//           ),
//         ),
//         const Expanded(
//           child: Divider(height: 1, indent: 8),
//         ),
//       ],
//     );
//   }
// }
//
// class _CompactLabeledField extends StatelessWidget {
//   const _CompactLabeledField({
//     required this.labelController,
//     required this.valueController,
//     required this.icon,
//     required this.onChanged,
//   });
//
//   final TextEditingController? labelController;
//   final TextEditingController? valueController;
//   final IconData icon;
//   final VoidCallback onChanged;
//
//   @override
//   Widget build(BuildContext context) {
//     final border = OutlineInputBorder(
//       borderRadius: BorderRadius.circular(8),
//       borderSide: BorderSide(color: Colors.grey.shade300),
//     );
//
//     return Row(
//       children: [
//         SizedBox(
//           width: 86,
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               const Text('Label', style: TextStyle(fontSize: 10, color: Colors.black54)),
//               const SizedBox(height: 4),
//               SizedBox(
//                 height: 32,
//                 child: TextField(
//                   controller: labelController,
//                   style: const TextStyle(fontSize: 12),
//                   onChanged: (_) => onChanged(),
//                   decoration: InputDecoration(
//                     isDense: true,
//                     filled: true,
//                     fillColor: Colors.grey.shade50,
//                     contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
//                     border: border,
//                     enabledBorder: border,
//                     focusedBorder: border.copyWith(
//                       borderSide: const BorderSide(color: Color(0xFF4A148C)),
//                     ),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//         const SizedBox(width: 8),
//         Expanded(
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               const Text('Value', style: TextStyle(fontSize: 10, color: Colors.black54)),
//               const SizedBox(height: 4),
//               SizedBox(
//                 height: 32,
//                 child: TextField(
//                   controller: valueController,
//                   style: const TextStyle(fontSize: 12),
//                   onChanged: (_) => onChanged(),
//                   decoration: InputDecoration(
//                     isDense: true,
//                     filled: true,
//                     fillColor: Colors.grey.shade50,
//                     prefixIcon: Icon(icon, size: 16, color: Colors.grey.shade600),
//                     prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 0),
//                     contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
//                     border: border,
//                     enabledBorder: border,
//                     focusedBorder: border.copyWith(
//                       borderSide: const BorderSide(color: Color(0xFF4A148C)),
//                     ),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ],
//     );
//   }
// }
//
// class _ActionButton extends StatelessWidget {
//   const _ActionButton({
//     required this.label,
//     required this.color,
//     required this.icon,
//     required this.onTap,
//   });
//
//   final String label;
//   final Color color;
//   final IconData icon;
//   final VoidCallback onTap;
//
//   @override
//   Widget build(BuildContext context) {
//     return SizedBox(
//       height: 36,
//       child: ElevatedButton.icon(
//         onPressed: onTap,
//         icon: Icon(icon, size: 18),
//         label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
//         style: ElevatedButton.styleFrom(
//           backgroundColor: color,
//           foregroundColor: Colors.white,
//           padding: const EdgeInsets.symmetric(horizontal: 12),
//         ),
//       ),
//     );
//   }
// }
//
// class _ToggleTile extends StatelessWidget {
//   const _ToggleTile({
//     required this.title,
//     required this.value,
//     required this.onChanged,
//     required this.icon,
//   });
//
//   final String title;
//   final bool value;
//   final ValueChanged<bool> onChanged;
//   final IconData icon;
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       height: 36,
//       padding: const EdgeInsets.symmetric(horizontal: 10),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         border: Border.all(color: Colors.grey.shade300),
//         borderRadius: BorderRadius.circular(8),
//       ),
//       child: Row(
//         children: [
//           Icon(icon, size: 16, color: Colors.black54),
//           const SizedBox(width: 8),
//           Expanded(
//             child: Text(
//               title,
//               style: const TextStyle(
//                 fontSize: 12.5,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//           Switch(
//             value: value,
//             onChanged: onChanged,
//             activeColor: Colors.green,
//             materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _IntervalField extends StatelessWidget {
//   const _IntervalField({required this.controller});
//   final TextEditingController controller;
//
//   @override
//   Widget build(BuildContext context) {
//     final border = OutlineInputBorder(
//       borderRadius: BorderRadius.circular(8),
//       borderSide: BorderSide(color: Colors.grey.shade300),
//     );
//
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         const Text('Interval (seconds)', style: TextStyle(fontSize: 10, color: Colors.black54)),
//         const SizedBox(height: 4),
//         SizedBox(
//           height: 36,
//           child: TextField(
//             controller: controller,
//             keyboardType: const TextInputType.numberWithOptions(decimal: true),
//             textAlign: TextAlign.center,
//             style: const TextStyle(fontSize: 12),
//             decoration: InputDecoration(
//               isDense: true,
//               filled: true,
//               fillColor: Colors.white,
//               suffixText: 's',
//               contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
//               border: border,
//               enabledBorder: border,
//               focusedBorder: border.copyWith(
//                 borderSide: const BorderSide(color: Color(0xFF4A148C)),
//               ),
//             ),
//           ),
//         ),
//       ],
//     );
//   }
// }
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';

/// Widget to display calibration status, last calibration time,
/// and pH calculation formula
class CalibrationInfoCard extends StatefulWidget {
  const CalibrationInfoCard({super.key});

  @override
  State<CalibrationInfoCard> createState() => _CalibrationInfoCardState();
}

class _CalibrationInfoCardState extends State<CalibrationInfoCard> {
  Map<String, dynamic>? _calibrationInfo;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCalibrationInfo();
  }

  Future<void> _loadCalibrationInfo() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final info = await ApiService.getCalibrationInfo();
      if (mounted) {
        setState(() {
          _calibrationInfo = info;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Error: $_error', style: TextStyle(color: Colors.red)),
        ),
      );
    }

    final isCalibrated = _calibrationInfo?['is_calibrated'] ?? false;
    final lastCalTime = _calibrationInfo?['last_calibration_time_readable'];
    final calibratedAgo = _calibrationInfo?['calibrated_ago'] ?? 'Never';
    final slopeAvg = _calibrationInfo?['slope_average']?.toDouble() ?? 0.0;
    final formula = _calibrationInfo?['formula'];

    return Card(
      elevation: 2,
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(
                  isCalibrated ? Icons.check_circle : Icons.warning,
                  color: isCalibrated ? Colors.green : Colors.orange,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isCalibrated ? 'Calibrated' : 'Not Calibrated',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isCalibrated ? Colors.green.shade700 : Colors.orange.shade700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _loadCalibrationInfo,
                  tooltip: 'Refresh',
                ),
              ],
            ),
            const Divider(height: 24),

            // Calibration Status
            if (!isCalibrated) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange.shade700),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'pH readings require calibration. Please complete a 5-point calibration to get accurate measurements.',
                        style: TextStyle(color: Colors.orange.shade900),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Last Calibration Info
              _buildInfoRow(
                Icons.event,
                'Last Calibration',
                lastCalTime ?? 'Unknown',
              ),
              const SizedBox(height: 8),
              _buildInfoRow(
                Icons.access_time,
                'Calibrated',
                calibratedAgo,
              ),
              const SizedBox(height: 8),
              _buildInfoRow(
                Icons.trending_up,
                'Average Slope',
                '${slopeAvg.toStringAsFixed(1)}%',
                valueColor: _getSlopeColor(slopeAvg),
              ),
              const SizedBox(height: 16),

              // Formula Section
              Text(
                'pH Calculation Formula',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),

              if (formula != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formula['description'] ?? '',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.blue.shade900,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Show formula segments
                      if (formula['segments'] != null)
                        ...List.generate(
                          (formula['segments'] as List).length,
                              (index) {
                            final segment = formula['segments'][index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _buildFormulaSegment(segment),
                            );
                          },
                        ),

                      if (formula['note'] != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          formula['note'],
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value, {Color? valueColor}) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey.shade600),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey.shade700,
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              color: valueColor ?? Colors.black87,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFormulaSegment(Map<String, dynamic> segment) {
    final slope = segment['slope']?.toDouble() ?? 0.0;
    final offset = segment['offset']?.toDouble() ?? 0.0;
    final formula = segment['formula'] ?? '';
    final segmentNum = segment['segment'];
    final range = segment['range'];

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (segmentNum != null)
            Text(
              'Segment $segmentNum',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade700,
              ),
            ),
          if (range != null)
            Text(
              range,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade700,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            formula,
            style: const TextStyle(
              fontSize: 13,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'Slope: ${slope.toStringAsFixed(6)}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
              ),
              const SizedBox(width: 16),
              Text(
                'Offset: ${offset.toStringAsFixed(6)}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _getSlopeColor(double slope) {
    if (slope >= 95 && slope <= 105) return Colors.green;
    if (slope >= 90 && slope <= 110) return Colors.orange;
    return Colors.red;
  }
}

/// Widget to show "Not Calibrated" message on pH display
class NotCalibratedOverlay extends StatelessWidget {
  const NotCalibratedOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.shade300, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.science_outlined,
            size: 64,
            color: Colors.orange.shade700,
          ),
          const SizedBox(height: 16),
          Text(
            'Calibration Required',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.orange.shade900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Please complete a calibration to view pH readings',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              color: Colors.orange.shade700,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              // Navigate to calibration tab
              // You can implement navigation here
            },
            icon: const Icon(Icons.tune),
            label: const Text('Start Calibration'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}
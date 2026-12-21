import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../../../config/app_theme.dart';
import '../../../models/log_entry.dart';
import '../../../state/reading_history.dart';
import 'ui_kit.dart';

NumericAxis _phAxis() => NumericAxis(
      minimum: 0,
      maximum: 14,
      interval: 2,
      majorGridLines: const MajorGridLines(width: 1, color: Color(0xFFF1F5F9)),
      minorGridLines: const MinorGridLines(width: 0),
      axisLine: const AxisLine(color: AppColors.border, width: 1),
      labelStyle: const TextStyle(fontSize: 11, color: AppColors.textMedium),
      title: const AxisTitle(
        text: 'pH',
        textStyle: TextStyle(fontSize: 11, color: AppColors.textMedium),
      ),
    );

TrackballBehavior _trackball() => TrackballBehavior(
      enable: true,
      activationMode: ActivationMode.singleTap,
      lineColor: AppColors.textLight,
      lineWidth: 1,
      lineDashArray: const [5, 5],
      tooltipSettings: const InteractiveTooltip(
        enable: true,
        color: Colors.white,
        borderColor: AppColors.border,
        borderWidth: 1,
        textStyle: TextStyle(color: AppColors.textDark, fontSize: 11),
        format: 'pH point.y',
      ),
    );

/// Live trace of one sensor over the last [window]. Redraws once a second
/// (driven by [ReadingHistory]), never per WebSocket frame.
class LivePhChart extends StatefulWidget {
  const LivePhChart({
    super.key,
    required this.sensorId,
    this.window = const Duration(seconds: 60),
    this.compact = false,
  });

  final String sensorId;
  final Duration window;

  /// Hides axis titles for small tiles.
  final bool compact;

  @override
  State<LivePhChart> createState() => _LivePhChartState();
}

class _LivePhChartState extends State<LivePhChart> {
  late TrackballBehavior _trackballBehavior;

  @override
  void initState() {
    super.initState();
    _trackballBehavior = _trackball();
    ReadingHistory.I.ensureRunning();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ReadingHistory.I.revision,
      builder: (_, __, ___) {
        final now = DateTime.now();
        final samples = ReadingHistory.I.bufferFor(widget.sensorId).within(widget.window, now: now);
        if (samples.isEmpty) {
          return const InlineMessage(
            icon: Icons.show_chart,
            message: 'No numeric readings in this window yet.\n'
                'The trace appears while the sensor reports a pH value.',
          );
        }
        final windowSeconds = widget.window.inSeconds.toDouble();
        return SfCartesianChart(
          plotAreaBorderWidth: 0,
          margin: const EdgeInsets.all(4),
          primaryXAxis: NumericAxis(
            minimum: -windowSeconds,
            maximum: 0,
            interval: windowSeconds / 6,
            labelFormat: '{value} s',
            majorGridLines: const MajorGridLines(width: 1, color: Color(0xFFF1F5F9)),
            axisLine: const AxisLine(color: AppColors.border, width: 1),
            labelStyle: const TextStyle(fontSize: 10, color: AppColors.textMedium),
            edgeLabelPlacement: EdgeLabelPlacement.shift,
            title: widget.compact
                ? const AxisTitle()
                : const AxisTitle(
                    text: 'Seconds before now',
                    textStyle: TextStyle(fontSize: 11, color: AppColors.textMedium),
                  ),
          ),
          primaryYAxis: _phAxis(),
          trackballBehavior: _trackballBehavior,
          series: <CartesianSeries<ReadingSample, double>>[
            LineSeries<ReadingSample, double>(
              dataSource: samples,
              xValueMapper: (s, _) => -now.difference(s.time).inMilliseconds / 1000.0,
              yValueMapper: (s, _) => s.ph,
              color: AppColors.accent,
              width: 2.5,
              animationDuration: 0,
            ),
          ],
        );
      },
    );
  }
}

/// Recorded logs of one sensor plotted against time.
class LogHistoryChart extends StatefulWidget {
  const LogHistoryChart({super.key, required this.logs});

  /// Logs in any order; rows without a valid timestamp are left out.
  final List<LogEntry> logs;

  @override
  State<LogHistoryChart> createState() => _LogHistoryChartState();
}

class _LogHistoryChartState extends State<LogHistoryChart> {
  late TrackballBehavior _trackballBehavior;

  @override
  void initState() {
    super.initState();
    _trackballBehavior = _trackball();
  }

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final log in widget.logs)
        if (log.timestamp != null) log
    ]..sort((a, b) => a.timestamp!.compareTo(b.timestamp!));

    if (points.isEmpty) {
      return const InlineMessage(
        icon: Icons.show_chart,
        message: 'No logs were recorded for this sensor in the selected period.',
      );
    }
    final span = points.last.timestamp!.difference(points.first.timestamp!);
    return SfCartesianChart(
      plotAreaBorderWidth: 0,
      margin: const EdgeInsets.all(4),
      primaryXAxis: DateTimeAxis(
        dateFormat: span.inHours < 24 ? DateFormat('HH:mm') : DateFormat('dd/MM HH:mm'),
        majorGridLines: const MajorGridLines(width: 1, color: Color(0xFFF1F5F9)),
        axisLine: const AxisLine(color: AppColors.border, width: 1),
        labelStyle: const TextStyle(fontSize: 10, color: AppColors.textMedium),
        edgeLabelPlacement: EdgeLabelPlacement.shift,
      ),
      primaryYAxis: _phAxis(),
      trackballBehavior: _trackballBehavior,
      series: <CartesianSeries<LogEntry, DateTime>>[
        LineSeries<LogEntry, DateTime>(
          dataSource: points,
          xValueMapper: (log, _) => log.timestamp!,
          yValueMapper: (log, _) => log.ph,
          color: AppColors.accent,
          width: 2,
          animationDuration: 0,
          markerSettings: MarkerSettings(isVisible: points.length <= 200, height: 5, width: 5),
        ),
      ],
    );
  }
}

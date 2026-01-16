import 'package:flutter/material.dart';
import 'dart:async';
import '../utils/session_manager.dart';

// Theme constants
const Color kPrimaryColor = Color(0xFF0F50D6);
const Color kTextDark = Color(0xFF0F172A);
const Color kTextLight = Color(0xFF94A3B8);
const Color kTextMedium = Color(0xFF64748B);

class DraggableSessionTimer extends StatefulWidget {
  const DraggableSessionTimer({Key? key}) : super(key: key);

  @override
  State<DraggableSessionTimer> createState() => _DraggableSessionTimerState();
}

class _DraggableSessionTimerState extends State<DraggableSessionTimer> {
  Offset _position = const Offset(0, 0);
  bool _isExpanded = false;
  bool _isDragging = false;
  Offset _dragOffset = Offset.zero;
  bool _isInitialized = false;
  final GlobalKey _widgetKey = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      // Set initial position to top right corner after first frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final screenSize = MediaQuery.of(context).size;
        final widgetSize = _getWidgetSize();
        setState(() {
          _position = Offset(
            screenSize.width - widgetSize.width - 20,
            20, // Top position with small margin
          );
          _isInitialized = true;
        });
      });
    }
  }

  Size _getWidgetSize() {
    final RenderBox? renderBox = _widgetKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      return renderBox.size;
    }
    // Fallback to approximate size if widget not yet rendered
    return Size(_isExpanded ? 200.0 : 160.0, _isExpanded ? 160.0 : 110.0);
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    
    return Positioned(
      left: _position.dx,
      top: _position.dy,
      child: GestureDetector(
        onPanStart: (details) {
          setState(() {
            _isDragging = true;
            _dragOffset = details.localPosition;
          });
        },
        onPanUpdate: (details) {
          setState(() {
            // Calculate new position based on global position and drag offset
            double newX = details.globalPosition.dx - _dragOffset.dx;
            double newY = details.globalPosition.dy - _dragOffset.dy;
            
            // Get actual widget size dynamically
            final widgetSize = _getWidgetSize();
            
            // Clamp to screen bounds - allow widget to reach edges precisely
            newX = newX.clamp(0.0, screenSize.width - widgetSize.width);
            newY = newY.clamp(0.0, screenSize.height - widgetSize.height);
            
            _position = Offset(newX, newY);
          });
        },
        onPanEnd: (details) {
          setState(() {
            _isDragging = false;
          });
        },
        onTap: () {
          if (!_isDragging) {
            setState(() {
              _isExpanded = !_isExpanded;
              // Adjust position after expansion to keep within bounds
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final screenSize = MediaQuery.of(context).size;
                final widgetSize = _getWidgetSize();
                setState(() {
                  _position = Offset(
                    _position.dx.clamp(0.0, screenSize.width - widgetSize.width),
                    _position.dy.clamp(0.0, screenSize.height - widgetSize.height),
                  );
                });
              });
            });
          }
        },
        child: _buildTimerWidget(),
      ),
    );
  }

  Widget _buildTimerWidget() {
    return Material(
      key: _widgetKey,
      elevation: _isDragging ? 12 : 8,
      borderRadius: BorderRadius.circular(16),
      shadowColor: kPrimaryColor.withOpacity(0.3),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              kPrimaryColor.withOpacity(0.95),
              kPrimaryColor.withOpacity(0.85),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withOpacity(0.2),
            width: 1.5,
          ),
        ),
        child: _isExpanded ? _buildExpandedView() : _buildCollapsedView(),
      ),
    );
  }

  Widget _buildCollapsedView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.timer_outlined, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Session',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                _SessionTimerText(),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.access_time, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Login',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                _LoggedInTimerText(),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExpandedView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.timer_outlined, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            const Text(
              'Session Timeout',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 26),
          child: _SessionTimerText(),
        ),
        const SizedBox(height: 12),
        Container(
          height: 1,
          color: Colors.white.withOpacity(0.2),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.access_time, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            const Text(
              'Login Time',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 26),
          child: _LoggedInTimerText(),
        ),
      ],
    );
  }
}

class _SessionTimerText extends StatefulWidget {
  const _SessionTimerText({Key? key}) : super(key: key);
  @override
  State<_SessionTimerText> createState() => _SessionTimerTextState();
}

class _SessionTimerTextState extends State<_SessionTimerText> {
  final _sessionManager = SessionManager();
  late StreamSubscription<int> _timeSubscription;
  String _remainingTime = '';

  @override
  void initState() {
    super.initState();
    _remainingTime = _sessionManager.getFormattedRemainingTime();
    _timeSubscription = _sessionManager.onRemainingTimeChanged.listen((seconds) {
      if (mounted) setState(() => _remainingTime = _sessionManager.getFormattedRemainingTime());
    });
  }

  @override
  void dispose() {
    _timeSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _remainingTime,
      style: const TextStyle(
        fontSize: 14,
        color: Colors.white,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        height: 1.1,
      ),
    );
  }
}

class _LoggedInTimerText extends StatefulWidget {
  const _LoggedInTimerText({Key? key}) : super(key: key);
  @override
  State<_LoggedInTimerText> createState() => _LoggedInTimerTextState();
}

class _LoggedInTimerTextState extends State<_LoggedInTimerText> {
  Timer? _timer;
  int _secondsElapsed = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() => _secondsElapsed++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatElapsedTime() {
    final minutes = (_secondsElapsed / 60).floor().toString().padLeft(2, '0');
    final seconds = (_secondsElapsed % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _formatElapsedTime(),
      style: const TextStyle(
        fontSize: 14,
        color: Colors.white,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        height: 1.1,
      ),
    );
  }
}

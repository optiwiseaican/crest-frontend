import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/activity_card.dart';

class MyActivityScreen extends StatefulWidget {
  const MyActivityScreen({super.key});

  @override
  State<MyActivityScreen> createState() => _MyActivityScreenState();
}

class _MyActivityScreenState extends State<MyActivityScreen> {
  List<dynamic> _activities = [];
  bool _isLoading = true;
  String? _error;
  int _days = 7;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  Future<void> _loadActivities() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Use the existing ApiService.getMyActivity method
      final data = await ApiService.getMyActivity(days: _days);

      print('📥 Activity data received: $data');

      if (data == null) {
        setState(() {
          _error = 'No data received from server';
          _isLoading = false;
        });
        return;
      }

      // Extract the logs array from the response
      if (data is Map && data.containsKey('logs')) {
        setState(() {
          _activities = data['logs'] ?? [];
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Invalid response format';
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Error loading activities: $e');

      // Check if it's an authentication error
      if (e.toString().contains('Session expired') ||
          e.toString().contains('Not authenticated')) {
        setState(() {
          _error = 'Session expired. Please login again.';
          _isLoading = false;
        });

        // Navigate to login after a delay
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            Navigator.of(context).pushReplacementNamed('/login');
          }
        });
      } else {
        setState(() {
          _error = 'Error: $e';
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildActivityList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: Colors.red.shade300,
              ),
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.red,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _loadActivities,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_activities.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 80,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              'No activity data',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your activities will appear here',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade500,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadActivities,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _activities.length,
        itemBuilder: (context, index) {
          final activity = _activities[index];
          return ActivityCard(activity: activity);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Activity'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadActivities,
            tooltip: 'Refresh',
          ),
          PopupMenuButton<int>(
            icon: const Icon(Icons.filter_list),
            tooltip: 'Filter by time',
            onSelected: (days) {
              setState(() => _days = days);
              _loadActivities();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 1,
                child: Row(
                  children: [
                    Icon(Icons.today, size: 20, color: Colors.grey.shade700),
                    const SizedBox(width: 12),
                    const Text('Last 24 hours'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 7,
                child: Row(
                  children: [
                    Icon(Icons.date_range, size: 20, color: Colors.grey.shade700),
                    const SizedBox(width: 12),
                    const Text('Last 7 days'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 30,
                child: Row(
                  children: [
                    Icon(Icons.calendar_month, size: 20, color: Colors.grey.shade700),
                    const SizedBox(width: 12),
                    const Text('Last 30 days'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 90,
                child: Row(
                  children: [
                    Icon(Icons.calendar_today, size: 20, color: Colors.grey.shade700),
                    const SizedBox(width: 12),
                    const Text('Last 90 days'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: _buildActivityList(),
    );
  }
}
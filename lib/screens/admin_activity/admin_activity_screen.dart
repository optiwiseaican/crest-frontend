import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../services/auth_service.dart';
import '../../widgets/activity_card.dart';

class AdminActivityScreen extends StatefulWidget {
  const AdminActivityScreen({super.key});

  @override
  State<AdminActivityScreen> createState() => _AdminActivityScreenState();
}

class _AdminActivityScreenState extends State<AdminActivityScreen> {
  List<dynamic> _activities = [];
  bool _isLoading = true;
  String? _error;
  int _limit = 50;
  int _offset = 0;
  int _totalActivities = 0;
  int _totalPages = 1;
  int _currentPage = 1;
  String? _selectedAction;
  int? _selectedUserId;
  List<dynamic> _users = [];

  @override
  void initState() {
    super.initState();
    _loadUsers();
    _loadActivities();
  }

  Future<void> _loadUsers() async {
    try {
      final users = await AuthService.getAllUsers();
      setState(() {
        _users = users;
      });
    } catch (e) {
      print('Error loading users: $e');
    }
  }

  Future<void> _loadActivities() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final token = await AuthService.getToken();
      if (token == null) {
        setState(() {
          _error = 'Not authenticated';
          _isLoading = false;
        });
        return;
      }

      // Build URL with filters - FIXED: Use /api/audit/all instead of /api/auth/audit/all
      var url = 'http://localhost:8000/api/audit/all?limit=$_limit&offset=$_offset';
      if (_selectedAction != null && _selectedAction!.isNotEmpty) {
        url += '&action=$_selectedAction';
      }
      if (_selectedUserId != null) {
        url += '&user_id=$_selectedUserId';
      }

      print('📡 Fetching: $url');

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      print('📥 Response status: ${response.statusCode}');
      print('📥 Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        setState(() {
          _activities = data['logs'] ?? [];
          _totalActivities = data['total'] ?? 0;
          _totalPages = (_totalActivities / _limit).ceil();
          _isLoading = false;
        });
      } else if (response.statusCode == 401) {
        setState(() {
          _error = 'Session expired. Please login again.';
          _isLoading = false;
        });
      } else if (response.statusCode == 403) {
        setState(() {
          _error = 'Access denied. Admin privileges required.';
          _isLoading = false;
        });
      } else if (response.statusCode == 404) {
        setState(() {
          _error = 'Endpoint not found. Please check backend configuration.';
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to load activities: ${response.statusCode}';
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Error loading activities: $e');
      setState(() {
        _error = 'Error: $e';
        _isLoading = false;
      });
    }
  }

  void _nextPage() {
    if (_currentPage < _totalPages) {
      setState(() {
        _currentPage++;
        _offset = (_currentPage - 1) * _limit;
      });
      _loadActivities();
    }
  }

  void _previousPage() {
    if (_currentPage > 1) {
      setState(() {
        _currentPage--;
        _offset = (_currentPage - 1) * _limit;
      });
      _loadActivities();
    }
  }

  void _applyFilters() {
    setState(() {
      _currentPage = 1;
      _offset = 0;
    });
    _loadActivities();
  }

  void _clearFilters() {
    setState(() {
      _selectedAction = null;
      _selectedUserId = null;
      _currentPage = 1;
      _offset = 0;
    });
    _loadActivities();
  }

  Widget _buildStatsCards() {
    return Row(
      children: [
        Expanded(
          child: Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.list, color: Colors.blue, size: 32),
                  const SizedBox(height: 8),
                  Text(
                    '$_totalActivities',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Total Activities',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.pages, color: Colors.purple, size: 32),
                  const SizedBox(height: 8),
                  Text(
                    '$_currentPage',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Page',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.group, color: Colors.green, size: 32),
                  const SizedBox(height: 8),
                  Text(
                    '${_users.length}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Users',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // User filter
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _selectedUserId,
                decoration: const InputDecoration(
                  labelText: 'All Users',
                  prefixIcon: Icon(Icons.person),
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int>(
                    value: null,
                    child: Text('All Users'),
                  ),
                  ..._users.map((user) => DropdownMenuItem<int>(
                    value: user['id'],
                    child: Text(user['username'] ?? 'Unknown'),
                  )),
                ],
                onChanged: (value) {
                  setState(() => _selectedUserId = value);
                },
              ),
            ),
            const SizedBox(width: 16),
            // Action filter
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _selectedAction,
                decoration: const InputDecoration(
                  labelText: 'All Actions',
                  prefixIcon: Icon(Icons.filter_list),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: null, child: Text('All Actions')),
                  DropdownMenuItem(value: 'login', child: Text('Login')),
                  DropdownMenuItem(value: 'logout', child: Text('Logout')),
                  DropdownMenuItem(value: 'log_create', child: Text('Log Create')),
                  DropdownMenuItem(value: 'calibration_start', child: Text('Calibration Start')),
                  DropdownMenuItem(value: 'calibration_complete', child: Text('Calibration Complete')),
                  DropdownMenuItem(value: 'user_create', child: Text('User Create')),
                  DropdownMenuItem(value: 'user_update', child: Text('User Update')),
                ],
                onChanged: (value) {
                  setState(() => _selectedAction = value);
                },
              ),
            ),
            const SizedBox(width: 16),
            // Filter buttons
            ElevatedButton.icon(
              onPressed: _applyFilters,
              icon: const Icon(Icons.search),
              label: const Text('Apply'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.clear),
              label: const Text('Clear'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: Colors.red.shade300),
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(fontSize: 16, color: Colors.red),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _loadActivities,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_activities.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 80, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'No activities found',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _activities.length,
            itemBuilder: (context, index) {
              final activity = _activities[index];
              return ActivityCard(activity: activity);
            },
          ),
        ),
        // Pagination
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Colors.grey.shade300)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Showing ${_offset + 1} - ${_offset + _activities.length} of $_totalActivities',
                style: const TextStyle(fontSize: 14),
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: _currentPage > 1 ? _previousPage : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('$_currentPage / $_totalPages'),
                  IconButton(
                    onPressed: _currentPage < _totalPages ? _nextPage : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('All Users Activity'),
        backgroundColor: Colors.purple,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadActivities,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _buildStatsCards(),
                const SizedBox(height: 16),
                _buildFilters(),
              ],
            ),
          ),
          Expanded(child: _buildActivityList()),
        ],
      ),
    );
  }
}
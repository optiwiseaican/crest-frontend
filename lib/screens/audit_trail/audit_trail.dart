import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/activity_card.dart';

// -------------------------------------------------------------------
// MAIN AUDIT TRAIL PAGE (Tab Controller)
// -------------------------------------------------------------------

class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key});

  @override
  State<AuditTrailPage> createState() => _AuditTrailPageState();
}

class _AuditTrailPageState extends State<AuditTrailPage> {
  Map<String, dynamic>? _user;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = await AuthService.getUser();
    if (mounted) {
      setState(() {
        _user = user;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_user == null) {
      return const Center(child: Text('Error loading user data.'));
    }

    final bool isAdmin = AuthService.hasPermission(_user!['role'], 'admin');

    // If user is Admin, show the custom tabbed view without an AppBar
    if (isAdmin) {
      return DefaultTabController(
        length: 2,
        child: Column(
          children: [
            // Custom TabBar container matching your app's style
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Colors.grey.shade200, width: 1.5),
                ),
              ),
              child: TabBar(
                // Use colors that fit a white background
                labelColor: Theme.of(context).primaryColor,
                unselectedLabelColor: Colors.grey.shade600,
                indicatorColor: Theme.of(context).primaryColor,
                indicatorWeight: 3,
                tabs: const [
                  Tab(
                    icon: Icon(Icons.person_outline),
                    text: 'My Activity',
                  ),
                  Tab(
                    icon: Icon(Icons.admin_panel_settings_outlined),
                    text: 'All Users Activity',
                  ),
                ],
              ),
            ),
            // The tab content fills the rest of the space
            const Expanded(
              child: TabBarView(
                children: [
                  MyActivityTabBody(),
                  AdminActivityTabBody(),
                ],
              ),
            ),
          ],
        ),
      );
    }
    // If not Admin, just show the body content directly
    else {
      return const MyActivityTabBody();
    }
  }
}

// -------------------------------------------------------------------
// TAB 1: MY ACTIVITY
// (Logic from your MyActivityScreen)
// -------------------------------------------------------------------

class MyActivityTabBody extends StatefulWidget {
  const MyActivityTabBody({super.key});

  @override
  State<MyActivityTabBody> createState() => _MyActivityTabBodyState();
}

class _MyActivityTabBodyState extends State<MyActivityTabBody> {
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
      final data = await ApiService.getMyActivity(days: _days);
      print('📥 Activity data received: $data');

      if (data == null) {
        setState(() {
          _error = 'No data received from server';
          _isLoading = false;
        });
        return;
      }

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

      if (e.toString().contains('Session expired') ||
          e.toString().contains('Not authenticated')) {
        setState(() {
          _error = 'Session expired. Please login again.';
          _isLoading = false;
        });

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
    // Return just the body content, no Scaffold or AppBar
    return _buildActivityList();
  }
}

// -------------------------------------------------------------------
// TAB 2: ADMIN ACTIVITY
// (Logic from your AdminActivityScreen)
// -------------------------------------------------------------------

class AdminActivityTabBody extends StatefulWidget {
  const AdminActivityTabBody({super.key});

  @override
  State<AdminActivityTabBody> createState() => _AdminActivityTabBodyState();
}

class _AdminActivityTabBodyState extends State<AdminActivityTabBody> {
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

      var url =
          'http://localhost:8000/api/audit/all?limit=$_limit&offset=$_offset';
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
                  DropdownMenuItem(
                      value: 'calibration_start',
                      child: Text('Calibration Start')),
                  DropdownMenuItem(
                      value: 'calibration_complete',
                      child: Text('Calibration Complete')),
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
    // Return just the body content, no Scaffold or AppBar
    return Column(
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
    );
  }
}
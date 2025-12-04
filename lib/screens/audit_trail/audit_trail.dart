// audit_trail_page.dart (COMPLETE - CUSTOM TABS & FRONTEND PAGINATION)
import 'dart:ui'; // Required for ImageFilter
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';

import '../../services/api_service.dart';
import '../../services/auth_service.dart';

// --- VISUAL CONSTANTS ---
const Color kLiquidPrimary = Color(0xFF2563EB);
const Color kTextDark = Color(0xFF1E293B);
const Color kTextLight = Color(0xFF64748B);

// --- REUSABLE GLASS COMPONENTS ---

class MeshGradientBackground extends StatelessWidget {
  const MeshGradientBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: Color(0xFFF8FAFC)),
      child: Stack(
        children: [
          _buildOrb(top: -100, left: -100, color: Colors.purple.shade200, size: 600, opacity: 0.15),
          _buildOrb(bottom: -100, right: -100, color: Colors.blue.shade200, size: 700, opacity: 0.15),
          _buildOrb(top: MediaQuery.of(context).size.height * 0.4, left: MediaQuery.of(context).size.width * 0.3, color: Colors.cyan.shade100, size: 400, opacity: 0.2),
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
            child: Container(color: Colors.white.withOpacity(0.4)),
          ),
        ],
      ),
    );
  }

  Widget _buildOrb({double? top, double? bottom, double? left, double? right, required Color color, required double size, required double opacity}) {
    return Positioned(
      top: top, bottom: bottom, left: left, right: right,
      child: Container(
        width: size, height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(opacity), Colors.transparent],
            radius: 0.6,
          ),
        ),
      ),
    );
  }
}

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final double surfaceOpacity;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 16,
    this.surfaceOpacity = 0.65,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withOpacity(0.05),
            blurRadius: 16,
            offset: const Offset(0, 8),
            spreadRadius: -2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(surfaceOpacity),
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: Colors.white.withOpacity(0.6),
                width: 1.0,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------
// MAIN AUDIT TRAIL PAGE
// -------------------------------------------------------------------

class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key});

  @override
  State<AuditTrailPage> createState() => _AuditTrailPageState();
}

class _AuditTrailPageState extends State<AuditTrailPage> {
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  int _selectedTab = 0; // 0 = My Activity, 1 = Admin

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = await AuthService.getUser();
    if (mounted) setState(() { _user = user; _isLoading = false; });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    final bool isAdmin = AuthService.hasPermission(_user?['role'] ?? '', 'admin');

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: MeshGradientBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  // --- HEADER & CUSTOM TABS ---
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('Audit Trail', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: kTextDark)),
                          SizedBox(height: 4),
                          Text('Track system events and user actions', style: TextStyle(fontSize: 13, color: kTextLight)),
                        ],
                      ),
                      // Custom Segmented Control (Only for Admin)
                      if (isAdmin) _buildCustomTabBar(),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // --- CONTENT AREA (Expanded) ---
                  Expanded(
                    child: _selectedTab == 0
                        ? const MyActivityView()
                        : const AdminActivityView(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomTabBar() {
    return GlassContainer(
      height: 44,
      padding: const EdgeInsets.all(4),
      borderRadius: 22,
      surfaceOpacity: 0.5,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildTabItem(0, 'My Activity'),
          const SizedBox(width: 4),
          _buildTabItem(1, 'All Users'),
        ],
      ),
    );
  }

  Widget _buildTabItem(int index, String label) {
    final bool isActive = _selectedTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isActive ? [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 4, offset: const Offset(0, 2))] : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? kLiquidPrimary : kTextLight,
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------
// VIEW 1: MY ACTIVITY (Frontend Pagination)
// -------------------------------------------------------------------

class MyActivityView extends StatefulWidget {
  const MyActivityView({super.key});

  @override
  State<MyActivityView> createState() => _MyActivityViewState();
}

class _MyActivityViewState extends State<MyActivityView> {
  List<dynamic> _allLogs = [];
  bool _loading = true;
  int _currentPage = 0;
  final int _rowsPerPage = 7; // Adjusted for single screen fit

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _loading = true);
    try {
      // Fetch a larger set (e.g., 30 days) to handle pagination locally
      final data = await ApiService.getMyActivity(days: 30);
      if (data != null && data is Map && data.containsKey('logs')) {
        if (mounted) setState(() => _allLogs = data['logs'] ?? []);
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PaginatedListFrame(
      isLoading: _loading,
      totalItems: _allLogs.length,
      currentPage: _currentPage,
      rowsPerPage: _rowsPerPage,
      onPageChanged: (page) => setState(() => _currentPage = page),
      isEmpty: _allLogs.isEmpty,
      header: _buildTableHeader(),
      itemBuilder: (index) {
        // Calculate the correct index in the master list based on pagination
        final dataIndex = (_currentPage * _rowsPerPage) + index;
        if (dataIndex >= _allLogs.length) return const SizedBox();
        return _ActivityRow(activity: _allLogs[dataIndex], showUser: false);
      },
    );
  }

  Widget _buildTableHeader() {
    return _ListHeaderRow(columns: const ['Timestamp', 'Action', 'Details', 'Status']);
  }
}

// -------------------------------------------------------------------
// VIEW 2: ADMIN ACTIVITY (Frontend Pagination on Fetched Batch)
// -------------------------------------------------------------------

class AdminActivityView extends StatefulWidget {
  const AdminActivityView({super.key});

  @override
  State<AdminActivityView> createState() => _AdminActivityViewState();
}

class _AdminActivityViewState extends State<AdminActivityView> {
  List<dynamic> _allLogs = []; // Stores the batch fetched
  List<dynamic> _filteredLogs = []; // Stores logs after frontend filter
  List<dynamic> _users = [];
  bool _loading = true;

  // Frontend Pagination
  int _currentPage = 0;
  final int _rowsPerPage = 7; // Slightly less rows to fit filters

  // Filters
  int? _selectedUserId;
  String? _selectedAction;

  @override
  void initState() {
    super.initState();
    _loadInitData();
  }

  Future<void> _loadInitData() async {
    setState(() => _loading = true);
    await _fetchUsers();
    await _fetchLogs(); // Fetches a large batch
    setState(() => _loading = false);
  }

  Future<void> _fetchUsers() async {
    try {
      final users = await AuthService.getAllUsers();
      if (mounted) setState(() => _users = users);
    } catch (_) {}
  }

  Future<void> _fetchLogs() async {
    try {
      final token = await AuthService.getToken();
      if (token == null) return;
      // Fetch a large batch (e.g., 200) to allow frontend filtering/pagination demo
      final response = await http.get(Uri.parse('http://localhost:8000/api/audit/all?limit=200&offset=0'), headers: {'Authorization': 'Bearer $token'});
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            _allLogs = data['logs'] ?? [];
            _applyFilters(); // Initial filter apply
          });
        }
      }
    } catch (_) {}
  }

  void _applyFilters() {
    setState(() {
      _filteredLogs = _allLogs.where((log) {
        bool userMatch = _selectedUserId == null || log['user_id'] == _selectedUserId;
        bool actionMatch = _selectedAction == null || (log['action']?.toString().toLowerCase().contains(_selectedAction!) ?? false);
        return userMatch && actionMatch;
      }).toList();
      _currentPage = 0; // Reset pagination
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Controls (Stats + Filters)
        SizedBox(
          height: 80, // Compact height
          child: Row(
            children: [
              Expanded(flex: 3, child: _buildStatCard('Total Logs', '${_allLogs.length}', Icons.list_alt_rounded, Colors.blue)),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: _buildStatCard('Users', '${_users.length}', Icons.people_outline_rounded, Colors.purple)),
              const SizedBox(width: 16),
              Expanded(
                flex: 6,
                child: GlassContainer(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  surfaceOpacity: 0.6,
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildDropdown('User', _selectedUserId, _users.map((u) => DropdownMenuItem<int>(value: u['id'], child: Text(u['username']))).toList(), (v) {
                          _selectedUserId = v; _applyFilters();
                        }),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildDropdown('Action', _selectedAction, ['Login', 'Logout', 'Create'].map((a) => DropdownMenuItem(value: a.toLowerCase(), child: Text(a))).toList(), (v) {
                          _selectedAction = v; _applyFilters();
                        }),
                      ),
                      const SizedBox(width: 8),
                      IconButton(onPressed: () { _selectedUserId=null; _selectedAction=null; _applyFilters(); }, icon: Icon(Icons.refresh_rounded, size: 20, color: kTextLight.withOpacity(0.6))),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // List + Pagination
        Expanded(
          child: _PaginatedListFrame(
            isLoading: _loading,
            totalItems: _filteredLogs.length,
            currentPage: _currentPage,
            rowsPerPage: _rowsPerPage,
            onPageChanged: (page) => setState(() => _currentPage = page),
            isEmpty: _filteredLogs.isEmpty,
            header: _ListHeaderRow(columns: const ['User', 'Action', 'Timestamp', 'Status']),
            itemBuilder: (index) {
              final dataIndex = (_currentPage * _rowsPerPage) + index;
              if (dataIndex >= _filteredLogs.length) return const SizedBox();
              return _ActivityRow(activity: _filteredLogs[dataIndex], showUser: true);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      surfaceOpacity: 0.6,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 11, color: kTextLight)),
              Icon(icon, size: 16, color: color.withOpacity(0.8)),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kTextDark)),
        ],
      ),
    );
  }

  Widget _buildDropdown<T>(String hint, T? value, List<DropdownMenuItem<T>> items, Function(T?) onChanged) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        hint: Text(hint, style: const TextStyle(fontSize: 12, color: kTextLight)),
        items: items,
        onChanged: onChanged,
        isExpanded: true,
        style: const TextStyle(fontSize: 12, color: kTextDark, fontWeight: FontWeight.w500),
        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: kTextLight),
        dropdownColor: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}

// -------------------------------------------------------------------
// SHARED WIDGETS (The "Frame" for Pagination)
// -------------------------------------------------------------------

class _PaginatedListFrame extends StatelessWidget {
  final bool isLoading;
  final int totalItems;
  final int currentPage;
  final int rowsPerPage;
  final Function(int) onPageChanged;
  final bool isEmpty;
  final Widget header;
  final Widget Function(int) itemBuilder;

  const _PaginatedListFrame({
    required this.isLoading,
    required this.totalItems,
    required this.currentPage,
    required this.rowsPerPage,
    required this.onPageChanged,
    required this.isEmpty,
    required this.header,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final totalPages = (totalItems / rowsPerPage).ceil();
    final startItem = currentPage * rowsPerPage;
    final endItem = (startItem + rowsPerPage > totalItems) ? totalItems : startItem + rowsPerPage;

    // Calculate how many items to show on THIS page
    final itemCountCurrentPage = (currentPage < totalPages - 1) ? rowsPerPage : (totalItems - (currentPage * rowsPerPage));

    return GlassContainer(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // 1. Fixed Header
          header,

          // 2. Scrollable Rows (Expanded)
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : isEmpty
                ? Center(child: Text("No records found", style: TextStyle(color: kTextLight.withOpacity(0.5))))
                : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: itemCountCurrentPage,
              separatorBuilder: (_, __) => Divider(height: 1, color: kTextLight.withOpacity(0.1)),
              itemBuilder: (ctx, idx) => itemBuilder(idx),
            ),
          ),

          // 3. Fixed Pagination Footer
          if (!isLoading && !isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: kTextLight.withOpacity(0.1)))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Showing ${startItem + 1} - $endItem of $totalItems', style: const TextStyle(fontSize: 11, color: kTextLight)),
                  Row(
                    children: [
                      IconButton(
                        onPressed: currentPage > 0 ? () => onPageChanged(currentPage - 1) : null,
                        icon: const Icon(Icons.chevron_left_rounded, size: 20),
                        padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                        color: kTextDark, disabledColor: kTextLight.withOpacity(0.3),
                      ),
                      const SizedBox(width: 12),
                      Text('${currentPage + 1} / ${totalPages == 0 ? 1 : totalPages}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: kTextDark)),
                      const SizedBox(width: 12),
                      IconButton(
                        onPressed: currentPage < totalPages - 1 ? () => onPageChanged(currentPage + 1) : null,
                        icon: const Icon(Icons.chevron_right_rounded, size: 20),
                        padding: EdgeInsets.zero, constraints: const BoxConstraints(),
                        color: kTextDark, disabledColor: kTextLight.withOpacity(0.3),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ListHeaderRow extends StatelessWidget {
  final List<String> columns;
  const _ListHeaderRow({required this.columns});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: kTextLight.withOpacity(0.2)))),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(columns[0], style: _headerStyle)),
          Expanded(flex: 3, child: Text(columns[1], style: _headerStyle)),
          Expanded(flex: 2, child: Text(columns[2], style: _headerStyle)),
          Expanded(flex: 1, child: Text(columns[3], style: _headerStyle, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
  TextStyle get _headerStyle => TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kTextDark.withOpacity(0.6));
}

class _ActivityRow extends StatelessWidget {
  final Map<String, dynamic> activity;
  final bool showUser;

  const _ActivityRow({required this.activity, this.showUser = false});

  @override
  Widget build(BuildContext context) {
    final action = activity['action'] ?? 'Unknown';
    final timestamp = activity['timestamp'] != null ? DateFormat('MMM dd, HH:mm').format(DateTime.parse(activity['timestamp'])) : '-';
    final status = activity['status'] ?? 'Success';
    final isSuccess = status.toString().toLowerCase() == 'success';

    // Column Data Mapping based on View
    final col1 = showUser ? (activity['username'] ?? 'User ${activity['user_id']}') : timestamp;
    final col2 = showUser ? action : action;
    // For User view: Col 2 is Action. For Admin: Col 2 is Action.
    // Wait, let's align with header.
    // User View Header: Timestamp, Action, Details, Status
    // Admin View Header: User, Action, Timestamp, Status

    final displayCol1 = showUser ? (activity['username'] ?? 'ID:${activity['user_id']}') : timestamp;
    // Action column is same for both (col 2)
    final displayCol3 = showUser ? timestamp : (activity['details'] ?? activity['ip_address'] ?? '-');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10), // Compact row
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(displayCol1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kTextDark))),
          Expanded(
            flex: 3,
            child: Row(
              children: [
                Icon(_getActionIcon(action), size: 14, color: kLiquidPrimary.withOpacity(0.7)),
                const SizedBox(width: 6),
                Text(action, style: const TextStyle(fontSize: 12, color: kTextDark)),
              ],
            ),
          ),
          Expanded(flex: 2, child: Text(displayCol3, style: const TextStyle(fontSize: 11, color: kTextLight), overflow: TextOverflow.ellipsis)),
          Expanded(
            flex: 1,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isSuccess ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10), // Pill shape
                  border: Border.all(color: isSuccess ? Colors.green.withOpacity(0.2) : Colors.red.withOpacity(0.2)),
                ),
                child: Text(
                  status.toString().toUpperCase(),
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: isSuccess ? Colors.green.shade700 : Colors.red.shade700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _getActionIcon(String action) {
    final a = action.toLowerCase();
    if (a.contains('login')) return Icons.login;
    if (a.contains('logout')) return Icons.logout;
    if (a.contains('create')) return Icons.add_circle_outline;
    if (a.contains('update')) return Icons.edit_outlined;
    if (a.contains('delete')) return Icons.delete_outline;
    return Icons.circle_outlined;
  }
}
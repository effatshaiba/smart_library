import 'package:flutter/material.dart';
import 'book_catalog_admin.dart';
import 'circulation.dart';
import 'admin_profile.dart';
import 'adminnotification.dart';
import 'screens/admin/admin_fines_screen.dart';
import 'screens/admin/admin_members_screen.dart';
import 'services/app_update_service.dart';
import 'services/supabase_service.dart';
import 'services/user_session_service.dart';
import 'widgets/dark_mode_toggle_button.dart';
import 'widgets/dashboard_welcome_header.dart';

class AdminDashboard extends StatefulWidget {
  final Map<String, dynamic>? initialProfile;

  const AdminDashboard({super.key, this.initialProfile});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  String _adminName = 'Admin';
  String _adminSubtitle = 'Librarian Admin • Central Campus';
  String _initials = 'AD';

  bool _isLoadingStats = true;
  int _totalBooks = 0;
  int _totalMembers = 0;
  int _totalRequests = 0;
  double _totalFines = 0.0;

  @override
  void initState() {
    super.initState();
    final cachedProfile = widget.initialProfile ?? UserSessionService.getCachedProfile();
    _applyProfile(cachedProfile, shouldSetState: false);

    final cachedStats = SupabaseService.getCachedAdminStats();
    if (cachedStats != null) {
      _totalBooks = cachedStats.totalBooks;
      _totalMembers = cachedStats.totalMembers;
      _totalRequests = cachedStats.totalRequests;
      _totalFines = cachedStats.totalFines;
      _isLoadingStats = false;
    }

    if (cachedProfile == null) {
      _loadAdminData(forceRefresh: true);
    } else {
      _loadAdminData(forceRefresh: false);
    }
    _loadDashboardStats();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.checkForUpdate(context);
    });
  }

  void _applyProfile(
    Map<String, dynamic>? profile, {
    bool shouldSetState = true,
  }) {
    final header = UserSessionService.resolveDashboardHeader(
      profile,
      isAdmin: true,
    );
    if (shouldSetState && mounted) {
      setState(() {
        _adminName = header.name;
        _initials = header.initials;
        _adminSubtitle = header.subtitle;
      });
    } else {
      _adminName = header.name;
      _initials = header.initials;
      _adminSubtitle = header.subtitle;
    }
  }

  Future<void> _loadAdminData({bool forceRefresh = true}) async {
    final profile = await UserSessionService.getCurrentUserProfile(
      forceRefresh: forceRefresh,
    );
    if (mounted) {
      _applyProfile(profile);
    }
  }

  Future<void> _loadDashboardStats() async {
    try {
      final stats = await SupabaseService.fetchAdminDashboardStats();
      if (!mounted) return;
      setState(() {
        _totalBooks = stats.totalBooks;
        _totalMembers = stats.totalMembers;
        _totalRequests = stats.totalRequests;
        _totalFines = stats.totalFines;
        _isLoadingStats = false;
      });
    } catch (e) {
      debugPrint('AdminDashboard stats error: $e');
      if (mounted) {
        setState(() => _isLoadingStats = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        automaticallyImplyLeading: false, // Root screen - no back button
        title: Text(
          'SMART LIBRARY\nADMIN DASHBOARD',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
          ),
        ),
        backgroundColor: isDark ? null : Colors.white,
        actions: [
          const DarkModeToggleButton(),
          IconButton(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_outlined, color: Colors.grey),
                if (_totalRequests > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        '$_totalRequests',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminNotificationScreen()),
              );
              _loadDashboardStats();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            _loadAdminData(),
            _loadDashboardStats(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Dynamic Reusable Welcome Header Card
              DashboardWelcomeHeader(
                name: _adminName,
                fallbackName: 'Admin',
                subtitle: _adminSubtitle,
                initials: _initials,
                fallbackInitials: 'AD',
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const AdminProfileScreen()),
                  );
                  // Refresh profile data if updated in profile screen
                  _loadAdminData();
                },
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.5,
                children: [
                  _buildStatCard(
                    context,
                    'Total Books',
                    _isLoadingStats ? '...' : '$_totalBooks',
                    Icons.book,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const BookCatalogScreen()),
                      );
                      _loadDashboardStats();
                    },
                  ),
                  _buildStatCard(
                    context,
                    'Members',
                    _isLoadingStats ? '...' : '$_totalMembers',
                    Icons.people,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const AdminMembersScreen()),
                      );
                      _loadDashboardStats();
                    },
                  ),
                  _buildStatCard(
                    context,
                    'Requests',
                    _isLoadingStats ? '...' : '$_totalRequests',
                    Icons.assignment,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const AdminNotificationScreen()),
                      );
                      _loadDashboardStats();
                    },
                  ),
                  _buildStatCard(
                    context,
                    'Fines',
                    _isLoadingStats ? '...' : '\$${_totalFines.toStringAsFixed(2)}',
                    Icons.money,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const AdminFinesScreen()),
                      );
                      _loadDashboardStats();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 0,
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) async {
          if (index == 1) { // Books (Catalog page)
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const BookCatalogScreen()),
            );
            _loadDashboardStats();
          } else if (index == 2) { // Circulation page
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const CirculationScreen()),
            );
            _loadDashboardStats();
          } else if (index == 3) { // Alerts / Notifications
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminNotificationScreen()),
            );
            _loadDashboardStats();
          } else if (index == 4) { // Admin Profile page
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminProfileScreen()),
            );
            _loadAdminData();
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: 'Books'),
          BottomNavigationBarItem(icon: Icon(Icons.swap_horiz), label: 'Circulation'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String title,
    String count,
    IconData icon, {
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  icon,
                  size: 16,
                  color: isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(count, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

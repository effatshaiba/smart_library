import 'package:flutter/material.dart';
import 'book_catalog_admin.dart';
import 'circulation.dart';
import 'admin_profile.dart';
import 'placeholder_screen.dart';
import 'screens/shared/notifications_screen.dart';
import 'services/user_session_service.dart';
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

  @override
  void initState() {
    super.initState();
    _applyProfile(
      widget.initialProfile ?? UserSessionService.getCachedProfile(),
      shouldSetState: false,
    );
    _loadAdminData();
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

  Future<void> _loadAdminData() async {
    final profile = await UserSessionService.getCurrentUserProfile();
    if (mounted) {
      _applyProfile(profile);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue.shade50,
      appBar: AppBar(
        automaticallyImplyLeading: false, // Root screen - no back button
        title: Text(
          'SMART LIBRARY\nADMIN DASHBOARD',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.blue.shade900,
          ),
        ),
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.dark_mode_outlined, color: Colors.grey),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const PlaceholderScreen(title: 'Dark Mode Settings')),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.notifications_outlined, color: Colors.grey),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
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
                _buildStatCard(context, 'Total Books', '14.8k', Icons.book),
                _buildStatCard(context, 'Members', '3,412', Icons.people),
                _buildStatCard(context, 'Requests', '19', Icons.assignment),
                _buildStatCard(context, 'Fines', '\$428.50', Icons.money),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 0,
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) async {
          if (index == 1) { // Books (Catalog page)
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const BookCatalogScreen()),
            );
          } else if (index == 2) { // Circulation page
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const CirculationScreen()),
            );
          } else if (index == 3) { // Alerts / Notifications
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const NotificationsScreen()),
            );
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

  Widget _buildStatCard(BuildContext context, String title, String count, IconData icon) {
    return InkWell(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (context) => PlaceholderScreen(title: title)));
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                Icon(icon, size: 16, color: Colors.blue.shade700),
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

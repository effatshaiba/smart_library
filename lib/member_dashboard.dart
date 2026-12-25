import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'member_book_catalog.dart';
import 'member_borrowing_history.dart';
import 'member_fines_screen.dart';
import 'member_profile.dart';
import 'member_requests_screen.dart';
import 'membernotification.dart';
import 'services/app_update_service.dart';
import 'services/supabase_service.dart';
import 'services/user_session_service.dart';
import 'widgets/dark_mode_toggle_button.dart';
import 'widgets/dashboard_welcome_header.dart';

class MemberDashboardScreen extends StatefulWidget {
  final Map<String, dynamic>? initialProfile;

  const MemberDashboardScreen({super.key, this.initialProfile});

  @override
  State<MemberDashboardScreen> createState() => _MemberDashboardScreenState();
}

class _MemberDashboardScreenState extends State<MemberDashboardScreen> {
  String _memberName = 'Member';
  String _memberSubtitle = 'Member • Active';
  String _initials = 'MB';

  bool _isLoading = true;
  bool _isRequestingRenewal = false;
  String? _loadError;
  List<Map<String, dynamic>> _activeLoans = [];
  int _borrowedCount = 0;
  int _pendingRequests = 0;
  int _readyReservations = 0;
  double _outstandingFines = 0.0;

  @override
  void initState() {
    super.initState();
    final cachedDash = SupabaseService.getCachedMemberDashboard();
    if (cachedDash != null) {
      _applyProfile(
        cachedDash.profile ?? widget.initialProfile ?? UserSessionService.getCachedProfile(),
        shouldSetState: false,
      );
      _activeLoans = cachedDash.activeLoans;
      final fallbackBorrowed = int.tryParse(
            (cachedDash.profile?['borrowed_now'] ?? cachedDash.profile?['borrowedNow'] ?? '0')
                .toString(),
          ) ??
          0;
      _borrowedCount = cachedDash.activeLoans.isNotEmpty
          ? cachedDash.activeLoans.length
          : fallbackBorrowed;
      _pendingRequests = cachedDash.pendingRequests;
      _readyReservations = cachedDash.readyReservations;
      _outstandingFines = cachedDash.outstandingFines;
      _isLoading = false;
    } else {
      _applyProfile(
        widget.initialProfile ?? UserSessionService.getCachedProfile(),
        shouldSetState: false,
      );
    }
    _loadMemberData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.checkForUpdate(context);
    });
  }

  void _applyProfile(
    Map<String, dynamic>? profile, {
    bool shouldSetState = true,
  }) {
    final normalized = profile == null
        ? null
        : <String, dynamic>{
            ...profile,
            if ((profile['full_name'] ?? '').toString().trim().isNotEmpty &&
                (profile['fullName'] ?? '').toString().trim().isEmpty)
              'fullName': profile['full_name'],
            if ((profile['student_id'] ?? '').toString().trim().isNotEmpty &&
                (profile['studentId'] ?? '').toString().trim().isEmpty)
              'studentId': profile['student_id'],
          };
    final header = UserSessionService.resolveDashboardHeader(
      normalized,
      isAdmin: false,
    );
    if (shouldSetState && mounted) {
      setState(() {
        _memberName = header.name;
        _initials = header.initials;
        _memberSubtitle = header.subtitle;
      });
    } else {
      _memberName = header.name;
      _initials = header.initials;
      _memberSubtitle = header.subtitle;
    }
  }

  Future<void> _loadMemberData() async {
    if (mounted) {
      setState(() {
        _loadError = null;
      });
    }

    try {
      final user = FirebaseAuth.instance.currentUser;
      final result = await SupabaseService.fetchMemberDashboardData(
        uid: user?.uid,
        email: user?.email,
      );

      if (!mounted) return;

      final profile = result.profile;
      if (profile != null) {
        _applyProfile(profile, shouldSetState: false);
      } else {
        final fallback = await UserSessionService.getCurrentUserProfile(
          forceRefresh: false,
        );
        if (!mounted) return;
        _applyProfile(fallback, shouldSetState: false);
      }

      final fallbackBorrowed = int.tryParse(
            (profile?['borrowed_now'] ?? profile?['borrowedNow'] ?? '0').toString(),
          ) ??
          0;

      setState(() {
        _activeLoans = result.activeLoans;
        _borrowedCount = result.activeLoans.isNotEmpty
            ? result.activeLoans.length
            : fallbackBorrowed;
        _pendingRequests = result.pendingRequests;
        _readyReservations = result.readyReservations;
        _outstandingFines = result.outstandingFines;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final errText = e.toString().toLowerCase();
      final friendly = (errText.contains('socketexception') ||
              errText.contains('failed host lookup') ||
              errText.contains('clientexception'))
          ? 'Could not reach Supabase. Check your internet connection.'
          : 'Could not load dashboard data from Supabase.';
      setState(() {
        _isLoading = false;
        _loadError = friendly;
      });
    }
  }

  Future<void> _requestRenewal(Map<String, dynamic> loan) async {
    if (_isRequestingRenewal) return;
    setState(() => _isRequestingRenewal = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      await SupabaseService.submitRenewalRequest(
        uid: user?.uid,
        email: user?.email,
        loan: loan,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Renewal request sent to admin!'),
          backgroundColor: Colors.green,
        ),
      );
      _loadMemberData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isRequestingRenewal = false);
      }
    }
  }

  String _readLoanField(Map<String, dynamic> loan, List<String> keys, {String fallback = ''}) {
    for (final key in keys) {
      final value = loan[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return fallback;
  }

  DateTime? _parseDueDate(Map<String, dynamic> loan) {
    final raw = _readLoanField(loan, ['due_date', 'dueDate', 'return_date', 'returnDate']);
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  int _dueSoonCount() {
    final now = DateTime.now();
    int count = 0;
    for (final loan in _activeLoans) {
      final due = _parseDueDate(loan);
      if (due != null && due.difference(now).inDays <= 3) {
        count++;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        automaticallyImplyLeading: false, // Root screen - no back button
        title: Row(
          children: [
            Icon(Icons.local_library, color: Colors.blue.shade700, size: 24),
            const SizedBox(width: 8),
            Text(
              'SMART LIBRARY',
              style: TextStyle(
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        backgroundColor: isDark ? null : Colors.white,
        elevation: 0,
        actions: [
          const DarkModeToggleButton(),
          IconButton(
            icon: Icon(Icons.notifications_none, color: Colors.red.shade400, size: 22),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MemberNotificationScreen()),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadMemberData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_loadError != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _loadError!,
                                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadMemberData,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),

                    // Dynamic Welcome Profile Card (no scan button)
                    DashboardWelcomeHeader(
                      name: _memberName,
                      fallbackName: 'Member',
                      subtitle: _memberSubtitle,
                      initials: _initials,
                      fallbackInitials: 'MB',
                      showActiveIndicator: true,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const MemberProfileScreen()),
                        );
                        _loadMemberData();
                      },
                    ),
                    const SizedBox(height: 16),

                    // Upcoming Due Date Banner (shown when there is an active loan)
                    if (_activeLoans.isNotEmpty) ...[
                      _buildUpcomingDueBanner(isDark, _activeLoans.first),
                      const SizedBox(height: 16),
                    ],

                    // Grid Stats Cards
                    GridView.count(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.5,
                      children: [
                        _buildStatCard(
                          'Borrowed Books',
                          '$_borrowedCount Active',
                          _dueSoonCount() > 0
                              ? '${_dueSoonCount()} due soon'
                              : 'All on schedule',
                          Icons.menu_book,
                          Colors.blue.shade700,
                          _dueSoonCount() > 0,
                          isDark: isDark,
                          onTap: () {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberHistoryScreen()));
                          },
                        ),
                        _buildStatCard(
                          'My Requests',
                          '$_pendingRequests Pending',
                          _pendingRequests > 0 ? 'In retrieval queue' : 'No pending requests',
                          Icons.assignment_outlined,
                          Colors.blue.shade700,
                          false,
                          isDark: isDark,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const MemberRequestsScreen(initialFilter: 'Pending'),
                              ),
                            );
                            _loadMemberData();
                          },
                        ),
                        _buildStatCard(
                          'Reservations',
                          '$_readyReservations Ready',
                          _readyReservations > 0 ? 'Ready for pickup' : 'None ready yet',
                          Icons.bookmark_border,
                          Colors.blue.shade700,
                          false,
                          isDark: isDark,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const MemberRequestsScreen(initialFilter: 'Ready'),
                              ),
                            );
                            _loadMemberData();
                          },
                        ),
                        _buildStatCard(
                          'Outstanding Fines',
                          '৳${_outstandingFines.toStringAsFixed(2)}',
                          _outstandingFines <= 0 ? 'Account Clear' : 'Payment Due',
                          Icons.account_balance_wallet_outlined,
                          _outstandingFines <= 0 ? Colors.green : Colors.redAccent,
                          _outstandingFines > 0,
                          isClear: _outstandingFines <= 0,
                          isDark: isDark,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MemberFinesScreen()),
                            );
                            _loadMemberData();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // My Current Loans Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'My Current Loans',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(color: Colors.blue.shade100, shape: BoxShape.circle),
                                child: Text(
                                  '$_borrowedCount',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue.shade900),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MemberHistoryScreen()),
                            );
                          },
                          child: Text(
                            'View All>',
                            style: TextStyle(color: Colors.blue.shade700, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_activeLoans.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: isDark ? Theme.of(context).cardColor : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.menu_book_outlined, size: 32, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            Text(
                              'No active loans right now',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Browse the catalog to borrow a book.',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      )
                    else
                      ..._activeLoans.map((loan) => _buildLoanCard(isDark, loan)),
                    const SizedBox(height: 20),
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
          if (index == 1) { // Catalog
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberCatalogScreen()));
          } else if (index == 2) { // My Books / History
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberHistoryScreen()));
          } else if (index == 3) { // Alerts
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberNotificationScreen()));
          } else if (index == 4) { // Profile
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberProfileScreen()));
            _loadMemberData();
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Catalog'),
          BottomNavigationBarItem(icon: Icon(Icons.book_outlined), label: 'My Books'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildUpcomingDueBanner(bool isDark, Map<String, dynamic> loan) {
    final title = _readLoanField(loan, ['book_title', 'title', 'bookName'], fallback: 'Borrowed Book');
    final dueDate = _parseDueDate(loan);
    final daysLeft = dueDate?.difference(DateTime.now()).inDays;
    final dueLabel = daysLeft == null
        ? 'Active Loan'
        : daysLeft < 0
            ? 'Overdue'
            : '$daysLeft Days Left';
    final dueDateStr = dueDate != null
        ? 'Return or extend by ${dueDate.year}-${dueDate.month.toString().padLeft(2, '0')}-${dueDate.day.toString().padLeft(2, '0')}'
        : 'Check due date in My Books';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).cardColor : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.hourglass_bottom, color: Colors.blue.shade700),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'UPCOMING DUE DATE',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey.shade600),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        dueLabel,
                        style: const TextStyle(color: Colors.red, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                  ),
                ),
                Text(
                  dueDateStr,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _isRequestingRenewal ? null : () => _requestRenewal(loan),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            child: Text(
              _isRequestingRenewal ? 'Sending...' : 'Renew',
              style: const TextStyle(fontSize: 12, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoanCard(bool isDark, Map<String, dynamic> loan) {
    final title = _readLoanField(loan, ['book_title', 'title', 'bookName'], fallback: 'Borrowed Book');
    final author = _readLoanField(loan, ['author', 'book_author'], fallback: 'Library Collection');
    final callNumber = _readLoanField(loan, ['call_number', 'shelf_number', 'isbn']);
    final dueDate = _parseDueDate(loan);
    final dueText = dueDate != null
        ? 'Due ${dueDate.month}/${dueDate.day}/${dueDate.year}'
        : 'Active';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).cardColor : Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 70,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.book, color: Colors.grey.shade400),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                      ),
                    ),
                    Text(
                      author,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            dueText,
                            style: const TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (callNumber.isNotEmpty)
                          Text(
                            'Call: $callNumber',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.grey.shade500, fontSize: 10),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Status: Borrowed',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _isRequestingRenewal ? null : () => _requestRenewal(loan),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade100,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(
                  _isRequestingRenewal ? 'Sending...' : 'Renew',
                  style: TextStyle(color: Colors.blue.shade800, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color iconColor,
    bool hasAlert, {
    bool isClear = false,
    bool isDark = false,
    VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          borderRadius: BorderRadius.circular(16),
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
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(icon, size: 16, color: iconColor),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                if (hasAlert)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                  ),
                if (hasAlert) const SizedBox(width: 4),
                if (isClear)
                  const Icon(Icons.check_circle, size: 12, color: Colors.green),
                if (isClear) const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    subtitle,
                    style: TextStyle(
                      color: isClear ? Colors.green : Colors.grey.shade600,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

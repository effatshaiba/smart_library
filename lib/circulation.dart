import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'admin_dashboard.dart';
import 'admin_profile.dart';
import 'adminnotification.dart';
import 'book_catalog_admin.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class CirculationScreen extends StatefulWidget {
  const CirculationScreen({super.key});

  @override
  State<CirculationScreen> createState() => _CirculationScreenState();
}

class _CirculationScreenState extends State<CirculationScreen> {
  int _selectedTab = 0; // 0 = Issue Book, 1 = Return Book, 2 = Requests

  bool _isLoading = true;
  String? _error;

  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _books = [];
  List<Map<String, dynamic>> _borrowRecords = [];
  List<Map<String, dynamic>> _requests = [];

  Map<String, dynamic>? _selectedMember;
  Map<String, dynamic>? _selectedBook;
  DateTime _issueDate = DateTime.now();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 14));

  bool _isIssuing = false;
  final Set<String> _processingIds = {};
  final TextEditingController _returnSearchController = TextEditingController();
  String _returnSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadCirculationData();
  }

  @override
  void dispose() {
    _returnSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadCirculationData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final results = await Future.wait([
        SupabaseService.fetchMembers(),
        SupabaseService.fetchBooks(),
        SupabaseService.fetchAllBorrowRecords(),
        SupabaseService.fetchAdminRequests(),
      ]);

      if (!mounted) return;
      setState(() {
        _members = results[0];
        _books = results[1];
        _borrowRecords = results[2];
        _requests = results[3];

        if (_selectedMember == null && _members.isNotEmpty) {
          _selectedMember = _members.first;
        }
        if (_selectedBook == null && _books.isNotEmpty) {
          _selectedBook = _books.first;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final errText = e.toString().toLowerCase();
      final friendly = (errText.contains('socketexception') ||
              errText.contains('failed host lookup') ||
              errText.contains('clientexception'))
          ? 'Could not reach Supabase. Please check your internet connection.'
          : 'Could not load circulation data from Supabase.';
      setState(() {
        _isLoading = false;
        _error = friendly;
      });
    }
  }

  String _readField(
    Map<String, dynamic> row,
    List<String> keys, {
    String fallback = '',
  }) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return fallback;
  }

  int _readInt(Map<String, dynamic> row, String key, {int fallback = 0}) {
    final val = row[key];
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val != null) return int.tryParse(val.toString().trim()) ?? fallback;
    return fallback;
  }

  List<Map<String, dynamic>> get _activeBorrows {
    return _borrowRecords.where((r) {
      final status = (r['status'] ?? '').toString().toLowerCase().trim();
      return status != 'returned' && status != 'completed' && status != 'archived';
    }).toList();
  }

  List<Map<String, dynamic>> get _pendingRequests {
    return _requests.where((r) {
      final status = (r['status'] ?? 'pending').toString().toLowerCase().trim();
      return status == 'pending' || status.isEmpty || status == 'accepted' || status == 'approved';
    }).toList();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: _issueDate,
      lastDate: _issueDate.add(const Duration(days: 90)),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _showMemberPicker() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PickerSheet(
        title: 'Select Member',
        items: _members,
        searchHint: 'Search by name, email, or ID...',
        itemTitle: (m) => _readField(m, ['full_name', 'fullName', 'name'], fallback: 'Member'),
        itemSubtitle: (m) => [
          if (_readField(m, ['student_id', 'studentId']).isNotEmpty)
            'ID: ${_readField(m, ['student_id', 'studentId'])}',
          if (_readField(m, ['email']).isNotEmpty) _readField(m, ['email']),
        ].join(' • '),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedMember = picked);
    }
  }

  Future<void> _showBookPicker() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PickerSheet(
        title: 'Select Book',
        items: _books,
        searchHint: 'Search by title, author, or ISBN...',
        itemTitle: (b) => _readField(b, ['title'], fallback: 'Book'),
        itemSubtitle: (b) {
          final avail = _readInt(b, 'available_copies');
          final author = _readField(b, ['author']);
          return '$author • Available: $avail';
        },
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedBook = picked);
    }
  }

  Future<void> _confirmIssue() async {
    final member = _selectedMember;
    final book = _selectedBook;
    if (member == null || book == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select both a member and a book.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final available = _readInt(book, 'available_copies');
    if (available <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No available copies left for this book.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isIssuing = true);

    try {
      await SupabaseService.issueBookToMember(
        member: member,
        book: book,
        dueDate: _dueDate,
      );

      if (!mounted) return;
      final bookTitle = _readField(book, ['title'], fallback: 'Book');
      final memberName = _readField(member, ['full_name', 'fullName', 'name'], fallback: 'Member');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Issued "$bookTitle" to $memberName!'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadCirculationData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to issue book: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isIssuing = false);
      }
    }
  }

  Future<void> _markReturned(Map<String, dynamic> loan) async {
    final idKey = (loan['id'] ?? '').toString();
    setState(() => _processingIds.add(idKey));

    try {
      await SupabaseService.returnBookFromMember(loan);
      if (!mounted) return;
      final title = _readField(loan, ['book_title', 'title'], fallback: 'Book');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Returned "$title"! Member & stock updated.'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadCirculationData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to return book: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(idKey));
      }
    }
  }

  Future<void> _renewLoanByAdmin(Map<String, dynamic> loan) async {
    final loanId = loan['id'];
    if (loanId == null) return;
    final idKey = loanId.toString();
    setState(() => _processingIds.add(idKey));

    try {
      final rawDue = _readField(loan, ['due_date', 'dueDate']);
      final currentDue = DateTime.tryParse(rawDue) ?? DateTime.now();
      final newDue = await SupabaseService.renewMemberLoan(
        table: 'borrow_records',
        loanId: loanId,
        currentDueDate: currentDue,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Renewed! New due date: ${DateFormat('dd MMM yyyy').format(newDue)}',
          ),
          backgroundColor: Colors.green,
        ),
      );
      await _loadCirculationData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to renew: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(idKey));
      }
    }
  }

  Future<void> _issueFromRequest(Map<String, dynamic> req) async {
    final reqEmail = _readField(req, ['email']).toLowerCase();
    final reqMemberId = _readField(req, ['member_id']);
    final reqBookId = _readField(req, ['book_id']);
    final reqTitle = _readField(req, ['book_title']).toLowerCase();

    Map<String, dynamic>? matchedMember;
    for (final m in _members) {
      if (reqMemberId.isNotEmpty && m['id']?.toString() == reqMemberId) {
        matchedMember = m;
        break;
      }
      if (reqEmail.isNotEmpty && _readField(m, ['email']).toLowerCase() == reqEmail) {
        matchedMember = m;
        break;
      }
    }

    Map<String, dynamic>? matchedBook;
    for (final b in _books) {
      if (reqBookId.isNotEmpty && b['id']?.toString() == reqBookId) {
        matchedBook = b;
        break;
      }
      if (reqTitle.isNotEmpty && _readField(b, ['title']).toLowerCase() == reqTitle) {
        matchedBook = b;
        break;
      }
    }

    if (matchedMember == null || matchedBook == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not match member or book automatically. Select them in Issue Book tab.'),
          backgroundColor: Colors.orange,
        ),
      );
      setState(() => _selectedTab = 0);
      return;
    }

    final idKey = (req['id'] ?? '').toString();
    setState(() => _processingIds.add(idKey));
    try {
      await SupabaseService.issueBookToMember(
        member: matchedMember,
        book: matchedBook,
        dueDate: DateTime.now().add(const Duration(days: 14)),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Issued "${_readField(matchedBook, ['title'])}"!'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadCirculationData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to issue book: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(idKey));
      }
    }
  }

  Future<void> _renewLoanByAdmin(Map<String, dynamic> loan) async {
    final loanId = loan['id'];
    if (loanId == null) return;
    final idKey = loanId.toString();
    setState(() => _processingIds.add(idKey));

    try {
      final rawDue = _readField(loan, ['due_date', 'dueDate']);
      final currentDue = DateTime.tryParse(rawDue) ?? DateTime.now();
      final newDue = await SupabaseService.renewMemberLoan(
        table: 'borrow_records',
        loanId: loanId,
        currentDueDate: currentDue,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Renewed! New due date: ${DateFormat('dd MMM yyyy').format(newDue)}',
          ),
          backgroundColor: Colors.green,
        ),
      );
      await _loadCirculationData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to renew: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(idKey));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingReqCount = _requests
        .where((r) => (r['status'] ?? '').toString().toLowerCase().trim() == 'pending')
        .length;

    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
          ),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SMART LIBRARY',
              style: TextStyle(
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text(
              'CIRCULATION DESK',
              style: TextStyle(color: Colors.grey, fontSize: 10),
            ),
          ],
        ),
        backgroundColor: isDark ? null : Colors.white,
        iconTheme: IconThemeData(
          color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadCirculationData,
          ),
          const DarkModeToggleButton(),
          IconButton(
            icon: const Icon(Icons.notifications_outlined, color: Colors.red),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminNotificationScreen()),
              );
              _loadCirculationData();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadCirculationData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_error != null)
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
                                _error!,
                                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadCirculationData,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),

                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Circulation Board',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.lightBlue.shade200
                                        : Colors.blue.shade900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade100,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${_activeBorrows.length} Active',
                                  style: TextStyle(
                                    color: Colors.blue.shade700,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Tabs
                    Container(
                      decoration: BoxDecoration(
                        color: isDark ? Theme.of(context).cardColor : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          _buildTabButton('Issue Book', 0),
                          _buildTabButton('Return Book', 1),
                          _buildTabButton(
                            'Requests',
                            2,
                            badgeCount: pendingReqCount,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_selectedTab == 0) _buildIssueTab(isDark),
                    if (_selectedTab == 1) _buildReturnTab(isDark),
                    if (_selectedTab == 2) _buildRequestsTab(isDark),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 2, // Circulation selected
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          if (index == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminDashboard()),
            );
          } else if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const BookCatalogScreen()),
            );
          } else if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminNotificationScreen()),
            );
          } else if (index == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminProfileScreen()),
            );
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: 'Books'),
          BottomNavigationBarItem(icon: Icon(Icons.swap_horiz), label: 'Circulation'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildTabButton(String label, int index, {int badgeCount = 0}) {
    final selected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? Colors.blue.shade700 : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.grey.shade600,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : Colors.red.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: TextStyle(
                      color: selected ? Colors.blue.shade700 : Colors.red,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIssueTab(bool isDark) {
    final memberName = _selectedMember != null
        ? _readField(_selectedMember!, ['full_name', 'fullName', 'name'], fallback: 'Member')
        : 'Tap to select member';
    final memberMeta = _selectedMember != null
        ? [
            if (_readField(_selectedMember!, ['student_id', 'studentId']).isNotEmpty)
              'ID: ${_readField(_selectedMember!, ['student_id', 'studentId'])}',
            if (_readField(_selectedMember!, ['email']).isNotEmpty)
              _readField(_selectedMember!, ['email']),
          ].join(' • ')
        : '${_members.length} members available';

    final bookTitle = _selectedBook != null
        ? _readField(_selectedBook!, ['title'], fallback: 'Book')
        : 'Tap to select book';
    final bookAuthor = _selectedBook != null
        ? _readField(_selectedBook!, ['author'], fallback: 'Author')
        : '';
    final bookAvail = _selectedBook != null ? _readInt(_selectedBook!, 'available_copies') : 0;
    final bookShelf = _selectedBook != null
        ? _readField(_selectedBook!, ['shelf_number'], fallback: 'N/A')
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? Theme.of(context).cardColor : Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.swap_horiz, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Text(
                    'ISSUE BOOK TO MEMBER',
                    style: TextStyle(
                      color: Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Member Selector
              Text('Select Member', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
              const SizedBox(height: 6),
              InkWell(
                onTap: _members.isEmpty ? null : _showMemberPicker,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.blue.shade700,
                        child: Text(
                          memberName.isNotEmpty ? memberName[0].toUpperCase() : 'M',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              memberName,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            if (memberMeta.isNotEmpty)
                              Text(
                                memberMeta,
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Book Selector
              Text('Select Book', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
              const SizedBox(height: 6),
              InkWell(
                onTap: _books.isEmpty ? null : _showBookPicker,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.blue.shade900.withValues(alpha: 0.2) : Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? Colors.blue.shade800 : Colors.indigo.shade100,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.book, color: Colors.blue.shade700),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    bookTitle,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.lightBlue.shade100
                                          : Colors.blue.shade900,
                                    ),
                                  ),
                                ),
                                if (_selectedBook != null)
                                  Text(
                                    bookAvail > 0 ? 'In Stock ($bookAvail)' : 'Out of Stock',
                                    style: TextStyle(
                                      color: bookAvail > 0 ? Colors.green : Colors.red,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                              ],
                            ),
                            if (bookAuthor.isNotEmpty)
                              Text(
                                '$bookAuthor • Shelf: $bookShelf',
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Dates
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Issue Date', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade400),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(DateFormat('dd MMM yyyy').format(_issueDate)),
                              Icon(Icons.calendar_today, size: 16, color: Colors.blue.shade700),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Due Date (Tap to change)', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: _pickDueDate,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.blue.shade400),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  DateFormat('dd MMM yyyy').format(_dueDate),
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                Icon(Icons.edit_calendar, size: 16, color: Colors.blue.shade700),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Confirm Issue Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isIssuing ? null : _confirmIssue,
                  icon: _isIssuing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_box_outlined, color: Colors.white),
                  label: Text(
                    _isIssuing ? 'Issuing Book...' : 'Confirm Issue',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Recent Issues
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  'Recent Circulation',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.grey.shade200, shape: BoxShape.circle),
                  child: Text(
                    '${_borrowRecords.length}',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_borrowRecords.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No circulation records yet.', style: TextStyle(color: Colors.grey)),
            ),
          )
        else
          ..._borrowRecords.take(8).map((rec) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildRecentIssueCard(isDark, rec),
              )),
      ],
    );
  }

  Widget _buildReturnTab(bool isDark) {
    final active = _activeBorrows.where((loan) {
      if (_returnSearchQuery.isEmpty) return true;
      final title = _readField(loan, ['book_title', 'title']).toLowerCase();
      final email = _readField(loan, ['email']).toLowerCase();
      final studentId = _readField(loan, ['student_id']).toLowerCase();
      return title.contains(_returnSearchQuery) ||
          email.contains(_returnSearchQuery) ||
          studentId.contains(_returnSearchQuery);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _returnSearchController,
          onChanged: (val) => setState(() => _returnSearchQuery = val.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Search active loans by book or member...',
            prefixIcon: Icon(Icons.search, color: Colors.blue.shade700),
            filled: true,
            fillColor: isDark ? Theme.of(context).cardColor : Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (active.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: isDark ? Theme.of(context).cardColor : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Center(
              child: Text(
                'No active borrowed books to return.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ...active.map((loan) {
            final idKey = (loan['id'] ?? '').toString();
            final isProcessing = _processingIds.contains(idKey);
            final title = _readField(loan, ['book_title', 'title'], fallback: 'Book');
            final email = _readField(loan, ['email']);
            final studentId = _readField(loan, ['student_id']);
            final rawDue = _readField(loan, ['due_date', 'dueDate']);
            final parsedDue = DateTime.tryParse(rawDue);
            final dueStr = parsedDue != null
                ? DateFormat('dd MMM yyyy').format(parsedDue)
                : 'N/A';
            final isOverdue = parsedDue != null && parsedDue.isBefore(DateTime.now());

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              elevation: 0,
              color: isDark ? Theme.of(context).cardColor : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isOverdue ? Colors.red : Colors.blue).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.menu_book,
                        color: isOverdue ? Colors.red : Colors.blue.shade700,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (email.isNotEmpty) email,
                              if (studentId.isNotEmpty) 'ID: $studentId',
                            ].join(' • '),
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isOverdue ? 'Overdue • Due $dueStr' : 'Due: $dueStr',
                            style: TextStyle(
                              color: isOverdue ? Colors.red : Colors.blue.shade700,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          onPressed: isProcessing ? null : () => _renewLoanByAdmin(loan),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.blue.shade700,
                            side: BorderSide(color: Colors.blue.shade300),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Renew', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                        const SizedBox(width: 6),
                        ElevatedButton(
                          onPressed: isProcessing ? null : () => _markReturned(loan),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: isProcessing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Return', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildRequestsTab(bool isDark) {
    final list = _pendingRequests;
    if (list.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Text(
            'No pending or ready borrow requests.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    return Column(
      children: list.map((req) {
        final idKey = (req['id'] ?? '').toString();
        final isProcessing = _processingIds.contains(idKey);
        final title = _readField(req, ['book_title'], fallback: 'Book');
        final email = _readField(req, ['email']);
        final studentId = _readField(req, ['student_id']);
        final status = _readField(req, ['status'], fallback: 'pending').toLowerCase();

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (email.isNotEmpty) email,
                          if (studentId.isNotEmpty) 'ID: $studentId',
                        ].join(' • '),
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Status: ${status.toUpperCase()}',
                        style: TextStyle(
                          color: status == 'accepted' ? Colors.green : Colors.orange.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: isProcessing ? null : () => _issueFromRequest(req),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: isProcessing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Issue Now'),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecentIssueCard(bool isDark, Map<String, dynamic> rec) {
    final title = _readField(rec, ['book_title', 'title'], fallback: 'Book');
    final email = _readField(rec, ['email']);
    final studentId = _readField(rec, ['student_id']);
    final status = _readField(rec, ['status'], fallback: 'borrowed').toLowerCase();
    final rawDue = _readField(rec, ['due_date', 'dueDate']);
    final parsedDue = DateTime.tryParse(rawDue);
    final dueDate = parsedDue != null ? DateFormat('dd MMM').format(parsedDue) : 'N/A';
    final isReturned = status == 'returned' || status == 'completed';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).cardColor : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: isReturned ? Colors.green.shade50 : Colors.blue.shade50,
            child: Icon(
              isReturned ? Icons.check_circle_outline : Icons.book_outlined,
              color: isReturned ? Colors.green : Colors.blue.shade700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  [
                    if (email.isNotEmpty) email,
                    if (studentId.isNotEmpty) 'ID: $studentId',
                  ].join(' • '),
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                isReturned ? 'RETURNED' : 'DUE: $dueDate',
                style: TextStyle(
                  color: isReturned ? Colors.green : Colors.orange.shade700,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PickerSheet extends StatefulWidget {
  final String title;
  final List<Map<String, dynamic>> items;
  final String searchHint;
  final String Function(Map<String, dynamic>) itemTitle;
  final String Function(Map<String, dynamic>) itemSubtitle;

  const _PickerSheet({
    required this.title,
    required this.items,
    required this.searchHint,
    required this.itemTitle,
    required this.itemSubtitle,
  });

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.items.where((item) {
      if (_query.isEmpty) return true;
      final t = widget.itemTitle(item).toLowerCase();
      final s = widget.itemSubtitle(item).toLowerCase();
      return t.contains(_query) || s.contains(_query);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      expand: false,
      builder: (_, controller) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                widget.title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No matches found.'))
                    : ListView.builder(
                        controller: controller,
                        itemCount: filtered.length,
                        itemBuilder: (_, index) {
                          final item = filtered[index];
                          return ListTile(
                            title: Text(
                              widget.itemTitle(item),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(widget.itemSubtitle(item)),
                            onTap: () => Navigator.pop(context, item),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

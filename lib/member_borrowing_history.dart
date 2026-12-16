import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'member_book_catalog.dart';
import 'member_dashboard.dart';
import 'member_profile.dart';
import 'membernotification.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class MemberHistoryScreen extends StatefulWidget {
  const MemberHistoryScreen({super.key});

  @override
  State<MemberHistoryScreen> createState() => _MemberHistoryScreenState();
}

class _MemberHistoryScreenState extends State<MemberHistoryScreen> {
  static const int _maxBorrowQuota = 5;

  bool _isLoading = true;
  String? _error;
  String? _borrowTable;
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _activeLoans = [];
  List<Map<String, dynamic>> _completedLoans = [];

  bool _showActiveTab = true;
  String _selectedFilter = 'All'; // All, Due Soon, Overdue, Title A-Z
  final Set<String> _renewingIds = {};

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final user = FirebaseAuth.instance.currentUser;
      final result = await SupabaseService.fetchMemberBorrowHistory(
        uid: user?.uid,
        email: user?.email,
      );

      if (!mounted) return;

      final active = List<Map<String, dynamic>>.from(result.activeLoans);
      active.sort((a, b) {
        final aDue = _parseDate(a, ['due_date', 'dueDate', 'return_date', 'returnDate']);
        final bDue = _parseDate(b, ['due_date', 'dueDate', 'return_date', 'returnDate']);
        if (aDue != null && bDue != null) return aDue.compareTo(bDue);
        if (aDue != null) return -1;
        if (bDue != null) return 1;
        return 0;
      });

      final completed = List<Map<String, dynamic>>.from(result.completedLoans);
      completed.sort((a, b) {
        final aDate = _parseDate(a, ['returned_at', 'updated_at', 'due_date', 'created_at']);
        final bDate = _parseDate(b, ['returned_at', 'updated_at', 'due_date', 'created_at']);
        if (aDate != null && bDate != null) return bDate.compareTo(aDate);
        return 0;
      });

      setState(() {
        _profile = result.profile;
        _borrowTable = result.borrowTable;
        _activeLoans = active;
        _completedLoans = completed;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final errText = e.toString().toLowerCase();
      final friendly = (errText.contains('socketexception') ||
              errText.contains('failed host lookup') ||
              errText.contains('clientexception'))
          ? 'Could not reach Supabase. Please check your internet connection.'
          : 'Could not load borrowing history from Supabase.';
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

  DateTime? _parseDate(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final raw = row[key];
      if (raw != null && raw.toString().trim().isNotEmpty) {
        final parsed = DateTime.tryParse(raw.toString().trim());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  List<Map<String, dynamic>> get _visibleLoans {
    final source = _showActiveTab ? _activeLoans : _completedLoans;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final filtered = source.where((loan) {
      if (!_showActiveTab || _selectedFilter == 'All' || _selectedFilter == 'Title A-Z') {
        return true;
      }
      final due = _parseDate(loan, ['due_date', 'dueDate', 'return_date', 'returnDate']);
      if (due == null) return false;
      final dueDay = DateTime(due.year, due.month, due.day);
      final diff = dueDay.difference(today).inDays;
      if (_selectedFilter == 'Due Soon') return diff >= 0 && diff <= 3;
      if (_selectedFilter == 'Overdue') return diff < 0;
      return true;
    }).toList();

    if (_selectedFilter == 'Title A-Z') {
      filtered.sort((a, b) {
        final aTitle = _readField(a, ['book_title', 'title', 'bookName']).toLowerCase();
        final bTitle = _readField(b, ['book_title', 'title', 'bookName']).toLowerCase();
        return aTitle.compareTo(bTitle);
      });
    }
    return filtered;
  }

  Future<void> _renewLoan(Map<String, dynamic> loan) async {
    final loanId = loan['id'];
    final table = _borrowTable;
    if (loanId == null || table == null) return;

    final idKey = loanId.toString();
    setState(() => _renewingIds.add(idKey));

    try {
      final currentDue =
          _parseDate(loan, ['due_date', 'dueDate', 'return_date', 'returnDate']) ??
              DateTime.now();
      final newDue = await SupabaseService.renewMemberLoan(
        table: table,
        loanId: loanId,
        currentDueDate: currentDue,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Loan renewed! New last date: ${DateFormat('dd MMM yyyy').format(newDue)}',
          ),
          backgroundColor: Colors.green,
        ),
      );
      await _loadHistory();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not renew loan: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _renewingIds.remove(idKey));
      }
    }
  }

  void _showFilterSheet() {
    final options = _showActiveTab
        ? ['All', 'Due Soon', 'Overdue', 'Title A-Z']
        : ['All', 'Title A-Z'];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Filter & Sort Loans',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(),
                ...options.map((opt) {
                  final selected = _selectedFilter == opt;
                  return ListTile(
                    leading: Icon(
                      selected ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: selected ? Colors.blue.shade700 : Colors.grey,
                    ),
                    title: Text(
                      opt,
                      style: TextStyle(
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    onTap: () {
                      setState(() => _selectedFilter = opt);
                      Navigator.pop(sheetContext);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showReceiptDialog(Map<String, dynamic> loan) {
    final title = _readField(loan, ['book_title', 'title', 'bookName'], fallback: 'Book');
    final author = _readField(loan, ['author', 'book_author'], fallback: 'Library Collection');
    final borrowedAt = _parseDate(loan, ['created_at', 'borrowed_at']);
    final dueAt = _parseDate(loan, ['due_date', 'dueDate', 'return_date']);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Return Receipt'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            Text(author, style: const TextStyle(color: Colors.grey, fontSize: 13)),
            const Divider(height: 20),
            if (borrowedAt != null)
              Text('Borrowed: ${DateFormat('dd MMM yyyy').format(borrowedAt)}'),
            if (dueAt != null)
              Text('Due Date: ${DateFormat('dd MMM yyyy').format(dueAt)}'),
            const SizedBox(height: 6),
            const Text(
              'Status: Returned',
              style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showPolicyDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Library Borrowing Policy'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('• Maximum active books: $_maxBorrowQuota books at a time.'),
            SizedBox(height: 8),
            Text('• Standard loan period: 14 days.'),
            SizedBox(height: 8),
            Text('• Renewal: +7 days per renewal if no other member has reserved the book.'),
            SizedBox(height: 8),
            Text('• Please return books on or before the last return date to avoid late fines.'),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visible = _visibleLoans;
    final studentId = _readField(_profile ?? {}, ['student_id', 'studentId']);
    final activeCount = _activeLoans.length;
    final quotaRatio = (activeCount / _maxBorrowQuota).clamp(0.0, 1.0);
    final quotaPercent = (quotaRatio * 100).round();

    final earliestDue = _activeLoans.isNotEmpty
        ? _parseDate(_activeLoans.first, ['due_date', 'dueDate', 'return_date', 'returnDate'])
        : null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final hasOverdue = _activeLoans.any((loan) {
      final due = _parseDate(loan, ['due_date', 'dueDate', 'return_date', 'returnDate']);
      if (due == null) return false;
      return DateTime(due.year, due.month, due.day).isBefore(today);
    });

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
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.blue.shade900.withValues(alpha: 0.3)
                    : Colors.blue.shade100,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(
                Icons.local_library,
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
                size: 16,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'My Books',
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
          IconButton(
            icon: Icon(
              Icons.refresh,
              color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
            ),
            tooltip: 'Refresh',
            onPressed: _loadHistory,
          ),
          const DarkModeToggleButton(),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadHistory,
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
                              onPressed: _loadHistory,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),

                    // Tabs (Active Loans / Completed)
                    Container(
                      decoration: BoxDecoration(
                        color: isDark ? Theme.of(context).cardColor : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                        ),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _showActiveTab = true;
                                  _selectedFilter = 'All';
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: _showActiveTab ? Colors.blue.shade700 : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Center(
                                  child: Text(
                                    'Active Loans (${_activeLoans.length})',
                                    style: TextStyle(
                                      color: _showActiveTab
                                          ? Colors.white
                                          : Colors.grey.shade600,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _showActiveTab = false;
                                  _selectedFilter = 'All';
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                decoration: BoxDecoration(
                                  color: !_showActiveTab ? Colors.blue.shade700 : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Center(
                                  child: Text(
                                    'Completed (${_completedLoans.length})',
                                    style: TextStyle(
                                      color: !_showActiveTab
                                          ? Colors.white
                                          : Colors.grey.shade600,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Circulation Records Header & Filter
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              _showActiveTab ? 'ACTIVE BORROWED BOOKS' : 'COMPLETED LOANS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: Colors.blue.shade700,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: _showFilterSheet,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Row(
                              children: [
                                Text(
                                  _selectedFilter == 'All' ? 'Filter' : _selectedFilter,
                                  style: TextStyle(
                                    color: Colors.blue.shade700,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.tune, size: 14, color: Colors.blue.shade700),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (visible.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: isDark ? Theme.of(context).cardColor : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.menu_book_outlined, size: 36, color: Colors.grey.shade400),
                            const SizedBox(height: 10),
                            Text(
                              _showActiveTab
                                  ? 'No active borrowed books'
                                  : 'No completed loans yet',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.grey.shade200 : Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _showActiveTab
                                  ? 'Books you borrow from the library will appear here with their last return date.'
                                  : 'Returned books will appear here.',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else
                      ...visible.map((loan) {
                        final title = _readField(
                          loan,
                          ['book_title', 'title', 'bookName'],
                          fallback: 'Borrowed Book',
                        );
                        final author = _readField(
                          loan,
                          ['author', 'book_author'],
                          fallback: 'Library Collection',
                        );
                        final shelf = _readField(
                          loan,
                          ['call_number', 'shelf_number', 'isbn'],
                          fallback: 'Main Library',
                        );
                        final due = _parseDate(
                          loan,
                          ['due_date', 'dueDate', 'return_date', 'returnDate'],
                        );
                        final lastDateStr = due != null
                            ? DateFormat('dd MMM yyyy').format(due)
                            : 'Not set';

                        if (_showActiveTab) {
                          final daysLeft = due != null
                              ? DateTime(due.year, due.month, due.day)
                                  .difference(today)
                                  .inDays
                              : null;

                          final bool isOverdue = daysLeft != null && daysLeft < 0;
                          final bool isDueSoon = daysLeft != null && daysLeft <= 2 && daysLeft >= 0;
                          final String badgeText = daysLeft == null
                              ? 'Borrowed'
                              : isOverdue
                                  ? 'Overdue (${daysLeft.abs()}d)'
                                  : daysLeft == 0
                                      ? 'Due Today'
                                      : 'Due in $daysLeft days';

                          final Color badgeBg = isOverdue
                              ? Colors.red.shade50
                              : isDueSoon
                                  ? Colors.orange.shade50
                                  : Colors.blue.shade50;
                          final Color badgeColor = isOverdue
                              ? Colors.red
                              : isDueSoon
                                  ? Colors.orange.shade800
                                  : Colors.blue.shade700;

                          final idKey = (loan['id'] ?? '').toString();
                          final isRenewing = _renewingIds.contains(idKey);

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildLoanCard(
                              isDark: isDark,
                              shelf: shelf,
                              title: title,
                              author: author,
                              statusWidget: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  badgeText,
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              dateText: 'Last Date: $lastDateStr',
                              actionWidget: ElevatedButton(
                                onPressed: isRenewing ? null : () => _renewLoan(loan),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue.shade50,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: isRenewing
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Text(
                                        'Renew',
                                        style: TextStyle(
                                          color: Colors.blue.shade800,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                              ),
                            ),
                          );
                        } else {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildLoanCard(
                              isDark: isDark,
                              shelf: shelf,
                              title: title,
                              author: author,
                              statusWidget: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Returned',
                                  style: TextStyle(
                                    color: Colors.green.shade700,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              dateText: due != null ? 'Due was $lastDateStr' : '',
                              actionWidget: InkWell(
                                onTap: () => _showReceiptDialog(loan),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.receipt_long_outlined,
                                        size: 18,
                                        color: Colors.blue.shade700,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Receipt',
                                        style: TextStyle(
                                          color: Colors.blue.shade700,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }
                      }),

                    if (!_showActiveTab) ...[
                      const SizedBox(height: 8),

                      // Member Status Card (Live from Supabase - Completed tab only)
                      Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? Theme.of(context).cardColor : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.shade100,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.account_balance_wallet,
                                      color: Colors.blue.shade800,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        hasOverdue
                                            ? 'Member Status: Overdue'
                                            : 'Member Status: Clear',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: isDark
                                              ? Colors.lightBlue.shade200
                                              : Colors.blue.shade900,
                                        ),
                                      ),
                                      Text(
                                        studentId.isNotEmpty
                                            ? 'Patron ID: $studentId'
                                            : 'Active Library Member',
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: hasOverdue
                                      ? Colors.red.shade50
                                      : Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  hasOverdue ? 'Return Due' : 'Good Standing',
                                  style: TextStyle(
                                    color: hasOverdue
                                        ? Colors.red
                                        : Colors.green.shade700,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Active Quota ($activeCount of $_maxBorrowQuota books checked out)',
                                style: TextStyle(
                                  color: Colors.grey.shade700,
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                '$quotaPercent% Used',
                                style: TextStyle(
                                  color: Colors.blue.shade800,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: LinearProgressIndicator(
                              value: quotaRatio,
                              minHeight: 6,
                              backgroundColor: Colors.blue.shade50,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                hasOverdue ? Colors.redAccent : Colors.blue.shade700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.access_time,
                                    size: 14,
                                    color: Colors.grey.shade600,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    earliestDue != null
                                        ? 'Next return check: ${DateFormat('dd MMM yyyy').format(earliestDue)}'
                                        : 'No upcoming returns',
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                              GestureDetector(
                                onTap: _showPolicyDialog,
                                child: Text(
                                  'View Policy',
                                  style: TextStyle(
                                    color: Colors.blue.shade700,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    ],
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 2, // My Books / History selected
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          if (index == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MemberDashboardScreen()),
            );
          } else if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MemberCatalogScreen()),
            );
          } else if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MemberNotificationScreen()),
            );
          } else if (index == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MemberProfileScreen()),
            );
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Catalog'),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: 'My Books'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildLoanCard({
    required bool isDark,
    required String shelf,
    required String title,
    required String author,
    required Widget statusWidget,
    required String dateText,
    required Widget actionWidget,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).cardColor : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 50,
            height: 70,
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.book, color: Colors.grey.shade400, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shelf,
                  style: TextStyle(
                    color: Colors.blue.shade700,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  author,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    statusWidget,
                    if (dateText.isNotEmpty)
                      Text(
                        dateText,
                        style: TextStyle(
                          color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          actionWidget,
        ],
      ),
    );
  }
}

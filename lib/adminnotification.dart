import 'package:flutter/material.dart';
import 'admin_dashboard.dart';
import 'admin_profile.dart';
import 'book_catalog_admin.dart';
import 'circulation.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class AdminNotificationScreen extends StatefulWidget {
  const AdminNotificationScreen({super.key});

  @override
  State<AdminNotificationScreen> createState() =>
      _AdminNotificationScreenState();
}

class _AdminNotificationScreenState extends State<AdminNotificationScreen> {
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _dueAlerts = [];
  bool _isLoading = true;
  String? _error;
  bool _showRequestsTab = true;
  final Set<String> _processingIds = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final results = await Future.wait([
        SupabaseService.fetchAdminRequests(),
        SupabaseService.fetchAdminDueAlerts(),
      ]);

      if (!mounted) return;
      setState(() {
        _requests = results[0];
        _dueAlerts = results[1];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final errText = e.toString().toLowerCase();
      final friendly = (errText.contains('socketexception') ||
              errText.contains('failed host lookup') ||
              errText.contains('clientexception'))
          ? 'Could not reach Supabase. Please check your internet connection.'
          : 'Could not load admin alerts from Supabase.';
      setState(() {
        _isLoading = false;
        _error = friendly;
      });
    }
  }

  Future<void> _handleAccept(Map<String, dynamic> req) async {
    final idKey = (req['id'] ?? '').toString();
    setState(() => _processingIds.add(idKey));
    try {
      await SupabaseService.acceptMemberRequest(req);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Accepted "${req['book_title'] ?? 'Book'}"! Member notified.',
          ),
          backgroundColor: Colors.green,
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to accept request: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(idKey));
      }
    }
  }

  Future<void> _handleReject(Map<String, dynamic> req) async {
    final idKey = (req['id'] ?? '').toString();
    setState(() => _processingIds.add(idKey));
    try {
      await SupabaseService.rejectMemberRequest(req);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Request declined.'),
          backgroundColor: Colors.orange,
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to decline request: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(idKey));
      }
    }
  }

  Future<void> _showSendAlertDialog() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => const _SendBroadcastDialog(),
    );
    if (result != null && result.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pendingCount = _requests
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
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Admin Alerts',
              style: TextStyle(
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (pendingCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$pendingCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        centerTitle: true,
        backgroundColor: isDark ? null : Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(
              Icons.refresh,
              color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
            ),
            tooltip: 'Refresh',
            onPressed: _loadData,
          ),
          const DarkModeToggleButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showSendAlertDialog,
        backgroundColor: Colors.blue.shade700,
        icon: const Icon(Icons.campaign_outlined, color: Colors.white),
        label: const Text(
          'Send Alert',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Container(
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
                      onTap: () => setState(() => _showRequestsTab = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _showRequestsTab
                              ? Colors.blue.shade700
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Center(
                          child: Text(
                            'Book Requests ($pendingCount)',
                            style: TextStyle(
                              color: _showRequestsTab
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
                      onTap: () => setState(() => _showRequestsTab = false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !_showRequestsTab
                              ? Colors.blue.shade700
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Center(
                          child: Text(
                            'Due Alerts (${_dueAlerts.length})',
                            style: TextStyle(
                              color: !_showRequestsTab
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
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline,
                                size: 48,
                                color: Colors.redAccent,
                              ),
                              const SizedBox(height: 12),
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _loadData,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: _showRequestsTab
                            ? _buildRequestsList(isDark)
                            : _buildDueAlertsList(isDark),
                      ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 3, // Alerts selected
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          if (index == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminDashboard()),
            );
          } else if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BookCatalogScreen()),
            );
          } else if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CirculationScreen()),
            );
          } else if (index == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminProfileScreen()),
            );
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: 'Books'),
          BottomNavigationBarItem(icon: Icon(Icons.swap_horiz), label: 'Circulation'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildRequestsList(bool isDark) {
    if (_requests.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.55,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inbox_outlined, size: 52, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(
                    'No borrow requests yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      itemCount: _requests.length,
      itemBuilder: (context, index) {
        final req = _requests[index];
        final idKey = (req['id'] ?? '').toString();
        final isProcessing = _processingIds.contains(idKey);
        final rawTitle = (req['book_title'] ?? 'Requested Book').toString().trim();
        final isRenewal = rawTitle.startsWith('[RENEW] ');
        final title = isRenewal
            ? rawTitle.replaceFirst('[RENEW] ', '').trim()
            : rawTitle;
        final email = (req['email'] ?? '').toString().trim();
        final studentId = (req['student_id'] ?? '').toString().trim();
        final status = (req['status'] ?? 'pending').toString().toLowerCase().trim();
        final createdAt = (req['created_at'] ?? '').toString().split('T').first;

        final bool isPending = status == 'pending' || status.isEmpty;
        final bool isAccepted = status == 'accepted' || status == 'approved' || status == 'ready';
        final Color statusColor = isAccepted
            ? Colors.green
            : isPending
                ? Colors.orange.shade700
                : Colors.redAccent;
        final String badgeText = isRenewal && isPending
            ? 'RENEWAL'
            : status.toUpperCase();

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.menu_book, color: statusColor, size: 20),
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
                              fontSize: 15,
                              color: isDark
                                  ? Colors.lightBlue.shade100
                                  : Colors.blue.shade900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (email.isNotEmpty) email,
                              if (studentId.isNotEmpty) 'ID: $studentId',
                            ].join(' • '),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                if (createdAt.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Requested on $createdAt',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
                ],
                if (isPending) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isProcessing ? null : () => _handleReject(req),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('Decline'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isProcessing ? null : () => _handleAccept(req),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: isProcessing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check, size: 16),
                          label: Text(isProcessing ? 'Saving...' : 'Accept'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDueAlertsList(bool isDark) {
    if (_dueAlerts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.55,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline, size: 52, color: Colors.green.shade300),
                  const SizedBox(height: 10),
                  Text(
                    'No upcoming due or overdue books',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      itemCount: _dueAlerts.length,
      itemBuilder: (context, index) {
        final alert = _dueAlerts[index];
        final title = (alert['book_title'] ?? alert['title'] ?? 'Book').toString().trim();
        final email = (alert['email'] ?? '').toString().trim();
        final studentId = (alert['student_id'] ?? '').toString().trim();
        final dueDate = (alert['formatted_due'] ?? '').toString();
        final daysLeft = (alert['days_left'] as int?) ?? 0;

        final bool isOverdue = daysLeft < 0;
        final Color color = isOverdue ? Colors.redAccent : Colors.orange.shade700;
        final String label = isOverdue
            ? 'Overdue (${daysLeft.abs()}d)'
            : daysLeft == 0
                ? 'Due Today'
                : 'Due Tomorrow';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: color.withValues(alpha: 0.3)),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(Icons.alarm, color: color),
            ),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              [
                if (email.isNotEmpty) email,
                if (studentId.isNotEmpty) 'ID: $studentId',
                'Due: $dueDate',
              ].join(' • '),
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SendBroadcastDialog extends StatefulWidget {
  const _SendBroadcastDialog();

  @override
  State<_SendBroadcastDialog> createState() => _SendBroadcastDialogState();
}

class _SendBroadcastDialogState extends State<_SendBroadcastDialog> {
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  bool _isSending = false;
  bool _sendToAll = true;
  bool _isLoadingMembers = true;
  List<Map<String, dynamic>> _members = [];
  Map<String, dynamic>? _selectedMember;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    try {
      final list = await SupabaseService.fetchMembers();
      if (!mounted) return;
      setState(() {
        _members = list;
        _isLoadingMembers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingMembers = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String _memberLabel(Map<String, dynamic> m) {
    final name = (m['full_name'] ?? m['fullName'] ?? m['name'] ?? 'Member').toString().trim();
    final studentId = (m['student_id'] ?? m['studentId'] ?? '').toString().trim();
    final email = (m['email'] ?? '').toString().trim();
    final extra = studentId.isNotEmpty ? studentId : email;
    return extra.isNotEmpty ? '$name ($extra)' : name;
  }

  Future<void> _send() async {
    final title = _titleController.text.trim();
    final message = _messageController.text.trim();
    if (title.isEmpty || message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter both title and message.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    if (!_sendToAll && _selectedMember == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a member.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSending = true);
    try {
      if (_sendToAll) {
        await SupabaseService.sendBroadcastNotification(
          title: title,
          message: message,
        );
        if (!mounted) return;
        Navigator.pop(context, 'Announcement sent to all members!');
      } else {
        final member = _selectedMember!;
        await SupabaseService.sendDirectMemberNotification(
          member: member,
          title: title,
          message: message,
        );
        if (!mounted) return;
        final name = (member['full_name'] ?? member['fullName'] ?? member['name'] ?? 'member')
            .toString()
            .trim();
        Navigator.pop(context, 'Notice sent to $name!');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send alert: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Send Notice / Alert'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('All Members')),
                    selected: _sendToAll,
                    onSelected: _isSending ? null : (_) => setState(() => _sendToAll = true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Single Member')),
                    selected: !_sendToAll,
                    onSelected: _isSending ? null : (_) => setState(() => _sendToAll = false),
                  ),
                ),
              ],
            ),
            if (!_sendToAll) ...[
              const SizedBox(height: 12),
              _isLoadingMembers
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : DropdownButtonFormField<Map<String, dynamic>>(
                      value: _selectedMember,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select Member',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: _members
                          .map(
                            (m) => DropdownMenuItem<Map<String, dynamic>>(
                              value: m,
                              child: Text(
                                _memberLabel(m),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isSending ? null : (val) => setState(() => _selectedMember = val),
                    ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g. Library Notice',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _messageController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Message',
                hintText: 'Write your notice...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSending ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700),
          onPressed: _isSending ? null : _send,
          child: Text(
            _isSending ? 'Sending...' : 'Send',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class MemberRequestsScreen extends StatefulWidget {
  final String initialFilter; // 'All', 'Pending', 'Ready'

  const MemberRequestsScreen({super.key, this.initialFilter = 'Pending'});

  @override
  State<MemberRequestsScreen> createState() => _MemberRequestsScreenState();
}

class _MemberRequestsScreenState extends State<MemberRequestsScreen> {
  List<Map<String, dynamic>> _requests = [];
  bool _isLoading = true;
  String? _error;
  late String _selectedFilter;
  final Set<String> _cancellingIds = {};

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final user = FirebaseAuth.instance.currentUser;
      final data = await SupabaseService.fetchMemberRequests(
        uid: user?.uid,
        email: user?.email,
      );
      if (!mounted) return;
      setState(() {
        _requests = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Could not load your requests from Supabase.';
      });
    }
  }

  Future<void> _cancelRequest(Map<String, dynamic> req) async {
    final id = req['id'];
    if (id == null) return;
    final key = id.toString();
    setState(() => _cancellingIds.add(key));

    try {
      await SupabaseService.cancelMemberRequest(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Request cancelled.'),
          backgroundColor: Colors.orange,
        ),
      );
      await _loadRequests();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to cancel request: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _cancellingIds.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final filtered = _requests.where((r) {
      final status = (r['status'] ?? 'pending').toString().toLowerCase().trim();
      if (_selectedFilter == 'Pending') {
        return status.isEmpty || status == 'pending' || status == 'requested';
      }
      if (_selectedFilter == 'Ready') {
        return status == 'accepted' || status == 'approved' || status == 'ready' || status == 'available';
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        title: Text(
          'My Requests & Reservations',
          style: TextStyle(
            color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: isDark ? null : Colors.white,
        iconTheme: IconThemeData(
          color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadRequests,
          ),
          const DarkModeToggleButton(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? Theme.of(context).cardColor : Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  _buildFilterTab('Pending'),
                  _buildFilterTab('Ready'),
                  _buildFilterTab('All'),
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
                              const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                              const SizedBox(height: 12),
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _loadRequests,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadRequests,
                        child: filtered.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(
                                    height: MediaQuery.of(context).size.height * 0.55,
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.assignment_outlined,
                                            size: 52,
                                            color: Colors.grey.shade400,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            _selectedFilter == 'Pending'
                                                ? 'No pending book requests'
                                                : _selectedFilter == 'Ready'
                                                    ? 'No books ready for pickup'
                                                    : 'No requests yet',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.grey.shade300
                                                  : Colors.grey.shade700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: filtered.length,
                                itemBuilder: (context, index) {
                                  final req = filtered[index];
                                  final idKey = (req['id'] ?? '').toString();
                                  final isCancelling = _cancellingIds.contains(idKey);

                                  final rawTitle =
                                      (req['book_title'] ?? 'Requested Book').toString().trim();
                                  final isRenewal = rawTitle.startsWith('[RENEW] ');
                                  final title = isRenewal
                                      ? rawTitle.replaceFirst('[RENEW] ', '').trim()
                                      : rawTitle;
                                  final status =
                                      (req['status'] ?? 'pending').toString().toLowerCase().trim();
                                  final createdAt =
                                      (req['created_at'] ?? '').toString().split('T').first;

                                  final bool isPending =
                                      status.isEmpty || status == 'pending' || status == 'requested';
                                  final bool isReady = status == 'accepted' ||
                                      status == 'approved' ||
                                      status == 'ready' ||
                                      status == 'available';
                                  final bool isIssued = status == 'issued';

                                  final Color color = isReady
                                      ? Colors.green
                                      : isPending
                                          ? Colors.orange.shade700
                                          : isIssued
                                              ? Colors.blue.shade700
                                              : Colors.redAccent;

                                  final String statusLabel = isReady
                                      ? 'READY FOR PICKUP'
                                      : isPending
                                          ? (isRenewal ? 'RENEWAL PENDING' : 'PENDING')
                                          : status.toUpperCase();

                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    elevation: 0,
                                    color: isDark ? Theme.of(context).cardColor : Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: color.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Icon(
                                              isReady
                                                  ? Icons.check_circle_outline
                                                  : isRenewal
                                                      ? Icons.update
                                                      : Icons.menu_book,
                                              color: color,
                                            ),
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
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 4,
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: color.withValues(alpha: 0.12),
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Text(
                                                        statusLabel,
                                                        style: TextStyle(
                                                          color: color,
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                    if (createdAt.isNotEmpty)
                                                      Text(
                                                        createdAt,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: Colors.grey.shade500,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                if (isReady && !isRenewal) ...[
                                                  const SizedBox(height: 4),
                                                  const Text(
                                                    'Your book is ready, Please collect from library',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.green,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (isPending)
                                            IconButton(
                                              tooltip: 'Cancel Request',
                                              onPressed: isCancelling
                                                  ? null
                                                  : () => _cancelRequest(req),
                                              icon: isCancelling
                                                  ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child: CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                    )
                                                  : const Icon(
                                                      Icons.close,
                                                      color: Colors.redAccent,
                                                      size: 20,
                                                    ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTab(String label) {
    final selected = _selectedFilter == label;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilter = label),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.blue.shade700 : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.grey.shade600,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

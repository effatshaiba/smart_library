import 'package:flutter/material.dart';
import '../../services/supabase_service.dart';
import '../../widgets/dark_mode_toggle_button.dart';

class AdminFinesScreen extends StatefulWidget {
  const AdminFinesScreen({super.key});

  @override
  State<AdminFinesScreen> createState() => _AdminFinesScreenState();
}

class _AdminFinesScreenState extends State<AdminFinesScreen> {
  List<Map<String, dynamic>> _fines = [];
  List<Map<String, dynamic>> _members = [];
  bool _isLoading = true;
  String? _error;
  bool _showUnpaidOnly = true;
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
        SupabaseService.fetchFines(),
        SupabaseService.fetchMembers().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _fines = results[0];
        _members = results[1];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final err = e.toString().toLowerCase();
      final msg = err.contains('404') || err.contains('pgrst205') || err.contains('fines')
          ? 'Supabase "fines" table not found yet. Run the fines SQL in Supabase SQL Editor.'
          : 'Could not load fines from Supabase.';
      setState(() {
        _isLoading = false;
        _error = msg;
      });
    }
  }

  double _readAmount(Map<String, dynamic> row) {
    final raw = row['amount'];
    if (raw is num) return raw.toDouble();
    if (raw != null) return double.tryParse(raw.toString()) ?? 0.0;
    return 0.0;
  }

  Future<void> _updateStatus(Map<String, dynamic> fine, String status) async {
    final id = fine['id'];
    if (id == null) return;
    final key = id.toString();
    setState(() => _processingIds.add(key));

    try {
      await SupabaseService.updateFineStatus(id, status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Fine marked as ${status.toUpperCase()}!'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update fine: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _processingIds.remove(key));
    }
  }

  Future<void> _deleteFine(Map<String, dynamic> fine) async {
    final id = fine['id'];
    if (id == null) return;
    final key = id.toString();
    setState(() => _processingIds.add(key));
    try {
      await SupabaseService.deleteFine(id);
      if (!mounted) return;
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete fine: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _processingIds.remove(key));
    }
  }

  Future<void> _showAddFineDialog() async {
    if (_members.isEmpty) {
      try {
        _members = await SupabaseService.fetchMembers();
      } catch (_) {}
    }
    if (!mounted) return;
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No members found in Supabase to assign a fine.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _AddFineDialog(members: _members),
    );
    if (added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fine added to Supabase!'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    double totalUnpaid = 0.0;
    double totalCollected = 0.0;
    for (final f in _fines) {
      final status = (f['status'] ?? 'unpaid').toString().toLowerCase().trim();
      final amt = _readAmount(f);
      if (status == 'paid' || status == 'collected') {
        totalCollected += amt;
      } else if (status != 'waived') {
        totalUnpaid += amt;
      }
    }

    final filtered = _fines.where((f) {
      final status = (f['status'] ?? 'unpaid').toString().toLowerCase().trim();
      final isPaidOrWaived = status == 'paid' || status == 'collected' || status == 'waived';
      return _showUnpaidOnly ? !isPaidOrWaived : isPaidOrWaived;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        title: Text(
          'Fines Management',
          style: TextStyle(
            color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
            fontSize: 18,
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
            onPressed: _loadData,
          ),
          const DarkModeToggleButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddFineDialog,
        backgroundColor: Colors.blue.shade700,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Add Fine',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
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
                          onPressed: _loadData,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                    children: [
                      // Summary Cards
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark ? Theme.of(context).cardColor : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'OUTSTANDING',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.redAccent,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '\$${totalUnpaid.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark ? Theme.of(context).cardColor : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'COLLECTED',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '\$${totalCollected.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Filter Tabs
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? Theme.of(context).cardColor : Colors.white,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _showUnpaidOnly = true),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: _showUnpaidOnly
                                        ? Colors.blue.shade700
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Unpaid',
                                      style: TextStyle(
                                        color: _showUnpaidOnly
                                            ? Colors.white
                                            : Colors.grey.shade600,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _showUnpaidOnly = false),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: !_showUnpaidOnly
                                        ? Colors.blue.shade700
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Paid / Waived',
                                      style: TextStyle(
                                        color: !_showUnpaidOnly
                                            ? Colors.white
                                            : Colors.grey.shade600,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (filtered.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            color: isDark ? Theme.of(context).cardColor : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.check_circle_outline,
                                  size: 44, color: Colors.green.shade400),
                              const SizedBox(height: 10),
                              Text(
                                _showUnpaidOnly
                                    ? 'No unpaid fines'
                                    : 'No paid or waived fines yet',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        )
                      else
                        ...filtered.map((fine) {
                          final key = (fine['id'] ?? '').toString();
                          final isProcessing = _processingIds.contains(key);
                          final name = (fine['member_name'] ?? fine['email'] ?? 'Member')
                              .toString()
                              .trim();
                          final bookTitle = (fine['book_title'] ?? '').toString().trim();
                          final reason = (fine['reason'] ?? 'Late return fine').toString().trim();
                          final status = (fine['status'] ?? 'unpaid').toString().toLowerCase().trim();
                          final amt = _readAmount(fine);
                          final isUnpaid = status != 'paid' && status != 'collected' && status != 'waived';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            elevation: 0,
                            color: isDark ? Theme.of(context).cardColor : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                            if (bookTitle.isNotEmpty)
                                              Text(
                                                'Book: $bookTitle',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade600,
                                                ),
                                              ),
                                            Text(
                                              reason,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '\$${amt.toStringAsFixed(2)}',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: isUnpaid ? Colors.redAccent : Colors.green,
                                            ),
                                          ),
                                          Text(
                                            status.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isUnpaid ? Colors.orange : Colors.green,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      if (isUnpaid) ...[
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: isProcessing
                                                ? null
                                                : () => _updateStatus(fine, 'waived'),
                                            child: const Text('Waive'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: ElevatedButton(
                                            onPressed: isProcessing
                                                ? null
                                                : () => _updateStatus(fine, 'paid'),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.green.shade600,
                                              foregroundColor: Colors.white,
                                            ),
                                            child: const Text('Mark Paid'),
                                          ),
                                        ),
                                      ] else
                                        const Spacer(),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.redAccent,
                                        ),
                                        onPressed: isProcessing ? null : () => _deleteFine(fine),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}

class _AddFineDialog extends StatefulWidget {
  final List<Map<String, dynamic>> members;

  const _AddFineDialog({required this.members});

  @override
  State<_AddFineDialog> createState() => _AddFineDialogState();
}

class _AddFineDialogState extends State<_AddFineDialog> {
  late Map<String, dynamic> _selectedMember;
  final _bookController = TextEditingController();
  final _reasonController = TextEditingController(text: 'Late return fine');
  final _amountController = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedMember = widget.members.first;
  }

  @override
  void dispose() {
    _bookController.dispose();
    _reasonController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid fine amount.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await SupabaseService.insertFine(
        member: _selectedMember,
        amount: amount,
        bookTitle: _bookController.text.trim(),
        reason: _reasonController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to add fine: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Member Fine'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<Map<String, dynamic>>(
              value: _selectedMember,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Member',
                border: OutlineInputBorder(),
              ),
              items: widget.members.map((m) {
                final name =
                    (m['full_name'] ?? m['fullName'] ?? m['name'] ?? m['email'] ?? 'Member')
                        .toString();
                return DropdownMenuItem(
                  value: m,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedMember = val);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Amount (\$)',
                hintText: 'e.g. 5.00',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bookController,
              decoration: const InputDecoration(
                labelText: 'Book Title (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700),
          onPressed: _isSaving ? null : _save,
          child: Text(
            _isSaving ? 'Saving...' : 'Save Fine',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

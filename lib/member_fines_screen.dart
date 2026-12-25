import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class MemberFinesScreen extends StatefulWidget {
  const MemberFinesScreen({super.key});

  @override
  State<MemberFinesScreen> createState() => _MemberFinesScreenState();
}

class _MemberFinesScreenState extends State<MemberFinesScreen> {
  List<Map<String, dynamic>> _fines = [];
  bool _isLoading = true;
  String? _error;
  bool _isPaying = false;

  @override
  void initState() {
    super.initState();
    _loadFines();
  }

  Future<void> _loadFines() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final user = FirebaseAuth.instance.currentUser;
      final data = await SupabaseService.fetchMemberFines(
        uid: user?.uid,
        email: user?.email,
      );
      if (!mounted) return;
      setState(() {
        _fines = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Could not load fines from Supabase.';
      });
    }
  }

  double _readAmount(Map<String, dynamic> row) {
    final raw = row['amount'];
    if (raw is num) return raw.toDouble();
    if (raw != null) return double.tryParse(raw.toString()) ?? 0.0;
    return 0.0;
  }

  Future<void> _openPaymentOptions(Map<String, dynamic> fine) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final amount = _readAmount(fine);
    final bookTitle = (fine['book_title'] ?? 'Library Fine').toString().trim();

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: isDark ? Theme.of(context).cardColor : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Pay Fine — ৳${amount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                bookTitle,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                  ),
                ),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.local_library, color: Colors.blue.shade700),
                ),
                title: const Text(
                  'Pay at Library',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Visit the library desk and pay in cash',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, 'library'),
              ),
              const SizedBox(height: 12),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                  ),
                ),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.pink.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.phone_android, color: Colors.pink.shade600),
                ),
                title: const Text(
                  'Mobile Banking',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Pay online via bKash, Nagad, Rocket, or Upay',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, 'mobile_banking'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null || !mounted) return;

    if (choice == 'library') {
      await _submitLibraryPayment(fine);
    } else if (choice == 'mobile_banking') {
      await _openMobileBankingDialog(fine);
    }
  }

  Future<void> _submitLibraryPayment(Map<String, dynamic> fine) async {
    setState(() => _isPaying = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      await SupabaseService.payMemberFine(
        uid: user?.uid,
        email: user?.email,
        fine: fine,
        method: 'library',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Library payment request submitted! Please pay at the desk.'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadFines();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to submit payment: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  Future<void> _openMobileBankingDialog(Map<String, dynamic> fine) async {
    final amount = _readAmount(fine);
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _MobileBankingDialog(amount: amount),
    );
    if (result == null || !mounted) return;

    setState(() => _isPaying = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      await SupabaseService.payMemberFine(
        uid: user?.uid,
        email: user?.email,
        fine: fine,
        method: 'mobile_banking',
        provider: result['provider'] ?? 'bKash',
        accountNumber: result['number'] ?? '',
        transactionId: result['trxId'] ?? '',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('৳${amount.toStringAsFixed(2)} paid via ${result['provider']}!'),
          backgroundColor: Colors.green,
        ),
      );
      await _loadFines();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment failed: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    double totalUnpaid = 0.0;
    final List<Map<String, dynamic>> unpaidList = [];
    final List<Map<String, dynamic>> historyList = [];

    for (final f in _fines) {
      final status = (f['status'] ?? 'unpaid').toString().toLowerCase().trim();
      if (status == 'paid' || status == 'collected' || status == 'waived') {
        historyList.add(f);
      } else {
        unpaidList.add(f);
        totalUnpaid += _readAmount(f);
      }
    }

    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        title: Text(
          'My Fines',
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
            onPressed: _loadFines,
          ),
          const DarkModeToggleButton(),
        ],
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
                        ElevatedButton(onPressed: _loadFines, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadFines,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Total Fine Summary Card
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: isDark ? Theme.of(context).cardColor : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: totalUnpaid > 0
                                ? Colors.redAccent.withValues(alpha: 0.4)
                                : Colors.green.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'OUTSTANDING FINE',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: totalUnpaid > 0
                                        ? Colors.red.shade50
                                        : Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    totalUnpaid > 0 ? 'Payment Due' : 'Account Clear',
                                    style: TextStyle(
                                      color: totalUnpaid > 0 ? Colors.red : Colors.green.shade700,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '৳${totalUnpaid.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                                color: totalUnpaid > 0
                                    ? Colors.redAccent
                                    : (isDark ? Colors.greenAccent : Colors.green.shade700),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Late fee rule: ৳5 per day after the book due date.',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      Text(
                        'DUE FINES (${unpaidList.length})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (unpaidList.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark ? Theme.of(context).cardColor : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.check_circle_outline,
                                  size: 44, color: Colors.green.shade400),
                              const SizedBox(height: 8),
                              const Text(
                                'No pending fines!',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        )
                      else
                        ...unpaidList.map((fine) {
                          final title = (fine['book_title'] ?? 'Library Fine').toString().trim();
                          final reason = (fine['reason'] ?? 'Overdue fine').toString().trim();
                          final status = (fine['status'] ?? 'unpaid').toString().toLowerCase().trim();
                          final isPendingLibrary = status == 'pending_library';
                          final amount = _readAmount(fine);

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
                                              title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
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
                                      const SizedBox(width: 8),
                                      Text(
                                        '৳${amount.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: (_isPaying || isPendingLibrary)
                                          ? null
                                          : () => _openPaymentOptions(fine),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: isPendingLibrary
                                            ? Colors.orange.shade600
                                            : Colors.blue.shade700,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                      icon: Icon(
                                        isPendingLibrary ? Icons.schedule : Icons.payment,
                                        size: 18,
                                      ),
                                      label: Text(
                                        isPendingLibrary
                                            ? 'Pending at Library Desk'
                                            : 'Pay Fine (Library / Mobile Banking)',
                                        style: const TextStyle(fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),

                      if (historyList.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          'PAYMENT HISTORY (${historyList.length})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...historyList.map((fine) {
                          final title = (fine['book_title'] ?? 'Library Fine').toString().trim();
                          final reason = (fine['reason'] ?? '').toString().trim();
                          final status = (fine['status'] ?? 'paid').toString().toUpperCase();
                          final amount = _readAmount(fine);

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            elevation: 0,
                            color: isDark ? Theme.of(context).cardColor : Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.green.shade50,
                                child: const Icon(Icons.check_circle, color: Colors.green),
                              ),
                              title: Text(
                                title,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Text(reason, style: const TextStyle(fontSize: 11)),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '৳${amount.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                  Text(
                                    status,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _MobileBankingDialog extends StatefulWidget {
  final double amount;

  const _MobileBankingDialog({required this.amount});

  @override
  State<_MobileBankingDialog> createState() => _MobileBankingDialogState();
}

class _MobileBankingDialogState extends State<_MobileBankingDialog> {
  String _provider = 'bKash';
  final _numberController = TextEditingController();
  final _trxController = TextEditingController();

  @override
  void dispose() {
    _numberController.dispose();
    _trxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Mobile Banking — ৳${widget.amount.toStringAsFixed(2)}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              value: _provider,
              decoration: const InputDecoration(
                labelText: 'Select Provider',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'bKash', child: Text('bKash')),
                DropdownMenuItem(value: 'Nagad', child: Text('Nagad')),
                DropdownMenuItem(value: 'Rocket', child: Text('Rocket')),
                DropdownMenuItem(value: 'Upay', child: Text('Upay')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _provider = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _numberController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Your Mobile Number',
                hintText: '01XXXXXXXXX',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _trxController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Transaction ID (TrxID)',
                hintText: 'e.g. 9A7B6C5D4E',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700),
          onPressed: () {
            final number = _numberController.text.trim();
            final trx = _trxController.text.trim();
            if (number.length < 11 || trx.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please enter a valid mobile number and Transaction ID.'),
                  backgroundColor: Colors.redAccent,
                ),
              );
              return;
            }
            Navigator.pop(context, {
              'provider': _provider,
              'number': number,
              'trxId': trx,
            });
          },
          child: const Text('Confirm Payment', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

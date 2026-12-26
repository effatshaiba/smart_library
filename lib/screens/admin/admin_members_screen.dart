import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/supabase_service.dart';
import '../../widgets/dark_mode_toggle_button.dart';

class AdminMembersScreen extends StatefulWidget {
  const AdminMembersScreen({super.key});

  @override
  State<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends State<AdminMembersScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _members = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _statusFilter = 'all'; // 'all', 'active', 'inactive'
  final Set<String> _togglingIds = {};

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      var data = await SupabaseService.fetchMembers();

      // Also sync any existing Firestore members that aren't in Supabase yet
      try {
        final firestoreSnap = await FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: 'member')
            .get();

        final Map<String, bool> firestoreActiveByUid = {};
        final Map<String, bool> firestoreActiveByEmail = {};

        bool syncedAny = false;
        for (final doc in firestoreSnap.docs) {
          final u = doc.data();
          final uid = doc.id;
          final email = (u['email'] ?? '').toString().trim();
          final photoBase64 = (u['photoBase64'] ?? u['photo_base64'] ?? '').toString().trim();
          final fsActiveRaw = u['isActive'] ?? u['is_active'];
          if (fsActiveRaw is bool) {
            firestoreActiveByUid[uid] = fsActiveRaw;
            if (email.isNotEmpty) {
              firestoreActiveByEmail[email.toLowerCase()] = fsActiveRaw;
            }
          }

          final existingRow = data.cast<Map<String, dynamic>?>().firstWhere(
            (m) {
              if (m == null) return false;
              final mUid = (m['firebase_uid'] ?? '').toString().trim();
              final mEmail = (m['email'] ?? '').toString().trim().toLowerCase();
              return mUid == uid || (email.isNotEmpty && mEmail == email.toLowerCase());
            },
            orElse: () => null,
          );

          final needsPhotoSync = existingRow != null &&
              photoBase64.isNotEmpty &&
              (existingRow['photo_base64'] ?? '').toString().trim().isEmpty;

          if (existingRow != null && !needsPhotoSync) {
            continue;
          }

          final name = (u['fullName'] ?? u['name'] ?? u['displayName'] ?? 'Member')
              .toString()
              .trim();
          await SupabaseService.syncMemberToSupabase(
            uid: uid,
            fullName: name,
            email: email,
            studentId: (u['studentId'] ?? '').toString().trim(),
            department: (u['department'] ?? '').toString().trim(),
            institution: (u['institution'] ?? '').toString().trim(),
            phone: (u['phone'] ?? '').toString().trim(),
            photoBase64: photoBase64,
          );
          syncedAny = true;
        }
        if (syncedAny) {
          data = await SupabaseService.fetchMembers();
        }

        // Merge Firestore active status if Supabase row doesn't have it or differs
        for (final m in data) {
          final mUid = (m['firebase_uid'] ?? '').toString().trim();
          final mEmail = (m['email'] ?? '').toString().trim().toLowerCase();
          final fsActive = firestoreActiveByUid[mUid] ?? firestoreActiveByEmail[mEmail];
          if (fsActive != null && m['is_active'] == null && m['isActive'] == null) {
            m['is_active'] = fsActive;
          } else if (fsActive == false) {
            m['is_active'] = false;
          }
        }
      } catch (e) {
        debugPrint('Firestore->Supabase member sync skipped: $e');
      }

      if (!mounted) return;
      setState(() {
        _members = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load members: $e';
        _isLoading = false;
      });
    }
  }

  bool _isMemberActive(Map<String, dynamic> m) {
    final raw = m['is_active'] ?? m['isActive'];
    if (raw is bool) return raw;
    if (raw != null) {
      final str = raw.toString().toLowerCase().trim();
      if (str == 'false' || str == '0' || str == 'inactive') return false;
    }
    return true;
  }

  int get _activeCount => _members.where(_isMemberActive).length;
  int get _inactiveCount => _members.length - _activeCount;

  List<Map<String, dynamic>> get _filteredMembers {
    return _members.where((m) {
      final isActive = _isMemberActive(m);
      if (_statusFilter == 'active' && !isActive) return false;
      if (_statusFilter == 'inactive' && isActive) return false;

      if (_searchQuery.isEmpty) return true;
      final name = _readField(m, ['full_name', 'fullName', 'name']).toLowerCase();
      final email = _readField(m, ['email']).toLowerCase();
      final studentId = _readField(m, ['student_id', 'studentId']).toLowerCase();
      final dept = _readField(m, ['department', 'dept']).toLowerCase();
      final institution = _readField(m, ['institution']).toLowerCase();
      final phone = _readField(m, ['phone']).toLowerCase();
      return name.contains(_searchQuery) ||
          email.contains(_searchQuery) ||
          studentId.contains(_searchQuery) ||
          dept.contains(_searchQuery) ||
          institution.contains(_searchQuery) ||
          phone.contains(_searchQuery);
    }).toList();
  }

  String _readField(Map<String, dynamic> data, List<String> keys, {String fallback = ''}) {
    for (final key in keys) {
      final value = data[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return fallback;
  }

  Uint8List? _decodePhoto(Map<String, dynamic> member) {
    final raw = _readField(member, ['photo_base64', 'photoBase64']);
    if (raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> _toggleMemberStatus(Map<String, dynamic> member, bool newStatus) async {
    final id = member['id'];
    final uid = _readField(member, ['firebase_uid', 'uid']);
    final email = _readField(member, ['email']);
    final key = (id ?? (uid.isNotEmpty ? uid : email)).toString();
    if (key.isEmpty) return;

    setState(() => _togglingIds.add(key));

    bool updatedSupabase = false;
    bool updatedFirestore = false;

    try {
      updatedSupabase = await SupabaseService.setMemberActiveStatus(
        memberId: id,
        uid: uid,
        email: email,
        isActive: newStatus,
      );

      try {
        if (uid.isNotEmpty) {
          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            'isActive': newStatus,
            'is_active': newStatus,
          }, SetOptions(merge: true));
          updatedFirestore = true;
        } else if (email.isNotEmpty) {
          final snap = await FirebaseFirestore.instance
              .collection('users')
              .where('email', isEqualTo: email)
              .limit(1)
              .get();
          if (snap.docs.isNotEmpty) {
            await snap.docs.first.reference.set({
              'isActive': newStatus,
              'is_active': newStatus,
            }, SetOptions(merge: true));
            updatedFirestore = true;
          }
        }
      } catch (e) {
        debugPrint('Firestore active status update error: $e');
      }

      if (!mounted) return;
      if (updatedSupabase || updatedFirestore) {
        setState(() {
          member['is_active'] = newStatus;
          member['isActive'] = newStatus;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${_readField(member, ['full_name', 'fullName', 'name'], fallback: 'Member')} marked as ${newStatus ? "Active" : "Inactive"}.',
            ),
            backgroundColor: newStatus ? Colors.green : Colors.orange.shade800,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update member status in database.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _togglingIds.remove(key));
      }
    }
  }

  Future<void> _openMemberForm({Map<String, dynamic>? existingMember}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MemberFormDialog(existingMember: existingMember),
    );
    if (saved == true) {
      await _loadMembers();
    }
  }

  void _showMemberDetailDialog(Map<String, dynamic> m) {
    final name = _readField(m, ['full_name', 'fullName', 'name'], fallback: 'Unnamed Member');
    final email = _readField(m, ['email'], fallback: 'Not provided');
    final studentId = _readField(m, ['student_id', 'studentId'], fallback: 'Not provided');
    final dept = _readField(m, ['department', 'dept'], fallback: 'Not provided');
    final institution = _readField(m, ['institution'], fallback: 'Not provided');
    final phone = _readField(m, ['phone'], fallback: 'Not provided');
    final address = _readField(m, ['address'], fallback: 'Not provided');
    final booksRead = _readField(m, ['books_read'], fallback: '0');
    final monthlyGoal = _readField(m, ['monthly_goal'], fallback: '0');
    final joinedRaw = _readField(m, ['created_at']);
    final joined = joinedRaw.length >= 10 ? joinedRaw.substring(0, 10) : (joinedRaw.isEmpty ? 'N/A' : joinedRaw);
    final isActive = _isMemberActive(m);
    final photoBytes = _decodePhoto(m);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: isActive ? Colors.blue.shade700 : Colors.grey,
                backgroundImage: photoBytes != null ? MemoryImage(photoBytes) : null,
                child: photoBytes == null
                    ? Text(
                        _getInitials(name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: isActive
                      ? Colors.green.withValues(alpha: 0.15)
                      : Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isActive ? 'Active Member' : 'Inactive Member',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isActive ? Colors.green.shade700 : Colors.redAccent,
                  ),
                ),
              ),
              const Divider(height: 24),
              _detailRow(Icons.badge_outlined, 'Student / Member ID', studentId),
              _detailRow(Icons.school_outlined, 'Department', dept),
              _detailRow(Icons.account_balance_outlined, 'Institution', institution),
              _detailRow(Icons.email_outlined, 'Email', email),
              _detailRow(Icons.phone_outlined, 'Phone', phone),
              _detailRow(Icons.location_on_outlined, 'Address', address),
              _detailRow(Icons.menu_book_outlined, 'Books Read / Goal', '$booksRead / $monthlyGoal'),
              _detailRow(Icons.calendar_today_outlined, 'Joined Date', joined),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _toggleMemberStatus(m, !isActive);
            },
            icon: Icon(
              isActive ? Icons.block : Icons.check_circle_outline,
              size: 18,
              color: isActive ? Colors.orange.shade800 : Colors.green,
            ),
            label: Text(
              isActive ? 'Deactivate' : 'Activate',
              style: TextStyle(color: isActive ? Colors.orange.shade800 : Colors.green),
            ),
          ),
          TextButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _openMemberForm(existingMember: m);
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: DefaultTextStyle.of(context).style.copyWith(fontSize: 13),
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (name.trim().isNotEmpty) {
      return name.trim().substring(0, name.trim().length >= 2 ? 2 : 1).toUpperCase();
    }
    return 'MB';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _filteredMembers;

    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        title: Text(
          'Member List (${_members.length})',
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
            onPressed: _loadMembers,
          ),
          const DarkModeToggleButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openMemberForm(),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Member'),
      ),
      body: Column(
        children: [
          // Summary Cards + Filter Chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                _buildSummaryPill(
                  label: 'Total: ${_members.length}',
                  selected: _statusFilter == 'all',
                  color: Colors.blue.shade700,
                  onTap: () => setState(() => _statusFilter = 'all'),
                ),
                const SizedBox(width: 8),
                _buildSummaryPill(
                  label: 'Active: $_activeCount',
                  selected: _statusFilter == 'active',
                  color: Colors.green.shade700,
                  onTap: () => setState(() => _statusFilter = 'active'),
                ),
                const SizedBox(width: 8),
                _buildSummaryPill(
                  label: 'Inactive: $_inactiveCount',
                  selected: _statusFilter == 'inactive',
                  color: Colors.redAccent,
                  onTap: () => setState(() => _statusFilter = 'inactive'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                setState(() => _searchQuery = value.trim().toLowerCase());
              },
              decoration: InputDecoration(
                hintText: 'Search by name, ID, department, institution, email...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? Theme.of(context).cardColor : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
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
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: _loadMembers,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : filtered.isEmpty
                        ? const Center(
                            child: Text(
                              'No members found.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadMembers,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final m = filtered[index];
                                final name = _readField(
                                  m,
                                  ['full_name', 'fullName', 'name'],
                                  fallback: 'Unnamed Member',
                                );
                                final email = _readField(m, ['email']);
                                final studentId = _readField(m, ['student_id', 'studentId']);
                                final dept = _readField(m, ['department', 'dept']);
                                final institution = _readField(m, ['institution']);
                                final phone = _readField(m, ['phone']);
                                final address = _readField(m, ['address']);
                                final isActive = _isMemberActive(m);
                                final photoBytes = _decodePhoto(m);
                                final uid = _readField(m, ['firebase_uid', 'uid']);
                                final toggleKey = (m['id'] ?? (uid.isNotEmpty ? uid : email)).toString();
                                final isToggling = _togglingIds.contains(toggleKey);

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => _showMemberDetailDialog(m),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              CircleAvatar(
                                                radius: 24,
                                                backgroundColor: isActive
                                                    ? Colors.blue.shade700
                                                    : Colors.grey,
                                                backgroundImage: photoBytes != null
                                                    ? MemoryImage(photoBytes)
                                                    : null,
                                                child: photoBytes == null
                                                    ? Text(
                                                        _getInitials(name),
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight: FontWeight.bold,
                                                        ),
                                                      )
                                                    : null,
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
                                                            name,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: const TextStyle(
                                                              fontWeight: FontWeight.bold,
                                                              fontSize: 15,
                                                            ),
                                                          ),
                                                        ),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 2,
                                                          ),
                                                          decoration: BoxDecoration(
                                                            color: isActive
                                                                ? Colors.green.withValues(alpha: 0.15)
                                                                : Colors.red.withValues(alpha: 0.15),
                                                            borderRadius: BorderRadius.circular(10),
                                                          ),
                                                          child: Text(
                                                            isActive ? 'Active' : 'Inactive',
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                              fontWeight: FontWeight.w600,
                                                              color: isActive
                                                                  ? Colors.green.shade700
                                                                  : Colors.redAccent,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 4),
                                                    if (studentId.isNotEmpty || dept.isNotEmpty)
                                                      Text(
                                                        [
                                                          if (studentId.isNotEmpty) 'ID: $studentId',
                                                          if (dept.isNotEmpty) dept,
                                                        ].join(' • '),
                                                        style: const TextStyle(fontSize: 12),
                                                      ),
                                                    if (institution.isNotEmpty)
                                                      Text(
                                                        institution,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: Colors.grey.shade600,
                                                        ),
                                                      ),
                                                    if (email.isNotEmpty)
                                                      Text(email, style: const TextStyle(fontSize: 12)),
                                                    if (phone.isNotEmpty)
                                                      Text('Phone: $phone', style: const TextStyle(fontSize: 12)),
                                                    if (address.isNotEmpty)
                                                      Text(
                                                        'Address: $address',
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(fontSize: 12),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const Divider(height: 16),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    isActive ? 'Active' : 'Inactive',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: isActive ? Colors.green.shade700 : Colors.grey,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  isToggling
                                                      ? const SizedBox(
                                                          width: 20,
                                                          height: 20,
                                                          child: CircularProgressIndicator(strokeWidth: 2),
                                                        )
                                                      : Switch.adaptive(
                                                          value: isActive,
                                                          activeColor: Colors.green,
                                                          onChanged: (val) => _toggleMemberStatus(m, val),
                                                        ),
                                                ],
                                              ),
                                              Row(
                                                children: [
                                                  TextButton.icon(
                                                    onPressed: () => _showMemberDetailDialog(m),
                                                    icon: const Icon(Icons.visibility_outlined, size: 16),
                                                    label: const Text('View'),
                                                  ),
                                                  TextButton.icon(
                                                    onPressed: () => _openMemberForm(existingMember: m),
                                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                                    label: const Text('Edit'),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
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

  Widget _buildSummaryPill({
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? color : color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: selected ? Colors.white : color,
            ),
          ),
        ),
      ),
    );
  }
}

class _MemberFormDialog extends StatefulWidget {
  final Map<String, dynamic>? existingMember;

  const _MemberFormDialog({this.existingMember});

  @override
  State<_MemberFormDialog> createState() => _MemberFormDialogState();
}

class _MemberFormDialogState extends State<_MemberFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _studentIdController;
  late final TextEditingController _deptController;
  late final TextEditingController _institutionController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  bool _isActive = true;
  bool _isSaving = false;

  bool get _isEditing => widget.existingMember != null;

  @override
  void initState() {
    super.initState();
    final m = widget.existingMember ?? {};
    _nameController = TextEditingController(text: (m['full_name'] ?? m['fullName'] ?? m['name'] ?? '').toString());
    _emailController = TextEditingController(text: (m['email'] ?? '').toString());
    _studentIdController = TextEditingController(text: (m['student_id'] ?? m['studentId'] ?? '').toString());
    _deptController = TextEditingController(text: (m['department'] ?? m['dept'] ?? '').toString());
    _institutionController = TextEditingController(text: (m['institution'] ?? '').toString());
    _phoneController = TextEditingController(text: (m['phone'] ?? '').toString());
    _addressController = TextEditingController(text: (m['address'] ?? '').toString());
    final activeRaw = m['is_active'] ?? m['isActive'];
    _isActive = activeRaw is bool ? activeRaw : true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _studentIdController.dispose();
    _deptController.dispose();
    _institutionController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final payload = <String, dynamic>{
      'full_name': _nameController.text.trim(),
      'email': _emailController.text.trim(),
      'student_id': _studentIdController.text.trim(),
      'department': _deptController.text.trim(),
      'institution': _institutionController.text.trim(),
      'phone': _phoneController.text.trim(),
      'address': _addressController.text.trim(),
      'is_active': _isActive,
    };

    try {
      if (_isEditing) {
        final id = widget.existingMember!['id'];
        try {
          await SupabaseService.updateMember(id, payload);
        } catch (_) {
          final fallback = Map<String, dynamic>.from(payload)..remove('institution');
          await SupabaseService.updateMember(id, fallback);
        }

        final uid = (widget.existingMember!['firebase_uid'] ?? '').toString().trim();
        if (uid.isNotEmpty) {
          try {
            await FirebaseFirestore.instance.collection('users').doc(uid).update({
              'fullName': _nameController.text.trim(),
              'studentId': _studentIdController.text.trim(),
              'department': _deptController.text.trim(),
              'institution': _institutionController.text.trim(),
              'phone': _phoneController.text.trim(),
              'address': _addressController.text.trim(),
              'isActive': _isActive,
            });
          } catch (_) {}
        }
      } else {
        try {
          await SupabaseService.insertMember(payload);
        } catch (_) {
          final fallback = Map<String, dynamic>.from(payload)..remove('institution');
          await SupabaseService.insertMember(fallback);
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditing ? 'Member updated successfully!' : 'Member added successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save member: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Member' : 'Add New Member'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email *',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) => (v == null || !v.contains('@')) ? 'Valid email is required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _studentIdController,
                decoration: const InputDecoration(
                  labelText: 'Student / Member ID',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _deptController,
                decoration: const InputDecoration(
                  labelText: 'Department',
                  prefixIcon: Icon(Icons.school_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _institutionController,
                decoration: const InputDecoration(
                  labelText: 'School / College / University',
                  prefixIcon: Icon(Icons.account_balance_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addressController,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active Status'),
                value: _isActive,
                activeColor: Colors.green,
                onChanged: (val) => setState(() => _isActive = val),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue.shade700,
            foregroundColor: Colors.white,
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(_isEditing ? 'Save Changes' : 'Add Member'),
        ),
      ],
    );
  }
}

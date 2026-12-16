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

        bool syncedAny = false;
        for (final doc in firestoreSnap.docs) {
          final u = doc.data();
          final uid = doc.id;
          final email = (u['email'] ?? '').toString().trim();
          final photoBase64 = (u['photoBase64'] ?? u['photo_base64'] ?? '').toString().trim();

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
            phone: (u['phone'] ?? '').toString().trim(),
            photoBase64: photoBase64,
          );
          syncedAny = true;
        }
        if (syncedAny) {
          data = await SupabaseService.fetchMembers();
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

  List<Map<String, dynamic>> get _filteredMembers {
    if (_searchQuery.isEmpty) return _members;
    return _members.where((m) {
      final name = _readField(m, ['full_name', 'fullName', 'name']).toLowerCase();
      final email = _readField(m, ['email']).toLowerCase();
      final studentId = _readField(m, ['student_id', 'studentId']).toLowerCase();
      final dept = _readField(m, ['department', 'dept']).toLowerCase();
      final phone = _readField(m, ['phone']).toLowerCase();
      return name.contains(_searchQuery) ||
          email.contains(_searchQuery) ||
          studentId.contains(_searchQuery) ||
          dept.contains(_searchQuery) ||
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

  void _showMemberDetailDialog(Map<String, dynamic> m) {
    final name = _readField(m, ['full_name', 'fullName', 'name'], fallback: 'Unnamed Member');
    final email = _readField(m, ['email']);
    final studentId = _readField(m, ['student_id', 'studentId']);
    final dept = _readField(m, ['department', 'dept']);
    final phone = _readField(m, ['phone']);
    final address = _readField(m, ['address']);
    final photoBytes = _decodePhoto(m);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 48,
              backgroundColor: Colors.blue.shade700,
              backgroundImage: photoBytes != null ? MemoryImage(photoBytes) : null,
              child: photoBytes == null
                  ? Text(
                      _getInitials(name),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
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
            if (studentId.isNotEmpty || dept.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (studentId.isNotEmpty) 'ID: $studentId',
                  if (dept.isNotEmpty) dept,
                ].join(' • '),
                style: const TextStyle(color: Colors.grey, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
            const Divider(height: 24),
            if (email.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('Email: $email', style: const TextStyle(fontSize: 13)),
                ),
              ),
            if (phone.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('Phone: $phone', style: const TextStyle(fontSize: 13)),
                ),
              ),
            if (address.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Address: $address', style: const TextStyle(fontSize: 13)),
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
          'Members (${_members.length})',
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
            tooltip: 'Refresh Members',
            onPressed: _loadMembers,
          ),
          const DarkModeToggleButton(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search by name, ID, email, or department...',
                prefixIcon: Icon(Icons.search, color: Colors.blue.shade700),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? null : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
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
                                onPressed: _loadMembers,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : filtered.isEmpty
                        ? Center(
                            child: Text(
                              _searchQuery.isEmpty
                                  ? 'No members found in Supabase.'
                                  : 'No members match "$_searchQuery".',
                              style: TextStyle(
                                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadMembers,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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
                                final phone = _readField(m, ['phone']);
                                final isActive = m['is_active'] ?? m['isActive'] ?? true;
                                final photoBytes = _decodePhoto(m);

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: ListTile(
                                    onTap: () => _showMemberDetailDialog(m),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    leading: CircleAvatar(
                                      backgroundColor: isActive == true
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
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isActive == true
                                                ? Colors.green.withValues(alpha: 0.15)
                                                : Colors.grey.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            isActive == true ? 'Active' : 'Inactive',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: isActive == true
                                                  ? Colors.green.shade700
                                                  : Colors.grey,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (studentId.isNotEmpty || dept.isNotEmpty)
                                            Text(
                                              [
                                                if (studentId.isNotEmpty) 'ID: $studentId',
                                                if (dept.isNotEmpty) dept,
                                              ].join(' • '),
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          if (email.isNotEmpty)
                                            Text(email, style: const TextStyle(fontSize: 12)),
                                          if (phone.isNotEmpty)
                                            Text(phone, style: const TextStyle(fontSize: 12)),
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
}

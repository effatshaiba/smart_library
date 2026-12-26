import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'member_dashboard.dart';
import 'member_book_catalog.dart';
import 'member_borrowing_history.dart';
import 'membernotification.dart';
import 'screens/login_screen.dart';
import 'screens/settings_screen.dart';
import 'services/supabase_service.dart';
import 'services/user_session_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class MemberProfileScreen extends StatefulWidget {
  const MemberProfileScreen({super.key});

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  dynamic _memberRowId;
  String _name = 'Member';
  String _email = '';
  String _studentId = '';
  String _department = '';
  String _phone = '';
  String _address = '';
  String _initials = 'MB';

  int _booksRead = 0;
  int _borrowedNow = 0;
  int _monthlyGoal = 5;

  Timer? _autoSaveTimer;
  bool _hasAutoSaved = false;
  bool _isLoadingProfile = true;
  String? _profileLoadError;
  bool _isEditingContact = false;
  bool _isSavingContact = false;
  bool _isSavingGoal = false;
  bool _isUpdatingPhoto = false;
  String? _photoBase64;
  String? _localImagePath;

  @override
  void initState() {
    super.initState();
    final cached = SupabaseService.getCachedMemberProfile();
    if (cached != null) {
      final name = _readField(cached, ['full_name', 'fullName', 'name']);
      _memberRowId = cached['id'];
      if (name.isNotEmpty) {
        _name = name;
        _initials = UserSessionService.getInitials(_name, fallback: 'MB');
      }
      _email = _readField(cached, ['email']);
      _studentId = _readField(cached, ['student_id', 'studentId']);
      _department = _readField(cached, ['department', 'dept']);
      _phone = _readField(cached, ['phone']);
      _address = _readField(cached, ['address']);
      final photo = _readField(cached, ['photo_base64', 'photoBase64']);
      _photoBase64 = photo.isNotEmpty ? photo : null;
      _booksRead = _readInt(cached, ['books_read', 'total_books_read', 'booksRead'], fallback: 0);
      _borrowedNow = _readInt(cached, ['borrowed_now', 'borrowedNow'], fallback: 0);
      _monthlyGoal = _readInt(cached, ['monthly_goal', 'monthlyGoal'], fallback: 5);
      _emailController.text = _email;
      _phoneController.text = _phone;
      _addressController.text = _address;
      _isLoadingProfile = false;
    }
    _loadMemberProfile();
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    setState(() => _hasAutoSaved = false);
    _autoSaveTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted && _isEditingContact) {
        _saveContactInfo(closeEditor: false, showSuccessSnackBar: false);
      }
    });
  }

  String _readField(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }
    return '';
  }

  int _readInt(Map<String, dynamic> data, List<String> keys, {int fallback = 0}) {
    for (final key in keys) {
      final value = data[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value != null) {
        final parsed = int.tryParse(value.toString().trim());
        if (parsed != null) return parsed;
      }
    }
    return fallback;
  }

  Future<void> _loadMemberProfile() async {
    if (mounted) {
      setState(() {
        if (_memberRowId == null) {
          _isLoadingProfile = true;
        }
        _profileLoadError = null;
      });
    }

    try {
      final user = FirebaseAuth.instance.currentUser;
      final row = await SupabaseService.fetchMemberProfile(
        uid: user?.uid,
        email: user?.email,
      );

      if (!mounted) return;

      if (row != null) {
        final name = _readField(row, ['full_name', 'fullName', 'name']);
        final email = _readField(row, ['email']);
        final studentId = _readField(row, ['student_id', 'studentId']);
        final department = _readField(row, ['department', 'dept']);
        final phone = _readField(row, ['phone']);
        final address = _readField(row, ['address']);
        final photoBase64 = _readField(row, ['photo_base64', 'photoBase64']);

        final storedBooksRead =
            _readInt(row, ['books_read', 'total_books_read', 'booksRead'], fallback: 0);
        final storedBorrowedNow =
            _readInt(row, ['borrowed_now', 'borrowedNow'], fallback: 0);
        final stats = await SupabaseService.fetchMemberReadingStats(
          memberId: row['id'],
          uid: user?.uid,
          email: email.isNotEmpty ? email : user?.email,
          studentId: studentId,
          fallbackBooksRead: storedBooksRead,
          fallbackBorrowedNow: storedBorrowedNow,
        );

        if (!mounted) return;
        setState(() {
          _memberRowId = row['id'];
          _name = name.isNotEmpty
              ? name
              : (user?.displayName?.trim().isNotEmpty == true ? user!.displayName!.trim() : 'Member');
          _initials = UserSessionService.getInitials(_name, fallback: 'MB');
          _email = email;
          _studentId = studentId;
          _department = department;
          _phone = phone;
          _address = address;
          _photoBase64 = photoBase64.isNotEmpty ? photoBase64 : null;
          _booksRead = stats.booksRead;
          _borrowedNow = stats.borrowedNow;
          _monthlyGoal = _readInt(row, ['monthly_goal', 'monthlyGoal'], fallback: 5);
          _isLoadingProfile = false;
        });
      } else {
        final fallbackName = (user?.displayName ?? '').trim();
        setState(() {
          _memberRowId = null;
          _name = fallbackName.isNotEmpty ? fallbackName : 'Member';
          _initials = UserSessionService.getInitials(_name, fallback: 'MB');
          _email = (user?.email ?? '').trim();
          _studentId = '';
          _department = '';
          _phone = '';
          _address = '';
          _photoBase64 = null;
          _booksRead = 0;
          _borrowedNow = 0;
          _monthlyGoal = 5;
          _isLoadingProfile = false;
        });
      }

      _emailController.text = _email;
      _phoneController.text = _phone;
      _addressController.text = _address;
    } catch (e) {
      if (!mounted) return;
      final user = FirebaseAuth.instance.currentUser;
      final cached = UserSessionService.getCachedProfile();
      final fallbackName = UserSessionService.resolveName(cached, user: user);
      final fallbackEmail = UserSessionService.firstNonEmpty([
        cached?['email'],
        user?.email,
      ]);
      final errText = e.toString().toLowerCase();
      final friendlyMessage = (errText.contains('socketexception') ||
              errText.contains('failed host lookup') ||
              errText.contains('clientexception'))
          ? 'Could not reach Supabase. Please check your internet connection.'
          : 'Could not load member info from Supabase.';

      setState(() {
        if (fallbackName.isNotEmpty) {
          _name = fallbackName;
          _initials = UserSessionService.getInitials(_name, fallback: 'MB');
        }
        if (_email.isEmpty && fallbackEmail.isNotEmpty) {
          _email = fallbackEmail;
          _emailController.text = _email;
        }
        _isLoadingProfile = false;
        _profileLoadError = friendlyMessage;
      });
    }
  }

  Future<void> _saveContactInfo({
    bool closeEditor = true,
    bool showSuccessSnackBar = true,
  }) async {
    _autoSaveTimer?.cancel();
    final newEmail = _emailController.text.trim();
    final newPhone = _phoneController.text.trim();
    final newAddress = _addressController.text.trim();

    if (newEmail.isNotEmpty && (!newEmail.contains('@') || !newEmail.contains('.'))) {
      if (showSuccessSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a valid email address.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    setState(() => _isSavingContact = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      final savedRow = await SupabaseService.upsertMemberProfile(
        memberId: _memberRowId,
        uid: user?.uid,
        authEmail: user?.email,
        updates: {
          'email': newEmail.isNotEmpty ? newEmail : null,
          'phone': newPhone.isNotEmpty ? newPhone : null,
          'address': newAddress.isNotEmpty ? newAddress : null,
        },
        insertDefaults: {
          'full_name': _name,
          if (_studentId.isNotEmpty) 'student_id': _studentId,
          if (_department.isNotEmpty) 'department': _department,
        },
      );

      if (!mounted) return;
      setState(() {
        if (savedRow['id'] != null) {
          _memberRowId = savedRow['id'];
        }
        _email = newEmail;
        _phone = newPhone;
        _address = newAddress;
        _hasAutoSaved = true;
        if (closeEditor) {
          _isEditingContact = false;
        }
      });

      if (showSuccessSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Contact information saved to Supabase!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save contact info: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingContact = false);
      }
    }
  }

  Future<void> _confirmDeleteContactInfo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Contact Info'),
        content: const Text(
          'Are you sure you want to delete all saved contact information (email, mobile number, and address) from Supabase?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _deleteContactInfo();
  }

  Future<void> _deleteContactInfo() async {
    setState(() => _isSavingContact = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (_memberRowId != null || (user?.email ?? '').isNotEmpty || (user?.uid ?? '').isNotEmpty) {
        final savedRow = await SupabaseService.upsertMemberProfile(
          memberId: _memberRowId,
          uid: user?.uid,
          authEmail: user?.email,
          updates: {
            'email': null,
            'phone': null,
            'address': null,
          },
          insertDefaults: {
            'full_name': _name,
          },
        );
        if (savedRow['id'] != null) {
          _memberRowId = savedRow['id'];
        }
      }

      if (!mounted) return;
      setState(() {
        _email = '';
        _phone = '';
        _address = '';
        _emailController.clear();
        _phoneController.clear();
        _addressController.clear();
        _isEditingContact = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contact information deleted!'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete contact info: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingContact = false);
      }
    }
  }

  Future<void> _updateMonthlyGoal(int monthlyGoal) async {
    final nextMonthlyGoal = monthlyGoal.clamp(1, 9999);

    setState(() {
      _monthlyGoal = nextMonthlyGoal;
      _isSavingGoal = true;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      final savedRow = await SupabaseService.upsertMemberProfile(
        memberId: _memberRowId,
        uid: user?.uid,
        authEmail: user?.email,
        updates: {
          'monthly_goal': nextMonthlyGoal,
        },
        insertDefaults: {
          'full_name': _name,
          if (_email.isNotEmpty) 'email': _email,
        },
      );
      if (mounted && savedRow['id'] != null) {
        setState(() => _memberRowId = savedRow['id']);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save monthly goal: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingGoal = false);
      }
    }
  }

  Future<void> _showEditMonthlyGoalDialog() async {
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => _MonthlyGoalDialog(initialGoal: _monthlyGoal),
    );

    if (result != null && mounted) {
      await _updateMonthlyGoal(result);
    }
  }

  Future<void> _pickProfilePhoto() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 45,
        maxWidth: 600,
      );

      if (pickedFile == null) return;

      setState(() {
        _isUpdatingPhoto = true;
        _localImagePath = pickedFile.path;
      });

      final bytes = await File(pickedFile.path).readAsBytes();
      final encodedBase64 = base64Encode(bytes);

      final user = FirebaseAuth.instance.currentUser;
      final savedRow = await SupabaseService.upsertMemberProfile(
        memberId: _memberRowId,
        uid: user?.uid,
        authEmail: user?.email,
        updates: {'photo_base64': encodedBase64},
        insertDefaults: {
          'full_name': _name,
          if (_email.isNotEmpty) 'email': _email,
        },
      );

      if (!mounted) return;
      setState(() {
        if (savedRow['id'] != null) _memberRowId = savedRow['id'];
        _photoBase64 = encodedBase64;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo updated!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not pick photo: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingPhoto = false);
      }
    }
  }

  Future<void> _deleteProfilePhoto() async {
    setState(() => _isUpdatingPhoto = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (_memberRowId != null || (user?.email ?? '').isNotEmpty || (user?.uid ?? '').isNotEmpty) {
        await SupabaseService.upsertMemberProfile(
          memberId: _memberRowId,
          uid: user?.uid,
          authEmail: user?.email,
          updates: {'photo_base64': null},
          insertDefaults: {'full_name': _name},
        );
      }

      if (!mounted) return;
      setState(() {
        _photoBase64 = null;
        _localImagePath = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo removed!'),
          backgroundColor: Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to remove photo: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingPhoto = false);
      }
    }
  }

  void _showPhotoOptions() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool hasPhoto =
        (_photoBase64 != null && _photoBase64!.isNotEmpty) ||
            (_localImagePath != null && _localImagePath!.isNotEmpty);

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? Theme.of(context).cardColor : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.blue.shade900.withValues(alpha: 0.4)
                          : Colors.blue.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.photo_library_outlined,
                      color: isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700,
                      size: 22,
                    ),
                  ),
                  title: const Text(
                    'Choose Photo',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Select a photo from your device gallery',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickProfilePhoto();
                  },
                ),
                if (hasPhoto) ...[
                  const Divider(height: 8, indent: 16, endIndent: 16),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        color: Colors.redAccent,
                        size: 22,
                      ),
                    ),
                    title: const Text(
                      'Remove Photo',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: Colors.redAccent,
                      ),
                    ),
                    subtitle: const Text(
                      'Revert back to your initials avatar',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _deleteProfilePhoto();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatarWidget() {
    Widget avatar;

    if (_photoBase64 != null && _photoBase64!.isNotEmpty) {
      try {
        final decodedBytes = base64Decode(_photoBase64!);
        avatar = CircleAvatar(
          radius: 40,
          backgroundImage: MemoryImage(decodedBytes),
        );
      } catch (_) {
        avatar = _buildInitialsAvatar();
      }
    } else if (_localImagePath != null && _localImagePath!.isNotEmpty) {
      avatar = CircleAvatar(
        radius: 40,
        backgroundImage: FileImage(File(_localImagePath!)),
      );
    } else {
      avatar = _buildInitialsAvatar();
    }

    return Stack(
      children: [
        GestureDetector(
          onTap: _isUpdatingPhoto ? null : _showPhotoOptions,
          child: avatar,
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: GestureDetector(
            onTap: _isUpdatingPhoto ? null : _showPhotoOptions,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.blue.shade700,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: _isUpdatingPhoto
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.camera_alt_outlined,
                      size: 13,
                      color: Colors.white,
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInitialsAvatar() {
    return CircleAvatar(
      radius: 40,
      backgroundColor: Colors.blue.shade100,
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: Colors.blue.shade900,
        ),
      ),
    );
  }

  void _showAdminInformationDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                Icons.admin_panel_settings_outlined,
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Admin Information',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
              future: FirebaseFirestore.instance
                  .collection('users')
                  .where('role', isEqualTo: 'admin')
                  .get(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Text(
                    'Could not load admin information: ${snapshot.error}',
                    style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No admin contact information available.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: docs.map((doc) {
                      final data = doc.data();
                      final name = (data['fullName'] ??
                              data['full_name'] ??
                              data['name'] ??
                              'Library Admin')
                          .toString()
                          .trim();
                      final email = (data['email'] ?? '').toString().trim();
                      final phone = (data['phone'] ?? '').toString().trim();

                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white10 : Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark ? Colors.grey.shade700 : Colors.blue.shade100,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _adminInfoRow(Icons.person_outline, 'Name', name),
                            const SizedBox(height: 8),
                            _adminInfoRow(
                              Icons.email_outlined,
                              'Email',
                              email.isNotEmpty ? email : 'Not provided',
                            ),
                            const SizedBox(height: 8),
                            _adminInfoRow(
                              Icons.phone_outlined,
                              'Phone',
                              phone.isNotEmpty ? phone : 'Not provided',
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _adminInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: Colors.blue.shade700),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              Text(
                value,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
          'My Profile',
          style: TextStyle(
            color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        backgroundColor: isDark ? null : Colors.white,
        elevation: 0,
        actions: [
          const DarkModeToggleButton(),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert,
              color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
            ),
            tooltip: 'More options',
            onSelected: (value) {
              if (value == 'admin_info') {
                _showAdminInformationDialog();
              } else if (value == 'settings') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SettingsScreen(roleLabel: 'Member'),
                  ),
                );
              } else if (value == 'refresh') {
                _loadMemberProfile();
              } else if (value == 'photo') {
                _showPhotoOptions();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'admin_info',
                child: Row(
                  children: [
                    Icon(Icons.admin_panel_settings_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('Admin Information'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(Icons.settings_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('Settings'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'refresh',
                child: Row(
                  children: [
                    Icon(Icons.refresh, size: 18),
                    SizedBox(width: 10),
                    Text('Refresh Profile'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'photo',
                child: Row(
                  children: [
                    Icon(Icons.photo_camera_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('Profile Photo'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: _isLoadingProfile
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadMemberProfile,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (_profileLoadError != null)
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
                                _profileLoadError!,
                                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadMemberProfile,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
            // Top Profile Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? Theme.of(context).cardColor : Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _buildAvatarWidget(),
                  const SizedBox(height: 12),
                  Text(
                    _name,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _email,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: Colors.blue.shade700),
                        const SizedBox(width: 6),
                        Text(
                          [
                            _studentId.isNotEmpty
                                ? 'Active Member #$_studentId'
                                : 'Active Member',
                            if (_department.isNotEmpty) _department,
                          ].join(' • '),
                          style: TextStyle(
                            color: Colors.blue.shade700,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Contact Info Card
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.contacts_outlined, color: Colors.blue.shade700, size: 18),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Contact Info',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!_isEditingContact)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () {
                            setState(() {
                              _emailController.text = _email;
                              _phoneController.text = _phone;
                              _addressController.text = _address;
                              _hasAutoSaved = false;
                              _isEditingContact = true;
                            });
                          },
                          icon: const Icon(Icons.edit_outlined, size: 14),
                          label: const Text(
                            'Edit',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isSavingContact)
                              const Text(
                                'Saving...',
                                style: TextStyle(fontSize: 12, color: Colors.blue),
                              )
                            else if (_hasAutoSaved)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.check_circle, size: 14, color: Colors.green),
                                  SizedBox(width: 4),
                                  Text(
                                    'Saved',
                                    style: TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (!_isEditingContact) ...[
                    _buildContactInfoRow(
                      icon: Icons.email_outlined,
                      label: 'EMAIL ADDRESS',
                      value: _email,
                      isDark: isDark,
                    ),
                    const Divider(height: 24),
                    _buildContactInfoRow(
                      icon: Icons.phone_outlined,
                      label: 'MOBILE NUMBER',
                      value: _phone,
                      isDark: isDark,
                    ),
                    const Divider(height: 24),
                    _buildContactInfoRow(
                      icon: Icons.location_on_outlined,
                      label: 'ADDRESS',
                      value: _address,
                      isDark: isDark,
                    ),
                  ] else ...[
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      onChanged: (_) => _scheduleAutoSave(),
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: _emailController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Delete email',
                                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                onPressed: _isSavingContact
                                    ? null
                                    : () {
                                        _emailController.clear();
                                        _scheduleAutoSave();
                                      },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      onChanged: (_) => _scheduleAutoSave(),
                      decoration: InputDecoration(
                        labelText: 'Mobile Number',
                        prefixIcon: const Icon(Icons.phone_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: _phoneController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Delete mobile number',
                                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                onPressed: _isSavingContact
                                    ? null
                                    : () {
                                        _phoneController.clear();
                                        _scheduleAutoSave();
                                      },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _addressController,
                      keyboardType: TextInputType.streetAddress,
                      maxLines: 2,
                      onChanged: (_) => _scheduleAutoSave(),
                      decoration: InputDecoration(
                        labelText: 'Address',
                        prefixIcon: const Icon(Icons.location_on_outlined),
                        border: const OutlineInputBorder(),
                        suffixIcon: _addressController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Delete address',
                                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                onPressed: _isSavingContact
                                    ? null
                                    : () {
                                        _addressController.clear();
                                        _scheduleAutoSave();
                                      },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: Colors.grey.shade400),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _isSavingContact
                                ? null
                                : () {
                                    _autoSaveTimer?.cancel();
                                    setState(() {
                                      _emailController.text = _email;
                                      _phoneController.text = _phone;
                                      _addressController.text = _address;
                                      _isEditingContact = false;
                                    });
                                  },
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue.shade700,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              elevation: 0,
                            ),
                            onPressed: _isSavingContact
                                ? null
                                : () => _saveContactInfo(
                                      closeEditor: true,
                                      showSuccessSnackBar: true,
                                    ),
                            icon: _isSavingContact
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check, color: Colors.white, size: 18),
                            label: Text(
                              _isSavingContact ? 'Saving...' : 'Done',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          side: const BorderSide(color: Colors.redAccent),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isSavingContact ? null : _confirmDeleteContactInfo,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text(
                          'Delete All Contact Info',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Reading History Card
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.menu_book_outlined, color: Colors.blue.shade700, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Reading History',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const MemberHistoryScreen()),
                          );
                        },
                        child: Text(
                          'View All',
                          style: TextStyle(
                            color: Colors.blue.shade700,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MemberHistoryScreen()),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: isDark ? Colors.grey.shade800 : Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(Icons.book, color: Colors.blue.shade700, size: 18),
                                    const Text('Archived', style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text('$_booksRead', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900)),
                                const SizedBox(height: 2),
                                Text('Total Books Read', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const MemberHistoryScreen()),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: isDark ? Colors.grey.shade800 : Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(Icons.swap_horiz, color: Colors.blue.shade700, size: 18),
                                    Text('Active', style: TextStyle(color: Colors.blue.shade700, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text('$_borrowedNow', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900)),
                                const SizedBox(height: 2),
                                Text('Borrowed Now', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Monthly Goal',
                            style: TextStyle(color: Colors.grey.shade700, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: _showEditMonthlyGoalDialog,
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.blue.shade900.withValues(alpha: 0.35) : Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$_monthlyGoal books',
                                    style: TextStyle(
                                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade700,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 12,
                                    color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade700,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: _monthlyGoal > 1
                                ? () => _updateMonthlyGoal(_monthlyGoal - 1)
                                : null,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.white10 : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(
                                Icons.remove,
                                size: 13,
                                color: _monthlyGoal > 1 ? (isDark ? Colors.white : Colors.black87) : Colors.grey,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () => _updateMonthlyGoal(_monthlyGoal + 1),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade700,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.add, size: 13, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        _isSavingGoal
                            ? 'Saving...'
                            : _booksRead >= _monthlyGoal
                                ? 'Goal reached!'
                                : '${_monthlyGoal - _booksRead} to go',
                        style: TextStyle(
                          color: _booksRead >= _monthlyGoal ? Colors.green : Colors.blue.shade700,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: _monthlyGoal > 0 ? (_booksRead / _monthlyGoal).clamp(0.0, 1.0) : 0.0,
                      minHeight: 8,
                      backgroundColor: Colors.blue.shade50,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _booksRead >= _monthlyGoal ? Colors.green : Colors.blue.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 4, // Profile selected
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          if (index == 0) { // Home
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberDashboardScreen()));
          } else if (index == 1) { // Catalog
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberCatalogScreen()));
          } else if (index == 2) { // My Books / History
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberHistoryScreen()));
          } else if (index == 3) { // Alerts
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberNotificationScreen()));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Catalog'),
          BottomNavigationBarItem(icon: Icon(Icons.book_outlined), label: 'My Books'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildContactInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
  }) {
    final bool isEmpty = value.trim().isEmpty;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDark ? Colors.blue.shade900.withValues(alpha: 0.35) : Colors.blue.shade50,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                isEmpty ? 'Not set' : value,
                style: TextStyle(
                  fontWeight: isEmpty ? FontWeight.normal : FontWeight.bold,
                  fontSize: 14,
                  color: isEmpty ? Colors.grey : null,
                  fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MonthlyGoalDialog extends StatefulWidget {
  final int initialGoal;

  const _MonthlyGoalDialog({required this.initialGoal});

  @override
  State<_MonthlyGoalDialog> createState() => _MonthlyGoalDialogState();
}

class _MonthlyGoalDialogState extends State<_MonthlyGoalDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initialGoal}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set Monthly Goal'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Number of books',
          hintText: 'e.g. 10',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.flag_outlined),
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
            final parsed = int.tryParse(_controller.text.trim());
            if (parsed == null || parsed <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please enter a valid number (1 or more).'),
                  backgroundColor: Colors.redAccent,
                ),
              );
              return;
            }
            Navigator.pop(context, parsed);
          },
          child: const Text('Save', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

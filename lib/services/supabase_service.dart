import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Convenient global reference to the Supabase client
final supabase = Supabase.instance.client;

class SupabaseService {
  static SupabaseClient get client => Supabase.instance.client;

  // ----------------------------------------------------
  // In-Memory Caches for Instant Screen Rendering
  // ----------------------------------------------------
  static List<Map<String, dynamic>>? _cachedBooks;
  static Map<String, dynamic>? _cachedMemberProfile;
  static String? _cachedMemberKey;
  static ({
    Map<String, dynamic>? profile,
    List<Map<String, dynamic>> activeLoans,
    int pendingRequests,
    int readyReservations,
    double outstandingFines,
  })? _cachedMemberDashboard;
  static ({int totalBooks, int totalMembers, int totalRequests, double totalFines})?
      _cachedAdminStats;
  static bool? _finesTableAvailable;

  static List<Map<String, dynamic>>? getCachedBooks() => _cachedBooks;
  static Map<String, dynamic>? getCachedMemberProfile() => _cachedMemberProfile;
  static ({int totalBooks, int totalMembers, int totalRequests, double totalFines})?
      getCachedAdminStats() => _cachedAdminStats;
  static ({
    Map<String, dynamic>? profile,
    List<Map<String, dynamic>> activeLoans,
    int pendingRequests,
    int readyReservations,
    double outstandingFines,
  })? getCachedMemberDashboard() => _cachedMemberDashboard;

  static void invalidateBooksCache() => _cachedBooks = null;

  // ----------------------------------------------------
  // Books Collection / Table
  // ----------------------------------------------------
  /// Fetch all books ordered by creation date descending
  static Future<List<Map<String, dynamic>>> fetchBooks() async {
    try {
      final data = await client
          .from('books')
          .select()
          .order('created_at', ascending: false);
      final list = List<Map<String, dynamic>>.from(data);
      _cachedBooks = list;
      return list;
    } catch (e) {
      debugPrint('Supabase fetchBooks error: $e');
      rethrow;
    }
  }

  /// Check whether an ISBN already exists in the books table
  static Future<bool> checkIsbnExists(
    String isbn, {
    dynamic excludeId,
  }) async {
    final cleanIsbn = isbn.trim();
    if (cleanIsbn.isEmpty) return false;
    try {
      var query = client.from('books').select('id').eq('isbn', cleanIsbn);
      if (excludeId != null) {
        query = query.neq('id', excludeId);
      }
      final List<dynamic> data = await query.limit(1);
      return data.isNotEmpty;
    } catch (e) {
      debugPrint('Supabase checkIsbnExists error: $e');
      return false;
    }
  }

  /// Upload cover image binary to Supabase Storage bucket 'book-covers'
  /// Returns the public URL on success, or null if storage fails/is unavailable.
  static Future<String?> uploadBookCover(
    Uint8List bytes,
    String fileExtension,
  ) async {
    try {
      final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.$fileExtension';
      final filePath = 'books/$fileName';

      String contentType = 'image/jpeg';
      final ext = fileExtension.toLowerCase().replaceAll('.', '');
      if (ext == 'png') {
        contentType = 'image/png';
      } else if (ext == 'webp') {
        contentType = 'image/webp';
      }

      await client.storage.from('book-covers').uploadBinary(
            filePath,
            bytes,
            fileOptions: FileOptions(
              contentType: contentType,
              upsert: true,
            ),
          );

      final publicUrl = client.storage.from('book-covers').getPublicUrl(filePath);
      return publicUrl;
    } catch (e) {
      debugPrint('Supabase uploadBookCover error: $e');
      return null;
    }
  }

  /// Insert a new book record into the 'books' table
  static Future<void> insertBook(Map<String, dynamic> bookData) async {
    try {
      await client.from('books').insert(bookData);
    } catch (e) {
      debugPrint('Supabase insertBook error: $e');
      rethrow;
    }
  }

  /// Update an existing book record
  static Future<void> updateBook(dynamic id, Map<String, dynamic> updates) async {
    try {
      await client.from('books').update(updates).eq('id', id);
    } catch (e) {
      debugPrint('Supabase updateBook error: $e');
      rethrow;
    }
  }

  /// Delete a book record by id
  static Future<void> deleteBook(dynamic id) async {
    try {
      await client.from('books').delete().eq('id', id);
    } catch (e) {
      debugPrint('Supabase deleteBook error: $e');
      rethrow;
    }
  }

  // ----------------------------------------------------
  // Members Collection / Table
  // ----------------------------------------------------
  static Future<List<Map<String, dynamic>>> fetchMembers() async {
    try {
      final data = await client.from('members').select();
      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('Supabase fetchMembers error: $e');
      rethrow;
    }
  }

  static Future<void> insertMember(Map<String, dynamic> memberData) async {
    try {
      await client.from('members').insert(memberData);
    } catch (e) {
      debugPrint('Supabase insertMember error: $e');
      rethrow;
    }
  }

  static Future<void> updateMember(
    dynamic memberId,
    Map<String, dynamic> updates,
  ) async {
    try {
      await client.from('members').update(updates).eq('id', memberId);
    } catch (e) {
      debugPrint('Supabase updateMember error: $e');
      rethrow;
    }
  }

  static Future<bool> setMemberActiveStatus({
    dynamic memberId,
    String? uid,
    String? email,
    required bool isActive,
  }) async {
    try {
      if (memberId != null) {
        final rows = await client
            .from('members')
            .update({'is_active': isActive})
            .eq('id', memberId)
            .select();
        if (rows.isNotEmpty) return true;
      }
      if (uid != null && uid.trim().isNotEmpty) {
        final rows = await client
            .from('members')
            .update({'is_active': isActive})
            .eq('firebase_uid', uid.trim())
            .select();
        if (rows.isNotEmpty) return true;
      }
      if (email != null && email.trim().isNotEmpty) {
        final rows = await client
            .from('members')
            .update({'is_active': isActive})
            .ilike('email', email.trim())
            .select();
        if (rows.isNotEmpty) return true;
      }
      return false;
    } catch (e) {
      debugPrint('Supabase setMemberActiveStatus error: $e');
      return false;
    }
  }

  /// Ensures a member (from Firebase Auth / Firestore) exists in Supabase `members` table.
  /// Inserts if missing, or updates missing fields if already present.
  static Future<void> syncMemberToSupabase({
    required String uid,
    required String fullName,
    required String email,
    String studentId = '',
    String department = '',
    String institution = '',
    String phone = '',
    String photoBase64 = '',
  }) async {
    try {
      final existing = await fetchMemberProfile(uid: uid, email: email);
      final updates = <String, dynamic>{
        if (uid.trim().isNotEmpty) 'firebase_uid': uid.trim(),
        if (fullName.trim().isNotEmpty) 'full_name': fullName.trim(),
        if (email.trim().isNotEmpty) 'email': email.trim(),
        if (studentId.trim().isNotEmpty) 'student_id': studentId.trim(),
        if (department.trim().isNotEmpty) 'department': department.trim(),
        if (institution.trim().isNotEmpty) 'institution': institution.trim(),
        if (phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (photoBase64.trim().isNotEmpty) 'photo_base64': photoBase64.trim(),
      };
      if (existing != null && existing['id'] != null) {
        // Fill in any blank fields without overwriting user-edited ones
        final patch = <String, dynamic>{};
        if ((existing['firebase_uid'] ?? '').toString().trim().isEmpty && uid.trim().isNotEmpty) {
          patch['firebase_uid'] = uid.trim();
        }
        if ((existing['full_name'] ?? '').toString().trim().isEmpty && fullName.trim().isNotEmpty) {
          patch['full_name'] = fullName.trim();
        }
        if ((existing['student_id'] ?? '').toString().trim().isEmpty && studentId.trim().isNotEmpty) {
          patch['student_id'] = studentId.trim();
        }
        if ((existing['department'] ?? '').toString().trim().isEmpty && department.trim().isNotEmpty) {
          patch['department'] = department.trim();
        }
        if ((existing['institution'] ?? '').toString().trim().isEmpty && institution.trim().isNotEmpty) {
          patch['institution'] = institution.trim();
        }
        if ((existing['photo_base64'] ?? '').toString().trim().isEmpty && photoBase64.trim().isNotEmpty) {
          patch['photo_base64'] = photoBase64.trim();
        }
        if (patch.isNotEmpty) {
          try {
            await client.from('members').update(patch).eq('id', existing['id']);
          } catch (_) {
            patch.remove('institution');
            if (patch.isNotEmpty) {
              await client.from('members').update(patch).eq('id', existing['id']);
            }
          }
        }
      } else {
        try {
          await client.from('members').insert({
            ...updates,
            'is_active': true,
          });
        } catch (_) {
          final fallback = Map<String, dynamic>.from(updates)..remove('institution');
          await client.from('members').insert({
            ...fallback,
            'is_active': true,
          });
        }
      }
    } catch (e) {
      debugPrint('Supabase syncMemberToSupabase error: $e');
    }
  }

  /// Fetch a single member profile from Supabase 'members' table.
  /// Matches by [uid] (`firebase_uid`) first if available, then by [email].
  static Future<Map<String, dynamic>?> fetchMemberProfile({
    String? uid,
    String? email,
  }) async {
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = (email ?? '').trim();

    if (cleanUid.isNotEmpty) {
      try {
        final rows = await client
            .from('members')
            .select()
            .eq('firebase_uid', cleanUid)
            .limit(1);
        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isNotEmpty) return list.first;
      } catch (e) {
        // Column 'firebase_uid' may not exist in older schemas; fall back to email.
        debugPrint('Supabase fetchMemberProfile by uid skipped: $e');
      }
    }

    if (cleanEmail.isNotEmpty) {
      try {
        final rows = await client
            .from('members')
            .select()
            .ilike('email', cleanEmail)
            .limit(1);
        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isNotEmpty) return list.first;
      } catch (e) {
        debugPrint('Supabase fetchMemberProfile by email error: $e');
        rethrow;
      }
    }

    return null;
  }

  /// Update an existing member row by [memberId], or insert a new member row if [memberId] is null.
  /// Returns the saved row from Supabase.
  static Future<Map<String, dynamic>> upsertMemberProfile({
    dynamic memberId,
    String? uid,
    String? authEmail,
    required Map<String, dynamic> updates,
    Map<String, dynamic>? insertDefaults,
  }) async {
    if (memberId != null) {
      final rows = await client
          .from('members')
          .update(updates)
          .eq('id', memberId)
          .select()
          .limit(1);
      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isNotEmpty) return list.first;
      return {...updates, 'id': memberId};
    }

    // Try finding existing row first before inserting
    final existing = await fetchMemberProfile(uid: uid, email: authEmail);
    if (existing != null && existing['id'] != null) {
      final rows = await client
          .from('members')
          .update(updates)
          .eq('id', existing['id'])
          .select()
          .limit(1);
      final list = List<Map<String, dynamic>>.from(rows);
      if (list.isNotEmpty) return list.first;
      return {...existing, ...updates};
    }

    final payload = <String, dynamic>{
      ...?insertDefaults,
      ...updates,
    };

    if ((uid ?? '').trim().isNotEmpty) {
      try {
        final rows = await client
            .from('members')
            .insert({...payload, 'firebase_uid': uid!.trim()})
            .select()
            .limit(1);
        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isNotEmpty) return list.first;
      } catch (e) {
        debugPrint('Supabase insert with firebase_uid failed, retrying without: $e');
      }
    }

    final rows = await client.from('members').insert(payload).select().limit(1);
    final list = List<Map<String, dynamic>>.from(rows);
    return list.isNotEmpty ? list.first : payload;
  }

  /// Computes a member's reading stats (`booksRead` from returned borrows and
  /// `borrowedNow` from active borrows) from Supabase borrow/circulation tables,
  /// falling back to the stored values on the `members` row if no borrow table exists.
  static Future<({int booksRead, int borrowedNow})> fetchMemberReadingStats({
    dynamic memberId,
    String? uid,
    String? email,
    String? studentId,
    int fallbackBooksRead = 0,
    int fallbackBorrowedNow = 0,
  }) async {
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = (email ?? '').trim().toLowerCase();
    final cleanStudentId = (studentId ?? '').trim().toLowerCase();
    final cleanMemberId = memberId?.toString().trim() ?? '';

    for (final table in ['borrow_records', 'borrows', 'circulation']) {
      try {
        final rows = await client.from(table).select();
        final list = List<Map<String, dynamic>>.from(rows);
        final memberRows = list.where((r) {
          final rMemberId = (r['member_id'] ?? r['memberId'] ?? '').toString().trim();
          final rUid = (r['firebase_uid'] ?? r['uid'] ?? '').toString().trim();
          final rEmail = (r['email'] ?? r['member_email'] ?? '').toString().trim().toLowerCase();
          final rStudentId = (r['student_id'] ?? r['studentId'] ?? '').toString().trim().toLowerCase();

          if (cleanMemberId.isNotEmpty && rMemberId == cleanMemberId) return true;
          if (cleanUid.isNotEmpty && rUid == cleanUid) return true;
          if (cleanEmail.isNotEmpty && rEmail == cleanEmail) return true;
          if (cleanStudentId.isNotEmpty && rStudentId == cleanStudentId) return true;
          return false;
        }).toList();

        int booksRead = 0;
        int borrowedNow = 0;
        for (final row in memberRows) {
          final status = (row['status'] ?? '').toString().toLowerCase().trim();
          if (status == 'returned' || status == 'completed' || status == 'archived') {
            booksRead++;
          } else if (status == 'borrowed' ||
              status == 'issued' ||
              status == 'active' ||
              status == 'overdue' ||
              status.isEmpty) {
            borrowedNow++;
          }
        }
        return (booksRead: booksRead, borrowedNow: borrowedNow);
      } catch (_) {
        // Try next candidate borrow table name
      }
    }

    return (booksRead: fallbackBooksRead, borrowedNow: fallbackBorrowedNow);
  }

  static bool _rowBelongsToMember(
    Map<String, dynamic> row, {
    required String memberId,
    required String uid,
    required String email,
    required String studentId,
  }) {
    final rMemberId = (row['member_id'] ?? row['memberId'] ?? '').toString().trim();
    final rUid = (row['firebase_uid'] ?? row['uid'] ?? '').toString().trim();
    final rEmail = (row['email'] ?? row['member_email'] ?? '').toString().trim().toLowerCase();
    final rStudentId = (row['student_id'] ?? row['studentId'] ?? '').toString().trim().toLowerCase();

    if (memberId.isNotEmpty && rMemberId == memberId) return true;
    if (uid.isNotEmpty && rUid == uid) return true;
    if (email.isNotEmpty && rEmail == email) return true;
    if (studentId.isNotEmpty && rStudentId == studentId) return true;
    return false;
  }

  /// Fetches all dashboard data for a member from Supabase:
  /// profile (`members`), active loans (`borrow_records`/`borrows`/`circulation`),
  /// requests/reservations (`requests`/`reservations`), and unpaid fines (`fines`/`fine_records`).
  static Future<({
    Map<String, dynamic>? profile,
    List<Map<String, dynamic>> activeLoans,
    int pendingRequests,
    int readyReservations,
    double outstandingFines,
  })> fetchMemberDashboardData({
    String? uid,
    String? email,
  }) async {
    final profileFuture = fetchMemberProfile(uid: uid, email: email);
    final loansFuture = () async {
      try {
        final rows = await client.from('borrow_records').select();
        return List<Map<String, dynamic>>.from(rows);
      } catch (_) {
        return <Map<String, dynamic>>[];
      }
    }();
    final requestsFuture = () async {
      try {
        final rows = await client.from('requests').select();
        return List<Map<String, dynamic>>.from(rows);
      } catch (_) {
        return <Map<String, dynamic>>[];
      }
    }();
    final finesFuture = () async {
      if (_finesTableAvailable == false) return <Map<String, dynamic>>[];
      for (final table in ['fines', 'fine_records']) {
        try {
          final rows = await client.from(table).select();
          _finesTableAvailable = true;
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {}
      }
      _finesTableAvailable = false;
      return <Map<String, dynamic>>[];
    }();

    final results = await Future.wait<dynamic>([
      profileFuture,
      loansFuture,
      requestsFuture,
      finesFuture,
    ]);

    final profile = results[0] as Map<String, dynamic>?;
    final allLoans = results[1] as List<Map<String, dynamic>>;
    final allRequests = results[2] as List<Map<String, dynamic>>;
    final allFines = results[3] as List<Map<String, dynamic>>;

    if (profile != null) {
      _cachedMemberProfile = profile;
      _cachedMemberKey = (uid ?? email ?? '').trim().toLowerCase();
    }

    final memberId = profile?['id']?.toString().trim() ?? '';
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim().toLowerCase();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim().toLowerCase();

    final activeLoans = allLoans.where((r) {
      if (!_rowBelongsToMember(
        r,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        return false;
      }
      final status = (r['status'] ?? '').toString().toLowerCase().trim();
      return status.isEmpty ||
          status == 'borrowed' ||
          status == 'issued' ||
          status == 'active' ||
          status == 'overdue';
    }).toList();

    int pendingRequests = 0;
    int readyReservations = 0;
    for (final row in allRequests) {
      if (!_rowBelongsToMember(
        row,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        continue;
      }
      final status = (row['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'ready' || status == 'approved' || status == 'available') {
        readyReservations++;
      } else if (status.isEmpty || status == 'pending' || status == 'requested') {
        pendingRequests++;
      }
    }

    final memberFines = allFines.where((row) => _rowBelongsToMember(
          row,
          memberId: memberId,
          uid: cleanUid,
          email: cleanEmail,
          studentId: cleanStudentId,
        )).toList();

    double outstandingFines = 0.0;
    final Set<String> settledTitles = {};
    final Set<String> recordedUnpaidTitles = {};

    for (final row in memberFines) {
      final status = (row['status'] ?? '').toString().toLowerCase().trim();
      final titleKey = (row['book_title'] ?? '').toString().trim().toLowerCase();
      if (status == 'waived' || status == 'paid' || status == 'collected') {
        if (titleKey.isNotEmpty) settledTitles.add(titleKey);
        continue;
      }
      if (titleKey.isNotEmpty) recordedUnpaidTitles.add(titleKey);
      final rawAmount = row['amount'];
      if (rawAmount is num) {
        outstandingFines += rawAmount.toDouble();
      } else if (rawAmount != null) {
        outstandingFines += double.tryParse(rawAmount.toString()) ?? 0.0;
      }
    }

    // Add automatic 5 Taka/day fine for overdue active loans not yet recorded/paid
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final loan in activeLoans) {
      final rawDue = (loan['due_date'] ?? loan['dueDate'] ?? loan['return_date'] ?? '')
          .toString()
          .trim();
      final parsedDue = DateTime.tryParse(rawDue);
      if (parsedDue == null) continue;
      final dueDay = DateTime(parsedDue.year, parsedDue.month, parsedDue.day);
      final overdueDays = today.difference(dueDay).inDays;
      if (overdueDays > 0) {
        final titleKey = (loan['book_title'] ?? loan['title'] ?? '').toString().trim().toLowerCase();
        if (settledTitles.contains(titleKey) || recordedUnpaidTitles.contains(titleKey)) {
          continue;
        }
        outstandingFines += overdueDays * 5.0;
      }
    }

    final dashboard = (
      profile: profile,
      activeLoans: activeLoans,
      pendingRequests: pendingRequests,
      readyReservations: readyReservations,
      outstandingFines: outstandingFines,
    );
    _cachedMemberDashboard = dashboard;
    return dashboard;
  }

  /// Fetches member notifications from Supabase:
  /// 1. Stored rows in `notifications` table
  /// 2. Accepted borrow requests in `requests` / `reservations` -> "Your book is ready, Please collect from library"
  /// 3. Active loans in `borrow_records` / `borrows` / `circulation` due in 1 day (or today/overdue) -> "Due date + book Name"
  static Future<List<Map<String, dynamic>>> fetchMemberNotifications({
    String? uid,
    String? email,
  }) async {
    final results = await Future.wait<dynamic>([
      fetchMemberProfile(uid: uid, email: email),
      () async {
        try {
          final rows = await client
              .from('notifications')
              .select()
              .order('created_at', ascending: false);
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }(),
      () async {
        try {
          final rows = await client.from('requests').select();
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }(),
      () async {
        try {
          final rows = await client.from('borrow_records').select();
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }(),
    ]);

    final profile = results[0] as Map<String, dynamic>?;
    final storedNotifications = results[1] as List<Map<String, dynamic>>;
    final requestRows = results[2] as List<Map<String, dynamic>>;
    final borrowRows = results[3] as List<Map<String, dynamic>>;

    final memberId = profile?['id']?.toString().trim() ?? '';
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim().toLowerCase();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim().toLowerCase();

    final List<Map<String, dynamic>> notifications = [];
    final Set<String> seenKeys = {};

    // 1. Stored notifications in 'notifications' table
    for (final row in storedNotifications) {
      final target = (row['target'] ?? '').toString().toLowerCase().trim();
      if (target == 'admin') continue;
      final isBroadcast = target == 'all';
      final belongs = isBroadcast ||
          _rowBelongsToMember(
            row,
            memberId: memberId,
            uid: cleanUid,
            email: cleanEmail,
            studentId: cleanStudentId,
          );
      if (!belongs) continue;

      final type = (row['type'] ?? 'general').toString().trim();
      final bookTitle = (row['book_title'] ?? row['bookTitle'] ?? '').toString().trim();
      final title = (row['title'] ?? 'Library Notification').toString().trim();
      final message = (row['message'] ?? '').toString().trim();
      seenKeys.add('$type|$bookTitle|$title');

      notifications.add({
        'id': row['id'],
        'isStored': true,
        'type': type,
        'title': title,
        'message': message,
        'book_title': bookTitle,
        'is_read': row['is_read'] == true,
        'created_at': (row['created_at'] ?? '').toString(),
      });
    }

    // 2. Accepted borrow requests -> "Your book is ready, Please collect from library"
    for (final row in requestRows) {
      if (!_rowBelongsToMember(
        row,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        continue;
      }
      final status = (row['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'accepted' || status == 'approved' || status == 'ready' || status == 'available') {
        final bookTitle = (row['book_title'] ?? row['title'] ?? row['bookName'] ?? 'Requested Book')
            .toString()
            .trim();
        final key = 'request_accepted|$bookTitle|';
        if (seenKeys.any((k) => k.startsWith('request_accepted|$bookTitle|'))) {
          continue;
        }
        seenKeys.add(key);
        notifications.add({
          'id': 'req_${row['id']}',
          'isStored': false,
          'type': 'request_accepted',
          'title': bookTitle,
          'message': 'Your book is ready, Please collect from library',
          'book_title': bookTitle,
          'is_read': false,
          'created_at': (row['updated_at'] ?? row['created_at'] ?? '').toString(),
        });
      }
    }

    // 3. Active loans due in 1 day (or today / overdue) -> "Due date + book Name"
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final row in borrowRows) {
      if (!_rowBelongsToMember(
        row,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        continue;
      }
      final status = (row['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'returned' || status == 'completed' || status == 'archived') {
        continue;
      }
      final rawDue = (row['due_date'] ?? row['dueDate'] ?? row['return_date'] ?? row['returnDate'] ?? '')
          .toString()
          .trim();
      final parsedDue = DateTime.tryParse(rawDue);
      if (parsedDue == null) continue;

      final dueDay = DateTime(parsedDue.year, parsedDue.month, parsedDue.day);
      final daysLeft = dueDay.difference(today).inDays;

      if (daysLeft <= 1) {
        final bookTitle = (row['book_title'] ?? row['title'] ?? row['bookName'] ?? 'Borrowed Book')
            .toString()
            .trim();
        final formattedDate =
            '${parsedDue.year}-${parsedDue.month.toString().padLeft(2, '0')}-${parsedDue.day.toString().padLeft(2, '0')}';
        if (seenKeys.any((k) => k.startsWith('due_reminder|$bookTitle|'))) {
          continue;
        }
        seenKeys.add('due_reminder|$bookTitle|');

        final String prefix = daysLeft == 1
            ? 'Due tomorrow ($formattedDate)'
            : daysLeft == 0
                ? 'Due today ($formattedDate)'
                : 'Overdue since $formattedDate';

        notifications.add({
          'id': 'due_${row['id']}',
          'isStored': false,
          'type': 'due_reminder',
          'title': '$formattedDate • $bookTitle',
          'message': '$prefix — Please return "$bookTitle" to the library.',
          'book_title': bookTitle,
          'due_date': formattedDate,
          'is_read': false,
          'created_at': rawDue,
        });
      }
    }

    return notifications;
  }

  static Future<void> markNotificationRead(dynamic notificationId) async {
    try {
      await client
          .from('notifications')
          .update({'is_read': true})
          .eq('id', notificationId);
    } catch (e) {
      debugPrint('Supabase markNotificationRead error: $e');
    }
  }

  static Future<void> deleteNotification(dynamic notificationId) async {
    try {
      await client.from('notifications').delete().eq('id', notificationId);
    } catch (e) {
      debugPrint('Supabase deleteNotification error: $e');
      rethrow;
    }
  }

  /// Counts how many times each book has been borrowed across `borrow_records` / `borrows` / `circulation`.
  /// Returns maps keyed by stringified `book_id` and lowercased `book_title`.
  static Future<({Map<String, int> byId, Map<String, int> byTitle})>
      fetchBookBorrowCounts() async {
    final Map<String, int> byId = {};
    final Map<String, int> byTitle = {};

    for (final table in ['borrow_records', 'borrows', 'circulation']) {
      try {
        final rows = await client.from(table).select();
        final list = List<Map<String, dynamic>>.from(rows);
        for (final row in list) {
          final bookId = (row['book_id'] ?? row['bookId'] ?? '').toString().trim();
          final title = (row['book_title'] ?? row['title'] ?? row['bookName'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          if (bookId.isNotEmpty) {
            byId[bookId] = (byId[bookId] ?? 0) + 1;
          }
          if (title.isNotEmpty) {
            byTitle[title] = (byTitle[title] ?? 0) + 1;
          }
        }
        break;
      } catch (_) {
        // Try next table
      }
    }

    return (byId: byId, byTitle: byTitle);
  }

  /// Fetches all borrow records (active + completed) and member profile from Supabase
  /// for the "My Books / History" screen.
  static Future<({
    Map<String, dynamic>? profile,
    String? borrowTable,
    List<Map<String, dynamic>> activeLoans,
    List<Map<String, dynamic>> completedLoans,
  })> fetchMemberBorrowHistory({
    String? uid,
    String? email,
  }) async {
    final results = await Future.wait<dynamic>([
      fetchMemberProfile(uid: uid, email: email),
      () async {
        try {
          final rows = await client.from('borrow_records').select();
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }(),
    ]);

    final profile = results[0] as Map<String, dynamic>?;
    final list = results[1] as List<Map<String, dynamic>>;
    final memberId = profile?['id']?.toString().trim() ?? '';
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim().toLowerCase();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim().toLowerCase();

    final List<Map<String, dynamic>> activeLoans = [];
    final List<Map<String, dynamic>> completedLoans = [];

    for (final row in list) {
      if (!_rowBelongsToMember(
        row,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        continue;
      }
      final status = (row['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'returned' || status == 'completed' || status == 'archived') {
        completedLoans.add(row);
      } else {
        activeLoans.add(row);
      }
    }

    return (
      profile: profile,
      borrowTable: 'borrow_records',
      activeLoans: activeLoans,
      completedLoans: completedLoans,
    );
  }

  /// Extends a loan's `due_date` by 7 days in Supabase.
  static Future<DateTime> renewMemberLoan({
    required String table,
    required dynamic loanId,
    required DateTime currentDueDate,
  }) async {
    final newDue = currentDueDate.add(const Duration(days: 7));
    await client
        .from(table)
        .update({'due_date': newDue.toIso8601String()})
        .eq('id', loanId);
    return newDue;
  }

  /// Submits a borrow or reservation request from a member into Supabase `requests` table
  /// with `status: 'pending'` so it appears for Admin approval.
  static Future<void> submitBookRequest({
    String? uid,
    String? email,
    dynamic bookId,
    required String bookTitle,
    String requestType = 'borrow',
  }) async {
    final profile = await fetchMemberProfile(uid: uid, email: email);
    final memberId = profile?['id'];
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim();
    final cleanTitle = bookTitle.trim();

    // Prevent duplicate active/pending requests for the same book by the same member
    try {
      final existing = await client.from('requests').select();
      final list = List<Map<String, dynamic>>.from(existing);
      final alreadyRequested = list.any((r) {
        final belongs = _rowBelongsToMember(
          r,
          memberId: memberId?.toString().trim() ?? '',
          uid: cleanUid,
          email: cleanEmail.toLowerCase(),
          studentId: cleanStudentId.toLowerCase(),
        );
        if (!belongs) return false;
        final status = (r['status'] ?? '').toString().toLowerCase().trim();
        if (status != 'pending' && status != 'accepted' && status != 'ready' && status != 'approved') {
          return false;
        }
        final rBookId = r['book_id']?.toString().trim() ?? '';
        final rTitle = (r['book_title'] ?? '').toString().trim().toLowerCase();
        if (bookId != null && rBookId == bookId.toString().trim()) return true;
        return rTitle == cleanTitle.toLowerCase();
      });

      if (alreadyRequested) {
        throw Exception('You already have an active request for "$cleanTitle".');
      }
    } catch (e) {
      if (e.toString().contains('already have an active request')) rethrow;
    }

    final int? parsedBookId = bookId is int
        ? bookId
        : (bookId != null ? int.tryParse(bookId.toString()) : null);
    final int? parsedMemberId = memberId is int
        ? memberId
        : (memberId != null ? int.tryParse(memberId.toString()) : null);

    await client.from('requests').insert({
      if (parsedMemberId != null) 'member_id': parsedMemberId,
      if (cleanUid.isNotEmpty) 'firebase_uid': cleanUid,
      if (cleanEmail.isNotEmpty) 'email': cleanEmail,
      if (cleanStudentId.isNotEmpty) 'student_id': cleanStudentId,
      if (parsedBookId != null) 'book_id': parsedBookId,
      'book_title': cleanTitle,
      'status': 'pending',
    });

    // Also create an admin notification in Supabase `notifications`
    final memberName =
        (profile?['full_name'] ?? profile?['fullName'] ?? profile?['name'] ?? '')
            .toString()
            .trim();
    final memberLabel = memberName.isNotEmpty
        ? memberName
        : (cleanEmail.isNotEmpty ? cleanEmail : 'A member');
    try {
      await client.from('notifications').insert({
        if (parsedMemberId != null) 'member_id': parsedMemberId,
        if (cleanUid.isNotEmpty) 'firebase_uid': cleanUid,
        if (cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (cleanStudentId.isNotEmpty) 'student_id': cleanStudentId,
        'target': 'admin',
        'type': 'borrow_request',
        'title': 'New Borrow Request: $cleanTitle',
        'message': '$memberLabel requested to borrow "$cleanTitle".',
        'book_title': cleanTitle,
        'is_read': false,
      });
    } catch (e) {
      debugPrint('Supabase admin request notification insert skipped: $e');
    }
  }

  /// Submits a due-date renewal request from a member to Supabase `requests`
  /// and creates an Admin notification in `notifications`.
  static Future<void> submitRenewalRequest({
    String? uid,
    String? email,
    required Map<String, dynamic> loan,
  }) async {
    final profile = await fetchMemberProfile(uid: uid, email: email);
    final memberId = profile?['id'] ?? loan['member_id'];
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email ?? loan['email']) ?? '').toString().trim();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId'] ?? loan['student_id']) ?? '')
            .toString()
            .trim();
    final bookId = loan['book_id'];
    final rawTitle = (loan['book_title'] ?? loan['title'] ?? loan['bookName'] ?? 'Borrowed Book')
        .toString()
        .trim();
    final renewTitle = '[RENEW] $rawTitle';

    // Prevent duplicate pending renewal requests for the same book
    try {
      final existing = await client.from('requests').select();
      final list = List<Map<String, dynamic>>.from(existing);
      final alreadyPending = list.any((r) {
        final belongs = _rowBelongsToMember(
          r,
          memberId: memberId?.toString().trim() ?? '',
          uid: cleanUid,
          email: cleanEmail.toLowerCase(),
          studentId: cleanStudentId.toLowerCase(),
        );
        if (!belongs) return false;
        final status = (r['status'] ?? '').toString().toLowerCase().trim();
        if (status != 'pending' && status.isNotEmpty) return false;
        final rTitle = (r['book_title'] ?? '').toString().trim().toLowerCase();
        return rTitle == renewTitle.toLowerCase();
      });
      if (alreadyPending) {
        throw Exception('Renewal request for "$rawTitle" is already pending admin approval.');
      }
    } catch (e) {
      if (e.toString().contains('already pending')) rethrow;
    }

    final int? parsedBookId = bookId is int
        ? bookId
        : (bookId != null ? int.tryParse(bookId.toString()) : null);
    final int? parsedMemberId = memberId is int
        ? memberId
        : (memberId != null ? int.tryParse(memberId.toString()) : null);

    await client.from('requests').insert({
      if (parsedMemberId != null) 'member_id': parsedMemberId,
      if (cleanUid.isNotEmpty) 'firebase_uid': cleanUid,
      if (cleanEmail.isNotEmpty) 'email': cleanEmail,
      if (cleanStudentId.isNotEmpty) 'student_id': cleanStudentId,
      if (parsedBookId != null) 'book_id': parsedBookId,
      'book_title': renewTitle,
      'status': 'pending',
    });

    final memberName =
        (profile?['full_name'] ?? profile?['fullName'] ?? profile?['name'] ?? '')
            .toString()
            .trim();
    final memberLabel = memberName.isNotEmpty
        ? memberName
        : (cleanEmail.isNotEmpty ? cleanEmail : 'A member');

    try {
      await client.from('notifications').insert({
        if (parsedMemberId != null) 'member_id': parsedMemberId,
        if (cleanUid.isNotEmpty) 'firebase_uid': cleanUid,
        if (cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (cleanStudentId.isNotEmpty) 'student_id': cleanStudentId,
        'target': 'admin',
        'type': 'renewal_request',
        'title': 'Renewal Request: $rawTitle',
        'message': '$memberLabel requested to renew "$rawTitle" (+7 days).',
        'book_title': rawTitle,
        'is_read': false,
      });
    } catch (e) {
      debugPrint('Supabase admin renewal notification insert skipped: $e');
    }
  }

  /// Fetches all borrow/reservation/renewal requests for a specific member from Supabase `requests`.
  static Future<List<Map<String, dynamic>>> fetchMemberRequests({
    String? uid,
    String? email,
  }) async {
    final results = await Future.wait<dynamic>([
      fetchMemberProfile(uid: uid, email: email),
      client.from('requests').select().order('created_at', ascending: false),
    ]);

    final profile = results[0] as Map<String, dynamic>?;
    final rows = List<Map<String, dynamic>>.from(results[1] as List);

    final memberId = profile?['id']?.toString().trim() ?? '';
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim().toLowerCase();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim().toLowerCase();

    return rows.where((r) => _rowBelongsToMember(
          r,
          memberId: memberId,
          uid: cleanUid,
          email: cleanEmail,
          studentId: cleanStudentId,
        )).toList();
  }

  /// Cancels a pending request by deleting it from Supabase `requests`.
  static Future<void> cancelMemberRequest(dynamic requestId) async {
    await client.from('requests').delete().eq('id', requestId);
    _cachedMemberDashboard = null;
    _cachedAdminStats = null;
  }

  // ----------------------------------------------------
  // Admin Notifications & Request Approvals
  // ----------------------------------------------------
  static Future<List<Map<String, dynamic>>> fetchAdminRequests() async {
    try {
      final rows = await client
          .from('requests')
          .select()
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Supabase fetchAdminRequests error: $e');
      rethrow;
    }
  }

  /// Accepts a member's borrow or renewal request and notifies the member in Supabase `notifications`.
  static Future<void> acceptMemberRequest(Map<String, dynamic> request) async {
    final requestId = request['id'];
    if (requestId == null) return;

    await client.from('requests').update({
      'status': 'accepted',
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', requestId);

    final rawBookTitle = (request['book_title'] ?? 'Requested Book').toString().trim();
    final isRenewal = rawBookTitle.startsWith('[RENEW] ');
    final bookTitle = isRenewal
        ? rawBookTitle.replaceFirst('[RENEW] ', '').trim()
        : rawBookTitle;

    final memberId = request['member_id'];
    final firebaseUid = (request['firebase_uid'] ?? '').toString().trim();
    final email = (request['email'] ?? '').toString().trim();
    final studentId = (request['student_id'] ?? '').toString().trim();

    if (isRenewal) {
      String newDueText = '';
      try {
        final rows = await client.from('borrow_records').select();
        for (final row in List<Map<String, dynamic>>.from(rows)) {
          final status = (row['status'] ?? '').toString().toLowerCase().trim();
          if (status == 'returned' || status == 'completed' || status == 'archived') {
            continue;
          }
          final belongs = _rowBelongsToMember(
            row,
            memberId: memberId?.toString().trim() ?? '',
            uid: firebaseUid,
            email: email.toLowerCase(),
            studentId: studentId.toLowerCase(),
          );
          if (!belongs) continue;
          final rowTitle = (row['book_title'] ?? row['title'] ?? '').toString().trim().toLowerCase();
          final sameBook = (request['book_id'] != null &&
                  row['book_id']?.toString() == request['book_id'].toString()) ||
              rowTitle == bookTitle.toLowerCase();
          if (sameBook && row['id'] != null) {
            final currentDue =
                DateTime.tryParse((row['due_date'] ?? '').toString()) ?? DateTime.now();
            final newDue = currentDue.add(const Duration(days: 7));
            await client
                .from('borrow_records')
                .update({'due_date': newDue.toIso8601String()})
                .eq('id', row['id']);
            newDueText =
                '${newDue.year}-${newDue.month.toString().padLeft(2, '0')}-${newDue.day.toString().padLeft(2, '0')}';
            _cachedMemberDashboard = null;
            break;
          }
        }
      } catch (e) {
        debugPrint('Supabase renewal due_date update error: $e');
      }

      await client.from('notifications').insert({
        if (memberId != null) 'member_id': memberId,
        if (firebaseUid.isNotEmpty) 'firebase_uid': firebaseUid,
        if (email.isNotEmpty) 'email': email,
        if (studentId.isNotEmpty) 'student_id': studentId,
        'target': 'member',
        'type': 'renewal_approved',
        'title': 'Renewal Approved: $bookTitle',
        'message': newDueText.isNotEmpty
            ? 'Your due date for "$bookTitle" has been extended to $newDueText.'
            : 'Your due date renewal for "$bookTitle" has been approved (+7 days).',
        'book_title': bookTitle,
        'is_read': false,
      });
      return;
    }

    await client.from('notifications').insert({
      if (memberId != null) 'member_id': memberId,
      if (firebaseUid.isNotEmpty) 'firebase_uid': firebaseUid,
      if (email.isNotEmpty) 'email': email,
      if (studentId.isNotEmpty) 'student_id': studentId,
      'target': 'member',
      'type': 'request_accepted',
      'title': bookTitle,
      'message': 'Your book is ready, Please collect from library',
      'book_title': bookTitle,
      'is_read': false,
    });
  }

  /// Rejects a member's borrow request and notifies the member.
  static Future<void> rejectMemberRequest(Map<String, dynamic> request) async {
    final requestId = request['id'];
    if (requestId == null) return;

    await client.from('requests').update({
      'status': 'rejected',
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', requestId);

    final bookTitle = (request['book_title'] ?? 'Requested Book').toString().trim();
    final memberId = request['member_id'];
    final firebaseUid = (request['firebase_uid'] ?? '').toString().trim();
    final email = (request['email'] ?? '').toString().trim();
    final studentId = (request['student_id'] ?? '').toString().trim();

    await client.from('notifications').insert({
      if (memberId != null) 'member_id': memberId,
      if (firebaseUid.isNotEmpty) 'firebase_uid': firebaseUid,
      if (email.isNotEmpty) 'email': email,
      if (studentId.isNotEmpty) 'student_id': studentId,
      'target': 'member',
      'type': 'general',
      'title': 'Request Declined: $bookTitle',
      'message': 'Your borrow request for "$bookTitle" could not be approved at this time.',
      'book_title': bookTitle,
      'is_read': false,
    });
  }

  /// Sends a broadcast announcement/alert from Admin to all members.
  static Future<void> sendBroadcastNotification({
    required String title,
    required String message,
  }) async {
    await client.from('notifications').insert({
      'target': 'all',
      'type': 'general',
      'title': title.trim(),
      'message': message.trim(),
      'is_read': false,
    });
  }

  /// Sends a direct notice/alert from Admin to an individual member.
  static Future<void> sendDirectMemberNotification({
    required Map<String, dynamic> member,
    required String title,
    required String message,
  }) async {
    final memberId = member['id'];
    final firebaseUid = (member['firebase_uid'] ?? member['uid'] ?? '').toString().trim();
    final email = (member['email'] ?? '').toString().trim();
    final studentId = (member['student_id'] ?? member['studentId'] ?? '').toString().trim();

    await client.from('notifications').insert({
      if (memberId != null) 'member_id': memberId,
      if (firebaseUid.isNotEmpty) 'firebase_uid': firebaseUid,
      if (email.isNotEmpty) 'email': email,
      if (studentId.isNotEmpty) 'student_id': studentId,
      'target': 'member',
      'type': 'general',
      'title': title.trim(),
      'message': message.trim(),
      'is_read': false,
    });
  }

  /// Fetches active loans that are due tomorrow, due today, or overdue for Admin monitoring.
  static Future<List<Map<String, dynamic>>> fetchAdminDueAlerts() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final List<Map<String, dynamic>> alerts = [];

    for (final table in ['borrow_records', 'borrows', 'circulation']) {
      try {
        final rows = await client.from(table).select();
        for (final row in List<Map<String, dynamic>>.from(rows)) {
          final status = (row['status'] ?? '').toString().toLowerCase().trim();
          if (status == 'returned' || status == 'completed' || status == 'archived') {
            continue;
          }
          final rawDue = (row['due_date'] ?? row['dueDate'] ?? row['return_date'] ?? '')
              .toString()
              .trim();
          final parsed = DateTime.tryParse(rawDue);
          if (parsed == null) continue;
          final dueDay = DateTime(parsed.year, parsed.month, parsed.day);
          final daysLeft = dueDay.difference(today).inDays;
          if (daysLeft <= 1) {
            alerts.add({
              ...row,
              'days_left': daysLeft,
              'formatted_due':
                  '${parsed.year}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}',
            });
          }
        }
        break;
      } catch (_) {
        // Try next table
      }
    }
    return alerts;
  }

  // ----------------------------------------------------
  // Circulation: Issue & Return Books
  // ----------------------------------------------------
  static Future<List<Map<String, dynamic>>> fetchAllBorrowRecords() async {
    try {
      final rows = await client
          .from('borrow_records')
          .select()
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Supabase fetchAllBorrowRecords error: $e');
      rethrow;
    }
  }

  /// Issues a book to a member in Supabase:
  /// 1. Inserts into `borrow_records` (`status: 'borrowed'`)
  /// 2. Decrements `books.available_copies` & increments `books.circulation`
  /// 3. Increments `members.borrowed_now`
  static Future<void> issueBookToMember({
    required Map<String, dynamic> member,
    required Map<String, dynamic> book,
    required DateTime dueDate,
  }) async {
    final memberId = member['id'];
    final firebaseUid = (member['firebase_uid'] ?? '').toString().trim();
    final email = (member['email'] ?? '').toString().trim();
    final studentId = (member['student_id'] ?? member['studentId'] ?? '').toString().trim();

    final bookId = book['id'];
    final bookTitle = (book['title'] ?? 'Book').toString().trim();
    final author = (book['author'] ?? '').toString().trim();
    final callNumber = (book['shelf_number'] ?? book['isbn'] ?? '').toString().trim();

    final int? parsedMemberId = memberId is int
        ? memberId
        : (memberId != null ? int.tryParse(memberId.toString()) : null);
    final int? parsedBookId = bookId is int
        ? bookId
        : (bookId != null ? int.tryParse(bookId.toString()) : null);

    // 1. Insert into borrow_records
    await client.from('borrow_records').insert({
      if (parsedMemberId != null) 'member_id': parsedMemberId,
      if (firebaseUid.isNotEmpty) 'firebase_uid': firebaseUid,
      if (email.isNotEmpty) 'email': email,
      if (studentId.isNotEmpty) 'student_id': studentId,
      if (parsedBookId != null) 'book_id': parsedBookId,
      'book_title': bookTitle,
      if (author.isNotEmpty) 'author': author,
      if (callNumber.isNotEmpty) 'call_number': callNumber,
      'status': 'borrowed',
      'due_date': dueDate.toIso8601String(),
    });

    // 2. Update book stock & circulation
    if (bookId != null) {
      final available = int.tryParse((book['available_copies'] ?? '0').toString()) ?? 0;
      final circulation = int.tryParse((book['circulation'] ?? '0').toString()) ?? 0;
      await client.from('books').update({
        'available_copies': (available - 1).clamp(0, 9999),
        'circulation': circulation + 1,
      }).eq('id', bookId);
    }

    // 3. Increment member's borrowed_now
    if (memberId != null) {
      final borrowedNow = int.tryParse((member['borrowed_now'] ?? '0').toString()) ?? 0;
      try {
        await client.from('members').update({
          'borrowed_now': borrowedNow + 1,
        }).eq('id', memberId);
      } catch (e) {
        debugPrint('Supabase member borrowed_now update skipped: $e');
      }
    }

    // 4. Mark any matching pending/accepted request as issued
    try {
      final reqs = await client.from('requests').select();
      for (final r in List<Map<String, dynamic>>.from(reqs)) {
        final status = (r['status'] ?? '').toString().toLowerCase().trim();
        if (status != 'pending' && status != 'accepted' && status != 'approved' && status != 'ready') {
          continue;
        }
        final belongs = _rowBelongsToMember(
          r,
          memberId: memberId?.toString().trim() ?? '',
          uid: firebaseUid,
          email: email.toLowerCase(),
          studentId: studentId.toLowerCase(),
        );
        if (!belongs) continue;
        final sameBook = (bookId != null && r['book_id']?.toString() == bookId.toString()) ||
            (r['book_title'] ?? '').toString().trim().toLowerCase() == bookTitle.toLowerCase();
        if (sameBook && r['id'] != null) {
          await client.from('requests').update({
            'status': 'issued',
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', r['id']);
        }
      }
    } catch (_) {}
  }

  /// Returns a borrowed book in Supabase:
  /// 1. Updates `borrow_records.status = 'returned'`
  /// 2. Increments `books.available_copies`
  /// 3. Increments `members.books_read` and decrements `members.borrowed_now`
  static Future<void> returnBookFromMember(Map<String, dynamic> loan) async {
    final loanId = loan['id'];
    if (loanId == null) return;

    // 1. Mark borrow_records row as returned
    await client.from('borrow_records').update({
      'status': 'returned',
    }).eq('id', loanId);

    // 2. Restore available_copies on books
    final bookId = loan['book_id'];
    if (bookId != null) {
      try {
        final rows = await client
            .from('books')
            .select('id, available_copies, total_copies')
            .eq('id', bookId)
            .limit(1);
        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isNotEmpty) {
          final b = list.first;
          final available = int.tryParse((b['available_copies'] ?? '0').toString()) ?? 0;
          final total = int.tryParse((b['total_copies'] ?? '1').toString()) ?? 1;
          await client.from('books').update({
            'available_copies': (available + 1).clamp(0, total),
          }).eq('id', bookId);
        }
      } catch (e) {
        debugPrint('Supabase book return stock update skipped: $e');
      }
    }

    // 3. Update member's books_read & borrowed_now
    final memberId = loan['member_id'];
    final email = (loan['email'] ?? '').toString().trim();
    final uid = (loan['firebase_uid'] ?? '').toString().trim();
    try {
      Map<String, dynamic>? memberRow;
      if (memberId != null) {
        final rows = await client.from('members').select().eq('id', memberId).limit(1);
        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isNotEmpty) memberRow = list.first;
      }
      memberRow ??= await fetchMemberProfile(uid: uid, email: email);
      if (memberRow != null && memberRow['id'] != null) {
        final booksRead = int.tryParse((memberRow['books_read'] ?? '0').toString()) ?? 0;
        final borrowedNow = int.tryParse((memberRow['borrowed_now'] ?? '0').toString()) ?? 0;
        await client.from('members').update({
          'books_read': booksRead + 1,
          'borrowed_now': (borrowedNow - 1).clamp(0, 9999),
        }).eq('id', memberRow['id']);
      }
    } catch (e) {
      debugPrint('Supabase member return stats update skipped: $e');
    }
  }

  // ----------------------------------------------------
  // Book Categories (optional Supabase `categories` table)
  // ----------------------------------------------------
  static Future<List<Map<String, dynamic>>> fetchCategories() async {
    try {
      final rows = await client.from('categories').select().order('name');
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      return [];
    }
  }

  static Future<void> insertCategory({
    required String name,
    String description = '',
  }) async {
    try {
      await client.from('categories').insert({
        'name': name.trim(),
        if (description.trim().isNotEmpty) 'description': description.trim(),
      });
    } catch (e) {
      debugPrint('Supabase insertCategory skipped: $e');
    }
  }

  static Future<void> updateCategory({
    required String oldName,
    required String newName,
    String description = '',
  }) async {
    try {
      await client
          .from('categories')
          .update({
            'name': newName.trim(),
            'description': description.trim(),
          })
          .ilike('name', oldName.trim());
    } catch (e) {
      debugPrint('Supabase updateCategory skipped: $e');
    }
  }

  static Future<void> deleteCategory(String name) async {
    try {
      await client.from('categories').delete().ilike('name', name.trim());
    } catch (e) {
      debugPrint('Supabase deleteCategory skipped: $e');
    }
  }

  // ----------------------------------------------------
  // Authors & Publishers (Supabase `authors` & `publishers`)
  // ----------------------------------------------------
  static Future<List<Map<String, dynamic>>> fetchAuthors() async {
    try {
      final rows = await client.from('authors').select().order('name');
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Supabase fetchAuthors error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> insertAuthor({
    required String name,
    String bio = '',
  }) async {
    final rows = await client
        .from('authors')
        .insert({
          'name': name.trim(),
          if (bio.trim().isNotEmpty) 'bio': bio.trim(),
        })
        .select()
        .limit(1);
    final list = List<Map<String, dynamic>>.from(rows);
    return list.isNotEmpty ? list.first : {'name': name.trim(), 'bio': bio.trim()};
  }

  static Future<void> updateAuthor({
    required dynamic id,
    required String name,
    String bio = '',
  }) async {
    await client.from('authors').update({
      'name': name.trim(),
      'bio': bio.trim(),
    }).eq('id', id);
  }

  static Future<void> deleteAuthor(dynamic id) async {
    await client.from('authors').delete().eq('id', id);
  }

  static Future<List<Map<String, dynamic>>> fetchPublishers() async {
    try {
      final rows = await client.from('publishers').select().order('name');
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Supabase fetchPublishers error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> insertPublisher({
    required String name,
    String address = '',
    String contact = '',
  }) async {
    final rows = await client
        .from('publishers')
        .insert({
          'name': name.trim(),
          if (address.trim().isNotEmpty) 'address': address.trim(),
          if (contact.trim().isNotEmpty) 'contact': contact.trim(),
        })
        .select()
        .limit(1);
    final list = List<Map<String, dynamic>>.from(rows);
    return list.isNotEmpty
        ? list.first
        : {
            'name': name.trim(),
            'address': address.trim(),
            'contact': contact.trim(),
          };
  }

  static Future<void> updatePublisher({
    required dynamic id,
    required String name,
    String address = '',
    String contact = '',
  }) async {
    await client.from('publishers').update({
      'name': name.trim(),
      'address': address.trim(),
      'contact': contact.trim(),
    }).eq('id', id);
  }

  static Future<void> deletePublisher(dynamic id) async {
    await client.from('publishers').delete().eq('id', id);
  }

  // ----------------------------------------------------
  // Fines Management (Supabase `fines` table)
  // ----------------------------------------------------
  static Future<List<Map<String, dynamic>>> fetchFines() async {
    final rows = await client
        .from('fines')
        .select()
        .order('created_at', ascending: false);
    _finesTableAvailable = true;
    return List<Map<String, dynamic>>.from(rows);
  }

  static Future<void> insertFine({
    required Map<String, dynamic> member,
    required double amount,
    String bookTitle = '',
    String reason = 'Late return fine',
  }) async {
    final memberId = member['id'];
    final int? parsedMemberId = memberId is int
        ? memberId
        : (memberId != null ? int.tryParse(memberId.toString()) : null);
    final email = (member['email'] ?? '').toString().trim();
    final studentId = (member['student_id'] ?? member['studentId'] ?? '').toString().trim();
    final memberName = (member['full_name'] ?? member['fullName'] ?? member['name'] ?? 'Member')
        .toString()
        .trim();
    final uid = (member['firebase_uid'] ?? '').toString().trim();

    await client.from('fines').insert({
      if (parsedMemberId != null) 'member_id': parsedMemberId,
      if (uid.isNotEmpty) 'firebase_uid': uid,
      if (email.isNotEmpty) 'email': email,
      if (studentId.isNotEmpty) 'student_id': studentId,
      'member_name': memberName,
      if (bookTitle.trim().isNotEmpty) 'book_title': bookTitle.trim(),
      'reason': reason.trim().isNotEmpty ? reason.trim() : 'Late return fine',
      'amount': amount,
      'status': 'unpaid',
    });
    _finesTableAvailable = true;
    _cachedAdminStats = null;
  }

  static Future<void> updateFineStatus(dynamic id, String status) async {
    await client.from('fines').update({'status': status}).eq('id', id);
    _cachedAdminStats = null;
  }

  static Future<void> deleteFine(dynamic id) async {
    await client.from('fines').delete().eq('id', id);
    _cachedAdminStats = null;
  }

  /// Fetches all fines for a member, including live overdue fines (৳5/day)
  /// computed from `borrow_records` alongside stored `fines` rows.
  static Future<List<Map<String, dynamic>>> fetchMemberFines({
    String? uid,
    String? email,
  }) async {
    final results = await Future.wait<dynamic>([
      fetchMemberProfile(uid: uid, email: email),
      () async {
        try {
          final rows = await client
              .from('fines')
              .select()
              .order('created_at', ascending: false);
          _finesTableAvailable = true;
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }(),
      () async {
        try {
          final rows = await client.from('borrow_records').select();
          return List<Map<String, dynamic>>.from(rows);
        } catch (_) {
          return <Map<String, dynamic>>[];
        }
      }(),
    ]);

    final profile = results[0] as Map<String, dynamic>?;
    final allFines = results[1] as List<Map<String, dynamic>>;
    final allLoans = results[2] as List<Map<String, dynamic>>;

    final memberId = profile?['id']?.toString().trim() ?? '';
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim().toLowerCase();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim().toLowerCase();

    final List<Map<String, dynamic>> result = [];
    final Set<String> recordedTitles = {};

    for (final row in allFines) {
      if (!_rowBelongsToMember(
        row,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        continue;
      }
      final titleKey = (row['book_title'] ?? '').toString().trim().toLowerCase();
      if (titleKey.isNotEmpty) recordedTitles.add(titleKey);
      result.add({...row, 'isVirtual': false});
    }

    // Add live ৳5/day overdue fines for active loans past their due date
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final loan in allLoans) {
      if (!_rowBelongsToMember(
        loan,
        memberId: memberId,
        uid: cleanUid,
        email: cleanEmail,
        studentId: cleanStudentId,
      )) {
        continue;
      }
      final status = (loan['status'] ?? '').toString().toLowerCase().trim();
      if (status == 'returned' || status == 'completed' || status == 'archived') {
        continue;
      }
      final rawDue = (loan['due_date'] ?? loan['dueDate'] ?? loan['return_date'] ?? '')
          .toString()
          .trim();
      final parsedDue = DateTime.tryParse(rawDue);
      if (parsedDue == null) continue;
      final dueDay = DateTime(parsedDue.year, parsedDue.month, parsedDue.day);
      final overdueDays = today.difference(dueDay).inDays;
      if (overdueDays > 0) {
        final title = (loan['book_title'] ?? loan['title'] ?? 'Borrowed Book').toString().trim();
        if (recordedTitles.contains(title.toLowerCase())) continue;
        result.insert(0, {
          'id': 'overdue_${loan['id']}',
          'isVirtual': true,
          'book_title': title,
          'overdue_days': overdueDays,
          'due_date': '${parsedDue.year}-${parsedDue.month.toString().padLeft(2, '0')}-${parsedDue.day.toString().padLeft(2, '0')}',
          'amount': overdueDays * 5.0,
          'reason': 'Overdue by $overdueDays day${overdueDays == 1 ? '' : 's'} (৳5/day)',
          'status': 'unpaid',
        });
      }
    }

    return result;
  }

  /// Pays or submits a fine payment via either:
  /// - `method == 'library'` (Pay at Library Desk -> `pending_library`)
  /// - `method == 'mobile_banking'` (bKash / Nagad / Rocket / Upay -> `paid`)
  static Future<void> payMemberFine({
    String? uid,
    String? email,
    required Map<String, dynamic> fine,
    required String method, // 'library' | 'mobile_banking'
    String provider = '',
    String accountNumber = '',
    String transactionId = '',
  }) async {
    final profile = await fetchMemberProfile(uid: uid, email: email);
    final memberId = profile?['id'];
    final int? parsedMemberId = memberId is int
        ? memberId
        : (memberId != null ? int.tryParse(memberId.toString()) : null);
    final cleanUid = (uid ?? '').trim();
    final cleanEmail = ((profile?['email'] ?? email) ?? '').toString().trim();
    final cleanStudentId =
        ((profile?['student_id'] ?? profile?['studentId']) ?? '').toString().trim();
    final memberName =
        (profile?['full_name'] ?? profile?['fullName'] ?? profile?['name'] ?? 'Member')
            .toString()
            .trim();

    final bookTitle = (fine['book_title'] ?? 'Library Fine').toString().trim();
    final baseReason = (fine['reason'] ?? 'Overdue fine').toString().trim();
    final rawAmt = fine['amount'];
    final amount = rawAmt is num
        ? rawAmt.toDouble()
        : (double.tryParse((rawAmt ?? '0').toString()) ?? 0.0);

    final isMobile = method == 'mobile_banking';
    final nextStatus = isMobile ? 'paid' : 'pending_library';
    final paymentNote = isMobile
        ? '$baseReason • Paid via $provider ($accountNumber, TrxID: $transactionId)'
        : '$baseReason • Pay at Library Desk';

    if (fine['isVirtual'] == true || fine['id'] == null || fine['id'].toString().startsWith('overdue_')) {
      await client.from('fines').insert({
        if (parsedMemberId != null) 'member_id': parsedMemberId,
        if (cleanUid.isNotEmpty) 'firebase_uid': cleanUid,
        if (cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (cleanStudentId.isNotEmpty) 'student_id': cleanStudentId,
        'member_name': memberName,
        'book_title': bookTitle,
        'reason': paymentNote,
        'amount': amount,
        'status': nextStatus,
      });
    } else {
      await client.from('fines').update({
        'status': nextStatus,
        'reason': paymentNote,
      }).eq('id', fine['id']);
    }

    _finesTableAvailable = true;
    _cachedMemberDashboard = null;
    _cachedAdminStats = null;

    // Notify Admin about the fine payment
    try {
      await client.from('notifications').insert({
        if (parsedMemberId != null) 'member_id': parsedMemberId,
        if (cleanUid.isNotEmpty) 'firebase_uid': cleanUid,
        if (cleanEmail.isNotEmpty) 'email': cleanEmail,
        if (cleanStudentId.isNotEmpty) 'student_id': cleanStudentId,
        'target': 'admin',
        'type': 'fine_payment',
        'title': isMobile
            ? 'Fine Paid via $provider (৳${amount.toStringAsFixed(0)})'
            : 'Library Fine Payment Request (৳${amount.toStringAsFixed(0)})',
        'message': isMobile
            ? '$memberName paid ৳${amount.toStringAsFixed(2)} for "$bookTitle" via $provider (TrxID: $transactionId).'
            : '$memberName will pay ৳${amount.toStringAsFixed(2)} for "$bookTitle" at the library desk.',
        'book_title': bookTitle,
        'is_read': false,
      });
    } catch (e) {
      debugPrint('Supabase admin fine notification skipped: $e');
    }
  }

  // ----------------------------------------------------
  // Admin Dashboard Real-Time Stats
  // ----------------------------------------------------
  static Future<({int totalBooks, int totalMembers, int totalRequests, double totalFines})>
      fetchAdminDashboardStats() async {
    final booksFuture = () async {
      try {
        final books = await client.from('books').select('id');
        return (books as List).length;
      } catch (e) {
        debugPrint('Supabase fetchAdminDashboardStats books error: $e');
        return 0;
      }
    }();
    final membersFuture = () async {
      try {
        final members = await client.from('members').select('id');
        return (members as List).length;
      } catch (e) {
        debugPrint('Supabase fetchAdminDashboardStats members error: $e');
        return 0;
      }
    }();

    final results = await Future.wait<dynamic>([
      booksFuture,
      membersFuture,
      _fetchRequestCount(),
      _finesTableAvailable == false ? Future.value(0.0) : _fetchTotalFines(),
    ]);

    final stats = (
      totalBooks: results[0] as int,
      totalMembers: results[1] as int,
      totalRequests: results[2] as int,
      totalFines: results[3] as double,
    );
    _cachedAdminStats = stats;
    return stats;
  }

  static Future<int> _fetchRequestCount() async {
    for (final table in ['requests', 'reservations']) {
      try {
        final rows = await client.from(table).select('id, status');
        final list = List<Map<String, dynamic>>.from(rows);
        // Count pending/active requests if status exists, otherwise all rows
        final hasStatus = list.any((r) => r['status'] != null);
        if (!hasStatus) return list.length;
        return list.where((r) {
          final status = (r['status'] ?? '').toString().toLowerCase().trim();
          return status.isEmpty || status == 'pending' || status == 'requested';
        }).length;
      } catch (_) {
        // Try next candidate table name
      }
    }
    return 0;
  }

  static Future<double> _fetchTotalFines() async {
    for (final table in ['fines', 'fine_records']) {
      try {
        final rows = await client.from(table).select('amount, status');
        final list = List<Map<String, dynamic>>.from(rows);
        double sum = 0.0;
        for (final row in list) {
          final status = (row['status'] ?? '').toString().toLowerCase().trim();
          if (status == 'waived' || status == 'paid' || status == 'collected') {
            continue;
          }
          final rawAmount = row['amount'];
          if (rawAmount is num) {
            sum += rawAmount.toDouble();
          } else if (rawAmount != null) {
            sum += double.tryParse(rawAmount.toString()) ?? 0.0;
          }
        }
        return sum;
      } catch (_) {
        // Try next candidate table name
      }
    }
    return 0.0;
  }
}

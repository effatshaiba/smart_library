import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class UserSessionService {
  static String? _cachedUid;
  static Map<String, dynamic>? _cachedProfile;

  static User? _safeCurrentUser() {
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  /// Returns the first non-empty trimmed string from [candidates], or [fallback].
  static String firstNonEmpty(
    Iterable<Object?> candidates, {
    String fallback = '',
  }) {
    for (final candidate in candidates) {
      if (candidate == null) continue;
      final value = candidate.toString().trim();
      if (value.isNotEmpty && value.toLowerCase() != 'null') {
        return value;
      }
    }
    return fallback;
  }

  /// Resolves the user's display name from Firestore profile data and/or FirebaseAuth [user].
  static String resolveName(
    Map<String, dynamic>? data, {
    User? user,
    String fallback = '',
  }) {
    return firstNonEmpty(
      [
        data?['fullName'],
        data?['name'],
        data?['displayName'],
        data?['adminName'],
        user?.displayName,
      ],
      fallback: fallback,
    );
  }

  /// Stores a normalized profile in memory for immediate dashboard rendering.
  static void cacheProfile(String uid, Map<String, dynamic> rawData) {
    final user = _safeCurrentUser();
    final normalized = Map<String, dynamic>.from(rawData);
    final resolvedName = resolveName(normalized, user: user);
    normalized['fullName'] = resolvedName;
    normalized['name'] = resolvedName;
    normalized['displayName'] = resolvedName;
    normalized['email'] = firstNonEmpty([
      normalized['email'],
      user?.email,
    ]);
    _cachedUid = uid;
    _cachedProfile = normalized;
  }

  /// Returns the in-memory cached profile if it matches the currently signed-in Firebase user.
  static Map<String, dynamic>? getCachedProfile() {
    final user = _safeCurrentUser();
    if (user == null) return null;
    if (_cachedUid == user.uid && _cachedProfile != null) {
      return Map<String, dynamic>.from(_cachedProfile!);
    }
    final displayName = (user.displayName ?? '').trim();
    if (displayName.isNotEmpty) {
      return {
        'uid': user.uid,
        'fullName': displayName,
        'name': displayName,
        'displayName': displayName,
        'email': (user.email ?? '').trim(),
      };
    }
    return null;
  }

  /// Clears any cached user profile data.
  static void clearCache() {
    _cachedUid = null;
    _cachedProfile = null;
  }

  /// Signs out from FirebaseAuth and clears the cached profile.
  static Future<void> signOut() async {
    clearCache();
    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.signOut();
    }
  }

  /// Fetches the currently signed-in user's profile from Firestore `users/{uid}`.
  /// Falls back to cached profile, `libraries` (for legacy admins), or FirebaseAuth `currentUser`.
  static Future<Map<String, dynamic>?> getCurrentUserProfile({
    bool forceRefresh = true,
  }) async {
    final currentUser = _safeCurrentUser();
    if (currentUser == null) {
      clearCache();
      return null;
    }

    User activeUser = currentUser;

    if (!forceRefresh &&
        _cachedUid == activeUser.uid &&
        _cachedProfile != null) {
      return Map<String, dynamic>.from(_cachedProfile!);
    }

    if ((activeUser.displayName ?? '').trim().isEmpty) {
      try {
        await activeUser.reload();
        activeUser = _safeCurrentUser() ?? activeUser;
      } catch (e) {
        debugPrint('UserSessionService reload error: $e');
      }
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(activeUser.uid)
          .get();

      if (doc.exists && doc.data() != null) {
        final data = Map<String, dynamic>.from(doc.data()!);
        var resolvedName = resolveName(data, user: activeUser);

        // Fallback for older admin docs that stored the name on `libraries`.
        if (resolvedName.isEmpty &&
            (data['role'] ?? '').toString().toLowerCase().trim() == 'admin') {
          try {
            final libSnap = await FirebaseFirestore.instance
                .collection('libraries')
                .where('adminUid', isEqualTo: activeUser.uid)
                .limit(1)
                .get();
            if (libSnap.docs.isNotEmpty) {
              resolvedName = firstNonEmpty([
                libSnap.docs.first.data()['adminName'],
              ]);
            }
          } catch (e) {
            debugPrint('UserSessionService library fallback error: $e');
          }
        }

        data['fullName'] = resolvedName;
        data['name'] = resolvedName;
        data['displayName'] = resolvedName;
        data['email'] = firstNonEmpty([data['email'], activeUser.email]);
        cacheProfile(activeUser.uid, data);
        return data;
      }
    } catch (e) {
      debugPrint('UserSessionService fetch error: $e');
      if (_cachedUid == activeUser.uid && _cachedProfile != null) {
        return Map<String, dynamic>.from(_cachedProfile!);
      }
    }

    final fallbackName = firstNonEmpty([activeUser.displayName]);
    return {
      'uid': activeUser.uid,
      'fullName': fallbackName,
      'name': fallbackName,
      'displayName': fallbackName,
      'email': (activeUser.email ?? '').trim(),
    };
  }

  /// Extracts 1-2 letter uppercase initials from a name (e.g. "Dr. Vance" -> "DV", "Elena" -> "E")
  static String getInitials(String name, {String fallback = 'U'}) {
    final clean = name.trim();
    if (clean.isEmpty) return fallback.toUpperCase();
    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final first = parts[0].isNotEmpty ? parts[0][0] : '';
      final second = parts[1].isNotEmpty ? parts[1][0] : '';
      return (first + second).toUpperCase();
    }
    return clean.substring(0, clean.length >= 2 ? 2 : 1).toUpperCase();
  }

  /// Resolves the welcome header fields (name, subtitle, initials) for Admin or Member dashboards.
  static ({String name, String subtitle, String initials}) resolveDashboardHeader(
    Map<String, dynamic>? profile, {
    required bool isAdmin,
    User? user,
  }) {
    final fallbackName = isAdmin ? 'Admin' : 'Member';
    final fallbackInitials = isAdmin ? 'AD' : 'MB';
    final resolved = resolveName(
      profile,
      user: user ?? _safeCurrentUser(),
    );
    final name = resolved.isNotEmpty ? resolved : fallbackName;
    final initials = resolved.isNotEmpty
        ? getInitials(resolved, fallback: fallbackInitials)
        : fallbackInitials;

    if (isAdmin) {
      final libraryName = (profile?['libraryName'] ?? '').toString().trim();
      final staffId = (profile?['staffId'] ?? '').toString().trim();
      var subtitle = 'Librarian Admin • Central Campus';
      if (libraryName.isNotEmpty && staffId.isNotEmpty) {
        subtitle = '$libraryName • Staff #$staffId';
      } else if (libraryName.isNotEmpty) {
        subtitle = '$libraryName • Admin';
      } else if (staffId.isNotEmpty) {
        subtitle = 'Librarian Admin • Staff #$staffId';
      }
      return (name: name, subtitle: subtitle, initials: initials);
    }

    final studentId = (profile?['studentId'] ?? '').toString().trim();
    final dept = (profile?['department'] ?? '').toString().trim();
    var subtitle = 'Member • Active';
    if (studentId.isNotEmpty && dept.isNotEmpty) {
      subtitle = 'ID: $studentId • $dept';
    } else if (studentId.isNotEmpty) {
      subtitle = 'Member #$studentId • Active';
    } else if (dept.isNotEmpty) {
      subtitle = '$dept • Active';
    }
    return (name: name, subtitle: subtitle, initials: initials);
  }
}

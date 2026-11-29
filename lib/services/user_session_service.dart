import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class UserSessionService {
  /// Fetches the currently signed-in user's profile from Firestore `users/{uid}`.
  /// Falls back to FirebaseAuth currentUser if Firestore document is not found or fails.
  static Future<Map<String, dynamic>?> getCurrentUserProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (doc.exists && doc.data() != null) {
        final data = Map<String, dynamic>.from(doc.data()!);
        final resolvedName = (data['fullName'] ?? data['name'] ?? data['displayName'] ?? user.displayName ?? '')
            .toString()
            .trim();
        data['fullName'] = resolvedName;
        data['name'] = resolvedName;
        data['email'] = (data['email'] ?? user.email ?? '').toString().trim();
        return data;
      }
    } catch (e) {
      debugPrint('UserSessionService fetch error: $e');
    }

    return {
      'fullName': user.displayName ?? '',
      'name': user.displayName ?? '',
      'email': user.email ?? '',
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
}

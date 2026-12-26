import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../admin_dashboard.dart';
import '../member_dashboard.dart';
import '../services/supabase_service.dart';
import '../services/user_session_service.dart';
import 'login_screen.dart';

/// Restores the persisted Firebase Auth session on app startup and routes
/// directly to the user's dashboard (Admin or Member) if still signed in.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Future<_AuthDestination> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _sessionFuture = _resolveSession();
  }

  Future<_AuthDestination> _resolveSession() async {
    try {
      final user = await FirebaseAuth.instance.authStateChanges().first;
      if (user == null) {
        return const _AuthDestination.login();
      }

      final profile = await UserSessionService.getCurrentUserProfile(
        forceRefresh: true,
      );
      if (profile == null) {
        await UserSessionService.signOut();
        return const _AuthDestination.login();
      }

      final role = (profile['role'] ?? '').toString().toLowerCase().trim();
      if (role == 'admin') {
        return _AuthDestination.admin(profile);
      }
      if (role == 'member') {
        final fsActive = profile['isActive'] ?? profile['is_active'];
        bool isMemberActive = fsActive is bool ? fsActive : true;
        if (isMemberActive) {
          final sbProfile = await SupabaseService.fetchMemberProfile(
            uid: user.uid,
            email: (profile['email'] ?? user.email ?? '').toString().trim(),
          );
          final sbActive = sbProfile?['is_active'] ?? sbProfile?['isActive'];
          if (sbActive == false) {
            isMemberActive = false;
          }
        }
        if (!isMemberActive) {
          await UserSessionService.signOut();
          return const _AuthDestination.login();
        }
        return _AuthDestination.member(profile);
      }

      // Role missing (e.g. deleted profile or incomplete registration)
      await UserSessionService.signOut();
      return const _AuthDestination.login();
    } on FirebaseException catch (e) {
      debugPrint('AuthGate session restore error: ${e.message ?? e.code}');
      return _AuthDestination.error(
        e.message ?? 'Could not verify your session. Please check your connection.',
      );
    } catch (e) {
      debugPrint('AuthGate unexpected error: $e');
      return _AuthDestination.error(
        'Could not restore your session. Please try again.',
      );
    }
  }

  void _retry() {
    setState(() {
      _sessionFuture = _resolveSession();
    });
  }

  Future<void> _signOutToLogin() async {
    await UserSessionService.signOut();
    if (!mounted) return;
    setState(() {
      _sessionFuture = Future.value(const _AuthDestination.login());
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AuthDestination>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _SplashLoadingView();
        }

        final destination = snapshot.data ?? const _AuthDestination.login();
        switch (destination.type) {
          case _DestinationType.admin:
            return AdminDashboard(initialProfile: destination.profile);
          case _DestinationType.member:
            return MemberDashboardScreen(initialProfile: destination.profile);
          case _DestinationType.error:
            return _SessionErrorView(
              message: destination.errorMessage ?? 'Unable to restore session.',
              onRetry: _retry,
              onSignOut: _signOutToLogin,
            );
          case _DestinationType.login:
            return const LoginScreen();
        }
      },
    );
  }
}

enum _DestinationType { login, admin, member, error }

class _AuthDestination {
  final _DestinationType type;
  final Map<String, dynamic>? profile;
  final String? errorMessage;

  const _AuthDestination._(this.type, {this.profile, this.errorMessage});

  const _AuthDestination.login() : this._(_DestinationType.login);

  const _AuthDestination.admin(Map<String, dynamic> profile)
      : this._(_DestinationType.admin, profile: profile);

  const _AuthDestination.member(Map<String, dynamic> profile)
      : this._(_DestinationType.member, profile: profile);

  const _AuthDestination.error(String message)
      : this._(_DestinationType.error, errorMessage: message);
}

class _SplashLoadingView extends StatelessWidget {
  const _SplashLoadingView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_library_rounded,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            CircularProgressIndicator(
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  const _SessionErrorView({
    required this.message,
    required this.onRetry,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 56,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Retry'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: onSignOut,
                  child: const Text('Back to Login'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

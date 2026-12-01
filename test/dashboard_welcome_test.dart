import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/admin_dashboard.dart';
import 'package:smart_library/member_dashboard.dart';
import 'package:smart_library/screens/admin_dashboard_screen.dart';
import 'package:smart_library/services/user_session_service.dart';
import 'package:smart_library/widgets/dashboard_welcome_header.dart';

void main() {
  group('UserSessionService', () {
    test('resolveName skips empty strings and resolves fallback fields', () {
      expect(
        UserSessionService.resolveName({
          'fullName': '   ',
          'name': '',
          'displayName': 'Ayesha Rahman',
        }),
        'Ayesha Rahman',
      );

      expect(
        UserSessionService.resolveName({
          'fullName': null,
          'adminName': 'Tariq Hasan',
        }),
        'Tariq Hasan',
      );

      expect(
        UserSessionService.resolveName(
          {'fullName': ''},
          fallback: 'Member',
        ),
        'Member',
      );
    });

    test('resolveDashboardHeader builds admin and member summaries', () {
      final adminHeader = UserSessionService.resolveDashboardHeader(
        {
          'fullName': 'Nadia Islam',
          'libraryName': 'Central Hub',
          'staffId': 'ADM-09',
        },
        isAdmin: true,
      );
      expect(adminHeader.name, 'Nadia Islam');
      expect(adminHeader.initials, 'NI');
      expect(adminHeader.subtitle, 'Central Hub • Staff #ADM-09');

      final memberHeader = UserSessionService.resolveDashboardHeader(
        {
          'name': 'Rafi Ahmed',
          'studentId': '241071001',
          'department': 'CSE',
        },
        isAdmin: false,
      );
      expect(memberHeader.name, 'Rafi Ahmed');
      expect(memberHeader.initials, 'RA');
      expect(memberHeader.subtitle, 'ID: 241071001 • CSE');
    });

    test('resolveDashboardHeader uses clean fallbacks when profile is null', () {
      final adminFallback = UserSessionService.resolveDashboardHeader(
        null,
        isAdmin: true,
      );
      expect(adminFallback.name, 'Admin');
      expect(adminFallback.initials, 'AD');

      final memberFallback = UserSessionService.resolveDashboardHeader(
        null,
        isAdmin: false,
      );
      expect(memberFallback.name, 'Member');
      expect(memberFallback.initials, 'MB');
    });
  });

  group('DashboardWelcomeHeader & Dashboards', () {
    testWidgets('DashboardWelcomeHeader displays registered name and fallback',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DashboardWelcomeHeader(
                  name: 'Effat Shaiba',
                  fallbackName: 'Member',
                  subtitle: 'ID: 241071007 • CSE',
                  fallbackInitials: 'MB',
                ),
                DashboardWelcomeHeader(
                  name: '',
                  fallbackName: 'Admin',
                  subtitle: 'Librarian Admin',
                  fallbackInitials: 'AD',
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Welcome back, Effat Shaiba'), findsOneWidget);
      expect(find.text('ES'), findsOneWidget);
      expect(find.text('Welcome back, Admin'), findsOneWidget);
      expect(find.text('AD'), findsOneWidget);
    });

    testWidgets('AdminDashboard renders registered admin name and fallback',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AdminDashboard(
            initialProfile: {
              'fullName': 'Shad Al Kaisar',
              'libraryName': 'SMUCT Library',
              'staffId': 'LIB-01',
            },
          ),
        ),
      );

      expect(find.text('Welcome back, Shad Al Kaisar'), findsOneWidget);
      expect(find.text('SMUCT Library • Staff #LIB-01'), findsOneWidget);
      expect(find.text('SA'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: AdminDashboard()));
      expect(find.text('Welcome back, Admin'), findsOneWidget);
    });

    testWidgets('AdminDashboardScreen renders dynamic admin name instead of Dr. Vance',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AdminDashboardScreen(
            initialProfile: {
              'fullName': 'Farhana Kabir',
              'libraryName': 'Main Campus',
            },
          ),
        ),
      );

      expect(find.text('Welcome back, Farhana Kabir'), findsOneWidget);
      expect(find.text('Welcome back, Dr. Vance'), findsNothing);
    });

    testWidgets('MemberDashboardScreen renders registered member name and fallback',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MemberDashboardScreen(
            initialProfile: {
              'fullName': 'Effat Binte Emran',
              'studentId': '241071007',
              'department': 'CSE',
            },
          ),
        ),
      );

      expect(find.text('Welcome back, Effat Binte Emran'), findsOneWidget);
      expect(find.text('ID: 241071007 • CSE'), findsOneWidget);
      expect(find.text('EB'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
      expect(find.text('Welcome back, Member'), findsOneWidget);
    });
  });
}

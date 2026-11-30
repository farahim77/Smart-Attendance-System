import 'package:flutter_test/flutter_test.dart';
import 'package:smart_attendance/core/routing/redirect.dart';
import 'package:smart_attendance/features/auth/providers/auth_controller.dart';
import 'package:smart_attendance/models/user.dart';

AuthSignedIn _signedIn(UserRole role, {bool mustChange = false}) =>
    AuthSignedIn(AppUser(
      id: 'u1',
      email: 'u@college.edu',
      fullName: 'Test User',
      role: role,
      mustChangePassword: mustChange,
    ));

String? _go(AuthState auth, String location, {bool onboardingSeen = true}) =>
    resolveRedirect(
      auth: auth,
      onboardingSeen: onboardingSeen,
      location: location,
    );

void main() {
  test('while checking the session, everything goes to splash', () {
    expect(_go(const AuthChecking(), '/student/dashboard'), '/splash');
    expect(_go(const AuthChecking(), '/splash'), isNull);
    expect(_go(const AuthStartupError('offline'), '/login'), '/splash');
  });

  group('signed out', () {
    test('first launch shows onboarding', () {
      expect(_go(const AuthSignedOut(), '/splash', onboardingSeen: false),
          '/onboarding');
    });
    test('protected pages go to login', () {
      expect(_go(const AuthSignedOut(), '/admin/dashboard'), '/login');
      expect(_go(const AuthSignedOut(), '/change-password'), '/login');
    });
    test('public pages are allowed', () {
      expect(_go(const AuthSignedOut(), '/login'), isNull);
      expect(_go(const AuthSignedOut(), '/forgot-password'), isNull);
    });
  });

  group('signed in', () {
    test('login and splash send each role to its own dashboard', () {
      expect(_go(_signedIn(UserRole.student), '/login'), '/student/dashboard');
      expect(_go(_signedIn(UserRole.faculty), '/splash'), '/faculty/dashboard');
      expect(_go(_signedIn(UserRole.admin), '/login'), '/admin/dashboard');
    });

    test('a student can never open faculty or admin pages', () {
      final s = _signedIn(UserRole.student);
      expect(_go(s, '/admin/dashboard'), '/student/dashboard');
      expect(_go(s, '/admin/more/audit'), '/student/dashboard');
      expect(_go(s, '/faculty/attendance'), '/student/dashboard');
    });

    test('a faculty member cannot open admin pages', () {
      expect(_go(_signedIn(UserRole.faculty), '/admin/users'),
          '/faculty/dashboard');
    });

    test('own pages are allowed', () {
      expect(_go(_signedIn(UserRole.student), '/student/profile'), isNull);
      expect(_go(_signedIn(UserRole.admin), '/admin/more/settings'), isNull);
    });

    test('temporary password forces the change-password screen', () {
      final s = _signedIn(UserRole.student, mustChange: true);
      expect(_go(s, '/student/dashboard'), '/change-password');
      expect(_go(s, '/change-password'), isNull);
    });

    test('voluntary password change is allowed', () {
      expect(_go(_signedIn(UserRole.faculty), '/change-password'), isNull);
    });
  });
}

import '../../../core/network/api_exception.dart';
import '../../../models/user.dart';
import 'auth_repository.dart';

/// DEMO MODE ONLY (`--dart-define=USE_MOCK_API=true`).
///
/// In-memory fake accounts so the UI can be explored before the backend
/// exists (Phase 3). Nothing is stored; restarting the app forgets everything.
/// These are not real credentials and are never used against a server.
class MockAuthRepository implements AuthRepository {
  static const demoPassword = 'Demo@1234';

  static const demoUsers = <String, AppUser>{
    'admin@demo.edu': AppUser(
      id: 'demo-admin',
      email: 'admin@demo.edu',
      fullName: 'Priya Sharma',
      role: UserRole.admin,
    ),
    'faculty@demo.edu': AppUser(
      id: 'demo-faculty',
      email: 'faculty@demo.edu',
      fullName: 'Rahul Verma',
      role: UserRole.faculty,
    ),
    'student@demo.edu': AppUser(
      id: 'demo-student',
      email: 'student@demo.edu',
      fullName: 'Aarav Patel',
      role: UserRole.student,
    ),
  };

  AppUser? _current;
  final Map<String, String> _changedPasswords = {};

  Future<void> _delay() =>
      Future<void>.delayed(const Duration(milliseconds: 500));

  @override
  Future<AppUser?> restoreSession() async => _current;

  @override
  Future<AppUser> login(String email, String password) async {
    await _delay();
    final key = email.trim().toLowerCase();
    final user = demoUsers[key];
    final expected = _changedPasswords[key] ?? demoPassword;
    if (user == null || password != expected) {
      throw const ApiException(
        'invalid_credentials',
        'Incorrect email or password.',
        statusCode: 401,
      );
    }
    _current = user;
    return user;
  }

  @override
  Future<void> logout() async => _current = null;

  @override
  Future<String> requestPasswordReset(String email) async {
    await _delay();
    return 'Demo mode: no email is sent. In the real app, your college '
        'administrator sets up email delivery.';
  }

  @override
  Future<void> changePassword(String currentPassword, String newPassword) async {
    await _delay();
    final user = _current;
    if (user == null) {
      throw const ApiException('unauthorized', 'Please sign in again.',
          statusCode: 401);
    }
    final key = user.email;
    if (currentPassword != (_changedPasswords[key] ?? demoPassword)) {
      throw const ApiException(
        'invalid_password',
        'Your current password is incorrect.',
        statusCode: 400,
      );
    }
    _changedPasswords[key] = newPassword;
  }
}

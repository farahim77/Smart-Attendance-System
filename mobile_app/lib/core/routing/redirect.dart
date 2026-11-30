import '../../features/auth/providers/auth_controller.dart';

const publicPaths = {'/onboarding', '/login', '/forgot-password'};

/// Decides where the user may go. Pure function, so it is unit-tested.
///
/// Returns the path to redirect to, or `null` to allow [location].
///
/// The role used here comes from the server (`/auth/me` or the login
/// response). The backend still checks every request independently, so even
/// a tampered app cannot use another role's API.
String? resolveRedirect({
  required AuthState auth,
  required bool onboardingSeen,
  required String location,
}) {
  if (auth is AuthChecking || auth is AuthStartupError) {
    return location == '/splash' ? null : '/splash';
  }

  if (auth is AuthSignedIn) {
    final user = auth.user;
    if (user.mustChangePassword) {
      return location == '/change-password' ? null : '/change-password';
    }
    if (location == '/change-password') return null; // voluntary change
    final prefix = user.role.routePrefix;
    if (location.startsWith('$prefix/')) return null;
    return user.role.homePath;
  }

  // Signed out.
  if (!onboardingSeen) {
    return location == '/onboarding' ? null : '/onboarding';
  }
  if (publicPaths.contains(location)) return null;
  return '/login';
}

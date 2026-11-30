import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/screens/admin_dashboard_screen.dart';
import '../../features/admin/screens/academics_screens.dart';
import '../../features/admin/screens/admin_more_screen.dart';
import '../../features/admin/screens/settings_audit_screens.dart';
import '../../features/admin/screens/user_screens.dart';
import '../../features/faculty/screens/faculty_classes_screen.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../../features/auth/screens/change_password_screen.dart';
import '../../features/auth/screens/forgot_password_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/onboarding_screen.dart';
import '../../features/auth/screens/splash_screen.dart';
import '../../features/faculty/screens/faculty_dashboard_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/student/screens/student_attendance_screen.dart';
import '../../features/student/screens/student_dashboard_screen.dart';
import '../providers.dart';
import '../widgets/phase_pending_screen.dart';
import '../widgets/role_shell.dart';
import 'redirect.dart';

GoRoute _tab(String path, Widget child) =>
    GoRoute(path: path, pageBuilder: (c, s) => NoTransitionPage(child: child));

StatefulShellBranch _branch(String path, Widget child) =>
    StatefulShellBranch(routes: [_tab(path, child)]);

const _studentTabs = [
  ShellDestination('Dashboard', Icons.grid_view_outlined, Icons.grid_view_rounded),
  ShellDestination('Scan QR', Icons.qr_code_scanner_outlined, Icons.qr_code_scanner_rounded),
  ShellDestination('Attendance', Icons.fact_check_outlined, Icons.fact_check_rounded),
  ShellDestination('History', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
  ShellDestination('Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

const _facultyTabs = [
  ShellDestination('Dashboard', Icons.grid_view_outlined, Icons.grid_view_rounded),
  ShellDestination('My Classes', Icons.menu_book_outlined, Icons.menu_book_rounded),
  ShellDestination('Attendance', Icons.qr_code_2_outlined, Icons.qr_code_2_rounded),
  ShellDestination('Reports', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  ShellDestination('Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

const _adminTabs = [
  ShellDestination('Dashboard', Icons.grid_view_outlined, Icons.grid_view_rounded),
  ShellDestination('Users', Icons.people_outline_rounded, Icons.people_rounded),
  ShellDestination('Classes', Icons.class_outlined, Icons.class_rounded),
  ShellDestination('Reports', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  ShellDestination('More', Icons.menu_rounded, Icons.menu_open_rounded),
];

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run the redirect whenever sign-in state or onboarding flag changes.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) => refresh.value++);
  ref.listen(onboardingSeenProvider, (_, __) => refresh.value++);

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) => resolveRedirect(
      auth: ref.read(authControllerProvider),
      onboardingSeen: ref.read(onboardingSeenProvider),
      location: state.uri.path,
    ),
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: const Center(child: Text('Page not found')),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (c, s) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(
          path: '/forgot-password',
          builder: (c, s) => const ForgotPasswordScreen()),
      GoRoute(
          path: '/change-password',
          builder: (c, s) => const ChangePasswordScreen()),

      // ------------------------------------------------------- Student --
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) =>
            RoleShell(shell: shell, destinations: _studentTabs),
        branches: [
          _branch('/student/dashboard', const StudentDashboardScreen()),
          _branch(
            '/student/scan',
            const PhasePendingScreen(
              title: 'Scan attendance QR',
              phase: 5,
              icon: Icons.qr_code_scanner_rounded,
              description: 'Point your camera at the QR code your faculty '
                  'shows in class. A quick face check then confirms it is you.',
            ),
          ),
          _branch('/student/attendance', const StudentAttendanceScreen()),
          _branch(
            '/student/history',
            const PhasePendingScreen(
              title: 'History & calendar',
              phase: 8,
              icon: Icons.calendar_month_rounded,
              description: 'A monthly calendar of every class, with present '
                  'and absent days marked.',
            ),
          ),
          _branch('/student/profile', const ProfileScreen()),
        ],
      ),

      // ------------------------------------------------------- Faculty --
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) =>
            RoleShell(shell: shell, destinations: _facultyTabs),
        branches: [
          _branch('/faculty/dashboard', const FacultyDashboardScreen()),
          _branch('/faculty/classes', const FacultyClassesScreen()),
          _branch(
            '/faculty/attendance',
            const PhasePendingScreen(
              title: 'Attendance sessions',
              phase: 5,
              icon: Icons.qr_code_2_rounded,
              description: 'Start a session, show the live QR code and watch '
                  'students check in.',
            ),
          ),
          _branch(
            '/faculty/reports',
            const PhasePendingScreen(
              title: 'Reports',
              phase: 8,
              icon: Icons.bar_chart_rounded,
              description: 'Subject-wise reports, low-attendance lists, and '
                  'PDF / Excel downloads.',
            ),
          ),
          _branch('/faculty/profile', const ProfileScreen()),
        ],
      ),

      // --------------------------------------------------------- Admin --
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) =>
            RoleShell(shell: shell, destinations: _adminTabs),
        branches: [
          _branch('/admin/dashboard', const AdminDashboardScreen()),
          _branch('/admin/users', const AdminUsersScreen()),
          _branch('/admin/classes', const AdminAcademicsScreen()),
          _branch(
            '/admin/reports',
            const PhasePendingScreen(
              title: 'Reports',
              phase: 8,
              icon: Icons.bar_chart_rounded,
              description: 'Daily, monthly, department, class and defaulter '
                  'reports with PDF / Excel export.',
            ),
          ),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/admin/more',
              pageBuilder: (c, s) =>
                  const NoTransitionPage(child: AdminMoreScreen()),
              routes: [
                GoRoute(
                  path: ':item',
                  builder: (c, s) => _adminMoreItem(s.pathParameters['item']),
                ),
              ],
            ),
          ]),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

Widget _adminMoreItem(String? key) {
  if (key == 'profile') return const ProfileScreen(showAppBar: true);
  if (key == 'settings') return const AdminSettingsScreen();
  if (key == 'audit') return const AuditLogScreen();
  final item = adminMoreItems.where((i) => i.key == key).firstOrNull;
  if (item == null) {
    return Scaffold(
      appBar: AppBar(),
      body: const Center(child: Text('Page not found')),
    );
  }
  return PhasePendingScreen(
    title: item.title,
    phase: item.phase ?? 4,
    icon: item.icon,
    description: item.description,
    showAppBar: true,
  );
}

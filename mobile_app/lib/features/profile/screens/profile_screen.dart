import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/app_page.dart';
import '../../../core/widgets/management_ui.dart';
import '../../../models/management.dart';
import '../../../models/user.dart';
import '../../admin/data/management_repository.dart';
import '../../auth/providers/auth_controller.dart';

final _studentProfileProvider = FutureProvider.autoDispose<StudentProfile>(
    (ref) => ref.watch(managementRepositoryProvider).studentProfile());

class _StudentAcademicCard extends ConsumerWidget {
  const _StudentAcademicCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    Widget row(String label, String? value) => ListTile(
          dense: true,
          title: Text(label),
          trailing: Text(value ?? '—', style: const TextStyle(fontWeight: FontWeight.w600)),
        );
    return Card(
      child: ref.watch(_studentProfileProvider).when(
            loading: () => const Padding(
                padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => ListTile(
              title: const Text('Academic details'),
              subtitle: Text(errorText(e)),
              trailing: IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => ref.invalidate(_studentProfileProvider)),
            ),
            data: (p) => Column(children: [
              ListTile(title: Text('Academic details', style: theme.textTheme.titleMedium)),
              row('Roll number', p.rollNumber),
              row('Enrollment no.', p.enrollmentNumber),
              row('Department', p.departmentName),
              row('Course', p.courseName),
              row('Section', p.sectionLabel ?? 'Not assigned yet'),
              if (p.academicYear != null) row('Year · Semester', '${p.academicYear} · ${p.semester}'),
            ]),
          ),
    );
  }
}

/// Shared by all roles: identity, appearance, password, sign out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.showAppBar = false});

  /// True when pushed as its own page (admin "More" menu).
  final bool showAppBar;

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will need your password to sign in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(authControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = watchCurrentUser(ref);
    final themeMode = ref.watch(themeModeProvider);
    if (user == null) return const SizedBox.shrink();

    final cards = <Widget>[
      Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Container(
                width: 88,
                height: 88,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Text(
                  user.initials,
                  style: theme.textTheme.headlineMedium
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                user.fullName,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                user.email,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Chip(
                avatar: Icon(Icons.verified_user_outlined,
                    size: 18, color: scheme.primary),
                label: Text('${user.role.label} account'),
              ),
            ],
          ),
        ),
      ),
      if (user.role == UserRole.student) ...[
        const SizedBox(height: 16),
        const _StudentAcademicCard(),
      ],
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Appearance', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('System'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Light'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Dark'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {themeMode},
                onSelectionChanged: (s) =>
                    ref.read(themeModeProvider.notifier).setMode(s.first),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.lock_reset_rounded),
              title: const Text('Change password'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/change-password'),
            ),
            const Divider(height: 1),
            const ListTile(
              leading: Icon(Icons.info_outline_rounded),
              title: Text('App version'),
              subtitle: Text(AppConfig.appVersion),
            ),
            const Divider(height: 1),
            const ListTile(
              leading: Icon(Icons.dns_outlined),
              title: Text('Server'),
              subtitle: Text(AppConfig.useMockApi
                  ? 'Demo mode — sample data, nothing is saved'
                  : AppConfig.apiBaseUrl),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        onPressed: () => _confirmSignOut(context, ref),
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Sign out'),
      ),
    ];

    if (showAppBar) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: cards,
        ),
      );
    }
    return AppPage(
      title: 'Profile',
      subtitle: 'Your campus identity',
      children: cards,
    );
  }
}

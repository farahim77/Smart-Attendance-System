import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_page.dart';

class AdminMoreItem {
  const AdminMoreItem({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
    this.phase,
  });

  final String key;
  final String title;
  final String description;
  final IconData icon;

  /// The phase that builds this screen; null if it already exists.
  final int? phase;
}

const adminMoreItems = <AdminMoreItem>[
  AdminMoreItem(
    key: 'profile',
    title: 'Profile & appearance',
    description: 'Your account, theme, password and sign out.',
    icon: Icons.person_outline_rounded,
  ),
  AdminMoreItem(
    key: 'attendance',
    title: 'Attendance records',
    description: 'Browse attendance by department, class, student or faculty.',
    icon: Icons.fact_check_outlined,
    phase: 8,
  ),
  AdminMoreItem(
    key: 'face',
    title: 'Face enrollment approvals',
    description: 'Review and approve student face enrollments.',
    icon: Icons.face_retouching_natural_outlined,
    phase: 6,
  ),
  AdminMoreItem(
    key: 'settings',
    title: 'Attendance rules & settings',
    description: 'Minimum %, QR timing, face threshold, retries and geofence.',
    icon: Icons.tune_rounded,
  ),
  AdminMoreItem(
    key: 'audit',
    title: 'Audit logs',
    description: 'Who changed what, and when.',
    icon: Icons.policy_outlined,
  ),
];

class AdminMoreScreen extends StatelessWidget {
  const AdminMoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppPage(
      title: 'More',
      subtitle: 'Settings and other tools',
      children: [
        Card(
          child: Column(
            children: [
              for (var i = 0; i < adminMoreItems.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  leading: Icon(adminMoreItems[i].icon,
                      color: theme.colorScheme.primary),
                  title: Text(adminMoreItems[i].title),
                  subtitle: Text(adminMoreItems[i].description),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      context.push('/admin/more/${adminMoreItems[i].key}'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_page.dart';
import '../../../core/widgets/attendance_widgets.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/state_views.dart';
import '../../../models/dashboard.dart';
import '../../auth/providers/auth_controller.dart';
import '../../dashboard/data/dashboard_repository.dart';

class FacultyDashboardScreen extends ConsumerWidget {
  const FacultyDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = watchCurrentUser(ref);
    final dashboard = ref.watch(facultyDashboardProvider);

    return AppPage(
      title: 'Hello, ${user?.firstName ?? ''}',
      subtitle: 'Faculty · ${formatDay(DateTime.now())}',
      trailing: InitialsButton(
        initials: user?.initials ?? '?',
        onPressed: () => context.go('/faculty/profile'),
      ),
      onRefresh: () => ref.refresh(facultyDashboardProvider.future),
      children: [
        dashboard.when(
          data: (d) => _Body(d),
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(facultyDashboardProvider),
          ),
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.d);

  final FacultyDashboard d;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatGrid(children: [
          StatCard(
            icon: Icons.menu_book_outlined,
            label: 'Assigned subjects',
            value: '${d.assignedSubjects}',
          ),
          StatCard(
            icon: Icons.groups_outlined,
            label: 'Assigned sections',
            value: '${d.assignedSections}',
          ),
          StatCard(
            icon: Icons.school_outlined,
            label: 'Total students',
            value: '${d.totalStudents}',
          ),
          StatCard(
            icon: Icons.insights_rounded,
            label: 'Average attendance',
            value: formatPercent(d.averagePercent),
            accent: levelColor(
                attendanceLevel(d.averagePercent, d.minPercent), scheme),
          ),
        ]),
        const SizedBox(height: 28),
        const SectionHeader(title: "Today's sessions"),
        const SizedBox(height: 12),
        if (d.todaySessions.isEmpty)
          const EmptyState(
            icon: Icons.event_available_outlined,
            title: 'No sessions today',
            message: 'Sessions you schedule for today will appear here.',
          )
        else
          for (final s in d.todaySessions) ...[
            SessionTile(session: s),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 16),
        const SectionHeader(title: 'Recent sessions'),
        const SizedBox(height: 12),
        if (d.recentSessions.isEmpty)
          const EmptyState(
            icon: Icons.history_rounded,
            title: 'No sessions yet',
            message: 'Your past attendance sessions will be listed here.',
          )
        else
          for (final s in d.recentSessions) ...[
            SessionTile(session: s),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

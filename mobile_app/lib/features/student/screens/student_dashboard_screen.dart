import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_page.dart';
import '../../../core/widgets/attendance_widgets.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/state_views.dart';
import '../../../models/dashboard.dart';
import '../../auth/providers/auth_controller.dart';
import '../../dashboard/data/dashboard_repository.dart';

class StudentDashboardScreen extends ConsumerWidget {
  const StudentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = watchCurrentUser(ref);
    final dashboard = ref.watch(studentDashboardProvider);

    return AppPage(
      title: 'Hello, ${user?.firstName ?? ''}',
      subtitle: 'Student · ${formatDay(DateTime.now())}',
      trailing: InitialsButton(
        initials: user?.initials ?? '?',
        onPressed: () => context.go('/student/profile'),
      ),
      onRefresh: () => ref.refresh(studentDashboardProvider.future),
      children: [
        dashboard.when(
          data: (d) => _Body(d),
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(studentDashboardProvider),
          ),
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.d);

  final StudentDashboard d;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lowSubjects = d.subjects
        .where((s) => s.percent != null && s.percent! < d.minPercent)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AttendanceHeroCard(
          percent: d.overallPercent,
          conducted: d.conducted,
          present: d.present,
          minPercent: d.minPercent,
        ),
        const SizedBox(height: 16),
        StatGrid(children: [
          StatCard(
            icon: Icons.calendar_month_outlined,
            label: 'Classes conducted',
            value: '${d.conducted}',
          ),
          StatCard(
            icon: Icons.check_circle_outline_rounded,
            label: 'Attended',
            value: '${d.present}',
            accent: AppColors.success,
          ),
          StatCard(
            icon: Icons.cancel_outlined,
            label: 'Absent',
            value: '${d.absent}',
            accent: scheme.error,
          ),
          StatCard(
            icon: Icons.hourglass_bottom_rounded,
            label: 'Pending review',
            value: '${d.pendingReview}',
            accent: AppColors.warning,
          ),
        ]),
        if (lowSubjects.isNotEmpty) ...[
          const SizedBox(height: 16),
          MessageBanner(
            message: 'Below ${formatPercent(d.minPercent)} in '
                '${lowSubjects.length} ${lowSubjects.length == 1 ? 'subject' : 'subjects'}: '
                '${lowSubjects.map((s) => s.name).join(', ')}.',
          ),
        ],
        const SizedBox(height: 28),
        SectionHeader(
          title: 'Subject attendance',
          action: d.subjects.isEmpty
              ? null
              : TextButton(
                  onPressed: () => context.go('/student/attendance'),
                  child: const Text('View all'),
                ),
        ),
        const SizedBox(height: 12),
        if (d.subjects.isEmpty)
          const EmptyState(
            icon: Icons.menu_book_outlined,
            title: 'No subjects yet',
            message: 'Your administrator adds you to your class and its '
                'subjects. If this looks wrong, please contact them.',
          )
        else
          for (final s in d.subjects.take(4)) ...[
            SubjectAttendanceTile(subject: s, minPercent: d.minPercent),
            const SizedBox(height: 12),
          ],
        const SizedBox(height: 16),
        const SectionHeader(title: 'Recent attendance'),
        const SizedBox(height: 12),
        if (d.recent.isEmpty)
          const EmptyState(
            icon: Icons.history_rounded,
            title: 'Nothing here yet',
            message: 'Classes you attend will appear here.',
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < d.recent.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    title: Text(d.recent[i].subjectName),
                    subtitle: Text(
                      '${formatDay(d.recent[i].startsAt)} · ${formatTime(d.recent[i].startsAt)}',
                    ),
                    trailing:
                        StatusPill.attendance(d.recent[i].status, scheme),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

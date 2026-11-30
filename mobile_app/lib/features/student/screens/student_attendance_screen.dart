import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_page.dart';
import '../../../core/widgets/attendance_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../dashboard/data/dashboard_repository.dart';

/// Subject-wise attendance, lowest first so problems are seen immediately.
class StudentAttendanceScreen extends ConsumerWidget {
  const StudentAttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(studentDashboardProvider);
    return AppPage(
      title: 'My attendance',
      subtitle: 'Every subject, lowest first',
      onRefresh: () => ref.refresh(studentDashboardProvider.future),
      children: [
        dashboard.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(studentDashboardProvider),
          ),
          data: (d) {
            if (d.subjects.isEmpty) {
              return const EmptyState(
                icon: Icons.menu_book_outlined,
                title: 'No subjects yet',
                message: 'Your administrator adds you to your class and its '
                    'subjects. If this looks wrong, please contact them.',
              );
            }
            final sorted = [...d.subjects]..sort((a, b) =>
                (a.percent ?? 101).compareTo(b.percent ?? 101));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Overall ${formatPercent(d.overallPercent)} · '
                  'minimum ${formatPercent(d.minPercent)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                for (final s in sorted) ...[
                  SubjectAttendanceTile(subject: s, minPercent: d.minPercent),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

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

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = watchCurrentUser(ref);
    final dashboard = ref.watch(adminDashboardProvider);

    return AppPage(
      title: 'Hello, ${user?.firstName ?? ''}',
      subtitle: 'Administrator · ${formatDay(DateTime.now())}',
      trailing: InitialsButton(
        initials: user?.initials ?? '?',
        onPressed: () => context.go('/admin/more/profile'),
      ),
      onRefresh: () => ref.refresh(adminDashboardProvider.future),
      children: [
        dashboard.when(
          data: (d) => _Body(d),
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(adminDashboardProvider),
          ),
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.d);

  final AdminDashboard d;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final marked = d.todayPresent + d.todayAbsent;
    final todayPercent = percentOf(d.todayPresent, marked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatGrid(children: [
          StatCard(
            icon: Icons.school_outlined,
            label: 'Students',
            value: '${d.totalStudents}',
          ),
          StatCard(
            icon: Icons.badge_outlined,
            label: 'Faculty',
            value: '${d.totalFaculty}',
          ),
          StatCard(
            icon: Icons.account_balance_outlined,
            label: 'Departments',
            value: '${d.totalDepartments}',
          ),
          StatCard(
            icon: Icons.class_outlined,
            label: 'Classes',
            value: '${d.totalClasses}',
          ),
        ]),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's attendance", style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '${d.todaySessions} sessions held so far',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _Metric(
                        label: 'Present',
                        value: '${d.todayPresent}',
                        color: AppColors.success),
                    _Metric(
                        label: 'Absent',
                        value: '${d.todayAbsent}',
                        color: scheme.error),
                    _Metric(
                        label: 'Rate',
                        value: formatPercent(todayPercent),
                        color: scheme.primary),
                  ],
                ),
                const SizedBox(height: 16),
                PercentBar(percent: todayPercent, minPercent: d.minPercent),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Monthly attendance',
                          style: theme.textTheme.titleLarge),
                    ),
                    Text(
                      'Avg ${formatPercent(d.averagePercent)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: levelColor(
                            attendanceLevel(d.averagePercent, d.minPercent),
                            scheme),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (d.monthlyTrend.isEmpty)
                  Text('No attendance recorded yet.',
                      style: theme.textTheme.bodyMedium)
                else
                  _TrendChart(points: d.monthlyTrend, minPercent: d.minPercent),
                const SizedBox(height: 12),
                Text(
                  'Present ÷ conducted classes, all departments. '
                  'Amber/red bars are below ${formatPercent(d.minPercent)}.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(color: color),
            ),
          ),
          Text(label, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Simple bar chart; full interactive charts arrive with reports (Phase 8).
class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.points, required this.minPercent});

  final List<MonthPoint> points;
  final double minPercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 180,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final p in points)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(formatPercent(p.percent),
                          style: theme.textTheme.labelSmall),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor:
                              ((p.percent ?? 0) / 100).clamp(0.02, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: levelColor(
                                  attendanceLevel(p.percent, minPercent),
                                  scheme),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(8)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(formatMonthShort(p.month),
                        style: theme.textTheme.labelMedium),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

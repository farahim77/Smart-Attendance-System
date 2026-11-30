import 'package:flutter/material.dart';

import '../../models/attendance_status.dart';
import '../../models/dashboard.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

Color levelColor(AttendanceLevel level, ColorScheme scheme) => switch (level) {
      AttendanceLevel.good => AppColors.success,
      AttendanceLevel.warning => AppColors.warning,
      AttendanceLevel.critical => scheme.error,
      AttendanceLevel.none => scheme.outline,
    };

/// The big blue card at the top of the student dashboard.
/// With no conducted classes it shows "—", never a misleading 0%.
class AttendanceHeroCard extends StatelessWidget {
  const AttendanceHeroCard({
    super.key,
    required this.percent,
    required this.conducted,
    required this.present,
    required this.minPercent,
  });

  final double? percent;
  final int conducted;
  final int present;
  final double minPercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = attendanceLevel(percent, minPercent);
    final needed = classesNeededToReach(
      present: present,
      conducted: conducted,
      minPercent: minPercent,
    );

    final (chip, headline, detail) = switch (level) {
      AttendanceLevel.none => (
          'No classes yet',
          'Your attendance starts here',
          'It appears after your first class is conducted.'
        ),
      AttendanceLevel.good => (
          'On track',
          'Keep showing up.',
          '$present of $conducted classes attended'
        ),
      AttendanceLevel.warning => (
          'Close to the limit',
          'Attend every class.',
          'Attend the next $needed ${needed == 1 ? 'class' : 'classes'} to get back above ${formatPercent(minPercent)}.'
        ),
      AttendanceLevel.critical => (
          'Below target',
          'Action needed.',
          'You need $needed more ${needed == 1 ? 'class' : 'classes'} in a row to reach ${formatPercent(minPercent)}.'
        ),
    };

    const white = Colors.white;
    final white70 = Colors.white.withValues(alpha: 0.8);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brand, AppColors.brandDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.school_outlined, color: white, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'YOUR ATTENDANCE',
                    style: TextStyle(
                      color: white,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  chip,
                  style: const TextStyle(
                      color: white, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                formatPercent(percent),
                style: theme.textTheme.displayMedium?.copyWith(
                  color: white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(detail, style: TextStyle(color: white70)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ((percent ?? 0) / 100).clamp(0.0, 1.0),
              minHeight: 8,
              color: white,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${formatPercent(minPercent)} minimum attendance target',
            style: TextStyle(color: white70),
          ),
        ],
      ),
    );
  }
}

class PercentBar extends StatelessWidget {
  const PercentBar({super.key, required this.percent, required this.minPercent});

  final double? percent;
  final double minPercent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: ((percent ?? 0) / 100).clamp(0.0, 1.0),
        minHeight: 6,
        color: levelColor(attendanceLevel(percent, minPercent), scheme),
        backgroundColor: scheme.surfaceContainerHighest,
      ),
    );
  }
}

class SubjectAttendanceTile extends StatelessWidget {
  const SubjectAttendanceTile({
    super.key,
    required this.subject,
    required this.minPercent,
  });

  final SubjectAttendance subject;
  final double minPercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = levelColor(
        attendanceLevel(subject.percent, minPercent), theme.colorScheme);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subject.name,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${subject.code} · ${subject.present}/${subject.conducted} classes',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatPercent(subject.percent),
                  style: theme.textTheme.titleLarge?.copyWith(color: color),
                ),
              ],
            ),
            const SizedBox(height: 12),
            PercentBar(percent: subject.percent, minPercent: minPercent),
          ],
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color});

  factory StatusPill.attendance(AttendanceStatus status, ColorScheme scheme) =>
      StatusPill(
        label: status.label,
        color: switch (status) {
          AttendanceStatus.present => AppColors.success,
          AttendanceStatus.absent => scheme.error,
          AttendanceStatus.pendingReview => AppColors.warning,
          AttendanceStatus.excused => scheme.outline,
        },
      );

  factory StatusPill.session(SessionStatus status, ColorScheme scheme) =>
      StatusPill(
        label: status.label,
        color: switch (status) {
          SessionStatus.open => AppColors.success,
          SessionStatus.scheduled => scheme.primary,
          SessionStatus.closed => scheme.outline,
          SessionStatus.cancelled => scheme.error,
        },
      );

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class SessionTile extends StatelessWidget {
  const SessionTile({super.key, required this.session});

  final SessionSummary session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 64,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatTime(session.startsAt),
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    formatTime(session.endsAt),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.subjectName,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${session.subjectCode} · ${session.sectionLabel} · '
                    '${session.presentCount}/${session.totalStudents} present',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill.session(session.status, scheme),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/attendance_widgets.dart';
import '../../../core/widgets/management_ui.dart';
import '../../../models/management.dart';
import '../../admin/data/management_repository.dart';
import '../../dashboard/data/dashboard_repository.dart';

final facultyClassesProvider = FutureProvider.autoDispose<List<FacultyClass>>(
    (ref) => ref.watch(managementRepositoryProvider).facultyClasses());

final _rosterProvider =
    FutureProvider.autoDispose.family<List<SectionStudent>, (String, String)>(
        (ref, key) => ref
            .watch(managementRepositoryProvider)
            .facultySectionStudents(key.$1, subjectId: key.$2));

class FacultyClassesScreen extends ConsumerWidget {
  const FacultyClassesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('My classes')),
      body: RequiresServer(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(facultyClassesProvider.future),
          child: AsyncListView<FacultyClass>(
            value: ref.watch(facultyClassesProvider),
            onRetry: () => ref.invalidate(facultyClassesProvider),
            emptyIcon: Icons.menu_book_outlined,
            emptyTitle: 'No classes assigned',
            emptyMessage: 'Your administrator assigns subjects and sections to you.',
            itemBuilder: (context, c) => Card(
              child: ListTile(
                leading: CircleAvatar(child: Text(c.subjectCode.substring(0, c.subjectCode.length.clamp(0, 2)))),
                title: Text('${c.subjectCode} · ${c.subjectName}'),
                subtitle: Text('${c.sectionLabel} · ${c.studentCount} students'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => FacultyRosterScreen(klass: c))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FacultyRosterScreen extends ConsumerStatefulWidget {
  const FacultyRosterScreen({super.key, required this.klass});
  final FacultyClass klass;

  @override
  ConsumerState<FacultyRosterScreen> createState() => _FacultyRosterScreenState();
}

class _FacultyRosterScreenState extends ConsumerState<FacultyRosterScreen> {
  bool _lowOnly = false;

  @override
  Widget build(BuildContext context) {
    final key = (widget.klass.sectionId, widget.klass.subjectId);
    final min = ref.watch(facultyDashboardProvider).asData?.value.minPercent ?? 75;
    final roster = ref.watch(_rosterProvider(key)).whenData((list) {
      final sorted = [...list]..sort((a, b) => (a.percent ?? 101).compareTo(b.percent ?? 101));
      return _lowOnly ? sorted.where((s) => s.percent != null && s.percent! < min).toList() : sorted;
    });
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.klass.subjectCode} · ${widget.klass.sectionLabel}')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(_rosterProvider(key).future),
        child: AsyncListView<SectionStudent>(
          value: roster,
          onRetry: () => ref.invalidate(_rosterProvider(key)),
          emptyIcon: Icons.groups_outlined,
          emptyTitle: _lowOnly ? 'Nobody below ${formatPercent(min)}' : 'No students yet',
          emptyMessage: _lowOnly
              ? 'Every student is at or above the minimum in this subject.'
              : 'Your administrator adds students to this section.',
          header: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: Text('Attendance in ${widget.klass.subjectName}, lowest first')),
              FilterChip(
                label: Text('Below ${formatPercent(min)}'),
                selected: _lowOnly,
                onSelected: (v) => setState(() => _lowOnly = v),
              ),
            ]),
          ),
          itemBuilder: (context, s) => Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text('${s.fullName}\n${s.rollNumber} · ${s.present ?? 0}/${s.conducted ?? 0} classes'),
                    ),
                    Text(formatPercent(s.percent),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: levelColor(attendanceLevel(s.percent, min), scheme))),
                  ]),
                  const SizedBox(height: 8),
                  PercentBar(percent: s.percent, minPercent: min),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

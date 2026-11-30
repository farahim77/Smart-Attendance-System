import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/management_ui.dart';
import '../../../core/widgets/state_views.dart';
import '../../../models/management.dart';
import '../../../models/user.dart';
import '../data/management_repository.dart';
import '../providers/management_providers.dart';

// ============================================================ User search ==

/// Paged, searchable user list. Used by the Users tab and the pickers.
class _UserSearchList extends ConsumerStatefulWidget {
  const _UserSearchList({super.key, required this.onTap, this.fixedRole, this.showRoleFilter = true});
  final void Function(UserListItem) onTap;
  final UserRole? fixedRole;
  final bool showRoleFilter;

  @override
  ConsumerState<_UserSearchList> createState() => _UserSearchListState();
}

class _UserSearchListState extends ConsumerState<_UserSearchList> {
  final _search = TextEditingController();
  Timer? _debounce;
  UserRole? _role;
  bool _showInactive = false;
  final List<UserListItem> _items = [];
  int _page = 0;
  bool _hasMore = true, _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _role = widget.fixedRole;
    reload();
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    setState(() {
      _items.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final page = await ref.read(managementRepositoryProvider).users(
            role: _role,
            query: _search.text,
            active: _showInactive ? null : true,
            page: _page + 1,
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _page = page.page;
        _hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search name, email, roll no. or employee code',
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), reload);
            },
          ),
        ),
        if (widget.showRoleFilter)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                for (final r in <UserRole?>[null, ...UserRole.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(r == null ? 'All' : '${r.label}s'),
                      selected: _role == r,
                      onSelected: (_) {
                        _role = r;
                        reload();
                      },
                    ),
                  ),
                FilterChip(
                  label: const Text('Show inactive'),
                  selected: _showInactive,
                  onSelected: (v) {
                    _showInactive = v;
                    reload();
                  },
                ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: reload,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _loadMore();
                return false;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  for (final u in _items)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: u.isActive ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                          child: Text(u.fullName.isEmpty ? '?' : u.fullName[0].toUpperCase()),
                        ),
                        title: Text(u.fullName),
                        subtitle: Text([
                          u.role.label,
                          if (u.identifier != null) u.identifier!,
                          if (u.subtitle != null) u.subtitle!,
                          if (!u.isActive) 'Inactive',
                        ].join(' · ')),
                        trailing: u.mustChangePassword
                            ? const Tooltip(message: 'Has not chosen a password yet', child: Icon(Icons.key_outlined))
                            : null,
                        onTap: () => widget.onTap(u),
                      ),
                    ),
                  if (_loading) const LoadingView(),
                  if (_error != null)
                    ErrorView(error: _error!, onRetry: _items.isEmpty ? reload : _loadMore),
                  if (!_loading && _error == null && _items.isEmpty)
                    const EmptyState(
                      icon: Icons.people_outline_rounded,
                      title: 'No users found',
                      message: 'Try a different search, or add someone with the + button.',
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final _listKey = GlobalKey<_UserSearchListState>();

  Future<void> _open(Widget page) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => page));
    if (changed == true) _listKey.currentState?.reload();
  }

  void _addMenu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in UserRole.values)
              ListTile(
                leading: const Icon(Icons.person_add_alt_rounded),
                title: Text('Add ${r.label.toLowerCase()}'),
                onTap: () {
                  Navigator.pop(c);
                  _open(UserFormScreen(role: r));
                },
              ),
            ListTile(
              leading: const Icon(Icons.upload_file_rounded),
              title: const Text('Import students from CSV'),
              onTap: () {
                Navigator.pop(c);
                _open(const ImportStudentsScreen());
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Users')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _addMenu, icon: const Icon(Icons.add_rounded), label: const Text('Add')),
      body: RequiresServer(
        child: _UserSearchList(
          key: _listKey,
          onTap: (u) => _open(UserDetailScreen(userId: u.id)),
        ),
      ),
    );
  }
}

/// Bottom sheet to pick a user (e.g. a student to add to a section).
class UserPickerSheet extends StatelessWidget {
  const UserPickerSheet({super.key, required this.role, required this.title});
  final UserRole role;
  final String title;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Column(
        children: [
          ListTile(
            title: Text(title, style: Theme.of(context).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
          ),
          Expanded(
            child: _UserSearchList(
              fixedRole: role,
              showRoleFilter: false,
              onTap: (u) => Navigator.pop(context, u),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================ Create/edit ==

class UserFormScreen extends ConsumerStatefulWidget {
  const UserFormScreen({super.key, required this.role, this.existing});
  final UserRole role;
  final UserDetail? existing;

  @override
  ConsumerState<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends ConsumerState<UserFormScreen> {
  final _form = GlobalKey<FormState>();
  late final UserDetail? e = widget.existing;
  late final _name = TextEditingController(text: e?.fullName);
  late final _email = TextEditingController(text: e?.email);
  late final _phone = TextEditingController(text: e?.phone);
  late final _roll = TextEditingController(text: e?.student?.rollNumber);
  late final _enrollmentNo = TextEditingController(text: e?.student?.enrollmentNumber);
  late final _year = TextEditingController(
      text: '${e?.student?.admissionYear ?? DateTime.now().year}');
  late final _empCode = TextEditingController(text: e?.faculty?.employeeCode);
  late final _designation = TextEditingController(text: e?.faculty?.designation);
  late String? _deptId = e?.student?.departmentId ?? e?.faculty?.departmentId;
  late String? _courseId = e?.student?.courseId;
  String? _sectionId;
  bool _busy = false;
  String? _error;

  bool get _editing => e != null;
  UserRole get role => widget.role;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _roll, _enrollmentNo, _year, _empCode, _designation]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
  String? _orNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (role != UserRole.admin && _deptId == null) {
      setState(() => _error = 'Choose a department.');
      return;
    }
    if (role == UserRole.student && _courseId == null) {
      setState(() => _error = 'Choose a course.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(managementRepositoryProvider);
    final body = <String, dynamic>{
      'full_name': _name.text.trim(),
      'email': _email.text.trim(),
      'phone': _orNull(_phone),
      if (role == UserRole.student) ...{
        'roll_number': _roll.text.trim(),
        'enrollment_number': _orNull(_enrollmentNo),
        'admission_year': int.parse(_year.text),
        'department_id': _deptId,
        if (!_editing) 'course_id': _courseId,
        if (!_editing && _sectionId != null) 'section_id': _sectionId,
      },
      if (role == UserRole.faculty) ...{
        'employee_code': _empCode.text.trim(),
        'designation': _orNull(_designation),
        'department_id': _deptId,
      },
    };
    try {
      if (_editing) {
        await repo.updateUser(e!.id, body);
        if (mounted) Navigator.pop(context, true);
      } else {
        final created = await repo.createUser(role, body);
        if (!mounted) return;
        await showTemporaryPassword(context,
            name: created.user.fullName, email: created.user.email, password: created.temporaryPassword);
        if (mounted) Navigator.pop(context, true);
      }
    } catch (err) {
      if (mounted) setState(() => _error = errorText(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).whenData((l) => l.where((d) => d.isActive).toList());
    final courses = _deptId == null
        ? const AsyncValue<List<Course>>.data([])
        : ref.watch(coursesProvider(_deptId)).whenData((l) => l.where((c) => c.isActive).toList());
    final sections = _courseId == null || _editing
        ? const AsyncValue<List<SectionItem>>.data([])
        : ref.watch(allSectionsForCourseProvider(_courseId!));

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit ${e!.fullName}' : 'Add ${role.label.toLowerCase()}')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: _req),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'College email'),
              validator: validateEmail,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)'),
            ),
            if (role != UserRole.admin) ...[
              const SizedBox(height: 12),
              AsyncDropdown<Department>(
                label: 'Department',
                value: _deptId,
                items: depts,
                idOf: (d) => d.id,
                labelOf: (d) => d.name,
                onChanged: (v) => setState(() {
                  _deptId = v;
                  if (!_editing) {
                    _courseId = null;
                    _sectionId = null;
                  }
                }),
              ),
            ],
            if (role == UserRole.student) ...[
              const SizedBox(height: 12),
              AsyncDropdown<Course>(
                label: 'Course',
                value: _courseId,
                items: courses,
                idOf: (c) => c.id,
                labelOf: (c) => c.name,
                enabled: !_editing,
                onChanged: (v) => setState(() {
                  _courseId = v;
                  _sectionId = null;
                }),
              ),
              if (!_editing) ...[
                const SizedBox(height: 12),
                AsyncDropdown<SectionItem>(
                  label: 'Section (optional)',
                  value: _sectionId,
                  items: sections,
                  idOf: (s) => s.id,
                  labelOf: (s) => s.label,
                  onChanged: (v) => setState(() => _sectionId = v),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _roll,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Roll number'),
                validator: _req,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _enrollmentNo,
                decoration: const InputDecoration(labelText: 'Enrollment / PRN number (optional)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _year,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Admission year'),
                validator: (v) {
                  final y = int.tryParse(v ?? '');
                  return y == null || y < 2000 || y > 2100 ? 'Enter a year like 2025' : null;
                },
              ),
            ],
            if (role == UserRole.faculty) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _empCode,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Employee code'),
                validator: _req,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _designation,
                decoration: const InputDecoration(labelText: 'Designation (optional)'),
              ),
            ],
            const SizedBox(height: 20),
            if (_error != null) ...[MessageBanner(message: _error!), const SizedBox(height: 12)],
            if (!_editing)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: MessageBanner(
                  kind: MessageKind.info,
                  message: 'A temporary password is created and shown once. '
                      'The user must change it at first sign-in.',
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : (_editing ? 'Save changes' : 'Create account')),
            ),
          ],
        ),
      ),
    );
  }
}

// ================================================================ Detail ==

class UserDetailScreen extends ConsumerStatefulWidget {
  const UserDetailScreen({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends ConsumerState<UserDetailScreen> {
  bool _changed = false;

  void _refresh() {
    _changed = true;
    ref.invalidate(userDetailProvider(widget.userId));
  }

  Future<void> _edit(UserDetail u) async {
    final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => UserFormScreen(role: u.role, existing: u)));
    if (saved == true) _refresh();
  }

  Future<void> _resetPassword(UserDetail u) async {
    final ok = await confirmDialog(context,
        title: 'Reset password?',
        message: '${u.fullName} will be signed out everywhere and get a new temporary password.',
        confirmLabel: 'Reset');
    if (!ok || !mounted) return;
    try {
      final pw = await ref.read(managementRepositoryProvider).resetPassword(u.id);
      if (!mounted) return;
      await showTemporaryPassword(context, name: u.fullName, email: u.email, password: pw);
      _refresh();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  Future<void> _toggleActive(UserDetail u) async {
    final ok = await confirmDialog(context,
        title: u.isActive ? 'Deactivate ${u.fullName}?' : 'Activate ${u.fullName}?',
        message: u.isActive
            ? 'They are signed out immediately and cannot sign in. Their history is kept '
                'and you can activate the account again later.'
            : 'They will be able to sign in again.',
        confirmLabel: u.isActive ? 'Deactivate' : 'Activate',
        destructive: u.isActive);
    if (!ok || !mounted) return;
    if (await runGuarded(context, () => ref.read(managementRepositoryProvider).setActive(u.id, !u.isActive))) {
      _refresh();
    }
  }

  Future<void> _moveSection(UserDetail u) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (c) => Consumer(builder: (c, ref, _) {
        final sections = ref.watch(allSectionsForCourseProvider(u.student!.courseId));
        return SimpleDialog(
          title: const Text('Move to section'),
          children: sections.when(
            loading: () => [const LoadingView()],
            error: (e, _) => [Padding(padding: const EdgeInsets.all(16), child: Text(errorText(e)))],
            data: (list) => list.isEmpty
                ? [const Padding(padding: EdgeInsets.all(16), child: Text('This course has no sections yet.'))]
                : [
                    for (final s in list)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(c, s.id),
                        child: Text('${s.label}${s.id == u.student!.sectionId ? '  (current)' : ''}'),
                      ),
                  ],
          ),
        );
      }),
    );
    if (picked == null || picked == u.student!.sectionId || !mounted) return;
    if (await runGuarded(
        context, () => ref.read(managementRepositoryProvider).enroll(u.student!.studentId, picked),
        success: 'Section updated')) {
      _refresh();
    }
  }

  Widget _row(String label, String? value) => ListTile(
        dense: true,
        title: Text(label),
        trailing: Text(value ?? '—', style: const TextStyle(fontWeight: FontWeight.w600)),
      );

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(userDetailProvider(widget.userId));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('User')),
        body: detail.when(
          loading: () => const LoadingView(),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: ErrorView(error: e, onRetry: () => ref.invalidate(userDetailProvider(widget.userId))),
          ),
          data: (u) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  title: Text(u.fullName, style: Theme.of(context).textTheme.titleLarge),
                  subtitle: Text('${u.email}\n${u.role.label}${u.isActive ? '' : ' · Inactive'}'),
                  isThreeLine: true,
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(children: [
                  _row('Phone', u.phone),
                  _row('Last sign-in', u.lastLoginAt == null ? 'Never' : '${formatDay(u.lastLoginAt!)} ${formatTime(u.lastLoginAt!)}'),
                  _row('Password', u.mustChangePassword ? 'Temporary (not changed yet)' : 'Set by user'),
                  if (u.student != null) ...[
                    _row('Roll number', u.student!.rollNumber),
                    _row('Enrollment no.', u.student!.enrollmentNumber),
                    _row('Department', u.student!.departmentName),
                    _row('Course', u.student!.courseName),
                    _row('Admission year', '${u.student!.admissionYear}'),
                    _row('Section', u.student!.sectionLabel ?? 'Not in a section'),
                  ],
                  if (u.faculty != null) ...[
                    _row('Employee code', u.faculty!.employeeCode),
                    _row('Department', u.faculty!.departmentName),
                    _row('Designation', u.faculty!.designation),
                    _row('Teaching assignments', '${u.faculty!.activeAssignments}'),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                  onPressed: () => _edit(u), icon: const Icon(Icons.edit_outlined), label: const Text('Edit details')),
              if (u.student != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                    onPressed: () => _moveSection(u),
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: Text(u.student!.sectionId == null ? 'Add to a section' : 'Move to another section')),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                  onPressed: () => _resetPassword(u),
                  icon: const Icon(Icons.lock_reset_rounded),
                  label: const Text('Reset password')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _toggleActive(u),
                icon: Icon(u.isActive ? Icons.block_rounded : Icons.check_circle_outline_rounded),
                label: Text(u.isActive ? 'Deactivate account' : 'Activate account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================ Import ==

class ImportStudentsScreen extends ConsumerStatefulWidget {
  const ImportStudentsScreen({super.key});

  @override
  ConsumerState<ImportStudentsScreen> createState() => _ImportStudentsScreenState();
}

class _ImportStudentsScreenState extends ConsumerState<ImportStudentsScreen> {
  final _csv = TextEditingController(text: 'full_name,email,roll_number,enrollment_number,phone\n');
  final _year = TextEditingController(text: '${DateTime.now().year}');
  String? _deptId, _courseId, _sectionId, _error;
  bool _busy = false;
  ImportResult? _result;

  @override
  void dispose() {
    _csv.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final year = int.tryParse(_year.text);
    if (_deptId == null || _courseId == null || year == null) {
      setState(() => _error = 'Choose department and course, and enter the admission year.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ref.read(managementRepositoryProvider).importStudents({
        'csv_text': _csv.text,
        'department_id': _deptId,
        'course_id': _courseId,
        'admission_year': year,
        'section_id': _sectionId,
      });
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    if (r != null && r.errors.isEmpty) return _created(r);
    final depts = ref.watch(departmentsProvider).whenData((l) => l.where((d) => d.isActive).toList());
    final courses = _deptId == null
        ? const AsyncValue<List<Course>>.data([])
        : ref.watch(coursesProvider(_deptId)).whenData((l) => l.where((c) => c.isActive).toList());
    final sections = _courseId == null
        ? const AsyncValue<List<SectionItem>>.data([])
        : ref.watch(allSectionsForCourseProvider(_courseId!));
    return Scaffold(
      appBar: AppBar(title: const Text('Import students')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const MessageBanner(
            kind: MessageKind.info,
            message: 'Paste CSV text (e.g. copied from Excel/Google Sheets saved as CSV). '
                'First line: full_name,email,roll_number — enrollment_number and phone are optional. '
                'If any row has a problem, nothing is imported.',
          ),
          const SizedBox(height: 16),
          AsyncDropdown<Department>(
            label: 'Department', value: _deptId, items: depts, idOf: (d) => d.id, labelOf: (d) => d.name,
            onChanged: (v) => setState(() {
              _deptId = v;
              _courseId = null;
              _sectionId = null;
            }),
          ),
          const SizedBox(height: 12),
          AsyncDropdown<Course>(
            label: 'Course', value: _courseId, items: courses, idOf: (c) => c.id, labelOf: (c) => c.name,
            onChanged: (v) => setState(() {
              _courseId = v;
              _sectionId = null;
            }),
          ),
          const SizedBox(height: 12),
          AsyncDropdown<SectionItem>(
            label: 'Section (optional)', value: _sectionId, items: sections, idOf: (s) => s.id,
            labelOf: (s) => s.label, onChanged: (v) => setState(() => _sectionId = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _year,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Admission year'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _csv,
            minLines: 8,
            maxLines: 16,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(labelText: 'CSV', alignLabelWithHint: true),
          ),
          const SizedBox(height: 16),
          if (_error != null) ...[MessageBanner(message: _error!), const SizedBox(height: 12)],
          if (r != null && r.errors.isNotEmpty) ...[
            MessageBanner(message: 'Nothing was imported. Fix these rows and try again:\n'
                '${r.errors.map((e) => 'Row ${e.$1}: ${e.$2}').join('\n')}'),
            const SizedBox(height: 12),
          ],
          FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Importing…' : 'Import')),
        ],
      ),
    );
  }

  Widget _created(ImportResult r) {
    final text = [
      'name,email,roll_number,temporary_password',
      for (final s in r.created) '${s.fullName},${s.email},${s.rollNumber},${s.temporaryPassword}',
    ].join('\n');
    return Scaffold(
      appBar: AppBar(title: Text('${r.created.length} students imported')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const MessageBanner(
            kind: MessageKind.info,
            message: 'Temporary passwords are shown only now. Copy the list and give each student '
                'their password privately. They must change it at first sign-in.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              showSnack(context, 'Copied ${r.created.length} rows as CSV');
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy all as CSV'),
          ),
          const SizedBox(height: 12),
          for (final s in r.created)
            Card(
              child: ListTile(
                title: Text('${s.fullName} · ${s.rollNumber}'),
                subtitle: Text(s.email),
                trailing: SelectableText(s.temporaryPassword,
                    style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
        ],
      ),
    );
  }
}

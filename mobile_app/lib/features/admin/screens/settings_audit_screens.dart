import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/management_ui.dart';
import '../../../core/widgets/state_views.dart';
import '../../../models/management.dart';
import '../data/management_repository.dart';

final _settingsProvider =
    FutureProvider.autoDispose<Json>((ref) => ref.watch(managementRepositoryProvider).settings());

class _Spec {
  const _Spec(this.key, this.label, this.help, {this.isBool = false, this.isDouble = false, this.unit = ''});
  final String key, label, help, unit;
  final bool isBool, isDouble;
}

const _groups = <(String, List<_Spec>)>[
  ('Attendance', [
    _Spec('min_attendance_percent', 'Minimum attendance', 'Students below this are warned and listed as defaulters (1–100).', unit: '%'),
    _Spec('count_excused', 'Remove excused classes', 'Excused absences are left out of both present and conducted.', isBool: true),
    _Spec('default_session_minutes', 'Default session length', 'How long students can mark attendance (1–180).', unit: 'min'),
  ]),
  ('QR codes (Phase 5)', [
    _Spec('qr_rotation_seconds', 'QR refresh interval', 'A new code every N seconds (5–120). Shorter = harder to forward.', unit: 's'),
    _Spec('qr_grace_windows', 'Accepted old codes', 'How many previous codes still work, for slow networks (0–3).'),
    _Spec('attempt_ttl_seconds', 'Time to finish face check', 'After scanning, seconds allowed to finish (30–600).', unit: 's'),
    _Spec('geofence_enabled', 'Classroom location check', 'Also require the phone to be near the classroom. GPS can be spoofed; it raises the bar only.', isBool: true),
  ]),
  ('Face verification (Phase 6)', [
    _Spec('face_required_default', 'Face check required by default', 'Faculty can still switch it off per session.', isBool: true),
    _Spec('face_max_retries', 'Face attempts before review', 'After this many failures the record goes to the faculty for review (1–10).'),
    _Spec('face_similarity_threshold', 'Match threshold', 'Set after testing the chosen model in Phase 6 (0–1). Leave empty until then.', isDouble: true),
    _Spec('faculty_can_approve_face', 'Faculty may approve enrollments', 'Otherwise only admins approve face enrollments.', isBool: true),
  ]),
];

class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  Json? _values;
  final Map<String, TextEditingController> _text = {};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Json values) {
    _values = Map.of(values);
    for (final g in _groups) {
      for (final s in g.$2.where((s) => !s.isBool)) {
        final v = values[s.key];
        (_text[s.key] ??= TextEditingController()).text = v == null ? '' : '$v';
      }
    }
  }

  Future<void> _save() async {
    final out = <String, dynamic>{};
    for (final g in _groups) {
      for (final s in g.$2) {
        if (s.isBool) {
          out[s.key] = _values![s.key];
          continue;
        }
        final t = _text[s.key]!.text.trim();
        if (t.isEmpty && s.isDouble) {
          out[s.key] = null;
          continue;
        }
        final n = s.isDouble ? double.tryParse(t) : int.tryParse(t);
        if (n == null) {
          setState(() => _error = '${s.label}: enter a ${s.isDouble ? 'number' : 'whole number'}.');
          return;
        }
        out[s.key] = n;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref.read(managementRepositoryProvider).saveSettings(out);
      if (!mounted) return;
      setState(() => _load(saved));
      showSnack(context, 'Settings saved');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_settingsProvider);
    if (_values == null && async.hasValue) _load(async.value!);
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance rules & settings')),
      body: RequiresServer(
        child: _values == null
            ? async.when(
                data: (_) => const SizedBox.shrink(),
                loading: () => const LoadingView(),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: ErrorView(error: e, onRetry: () => ref.invalidate(_settingsProvider)),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final g in _groups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                      child: Text(g.$1, style: Theme.of(context).textTheme.titleMedium),
                    ),
                    Card(
                      child: Column(children: [
                        for (final s in g.$2)
                          s.isBool
                              ? SwitchListTile(
                                  title: Text(s.label),
                                  subtitle: Text(s.help),
                                  value: _values![s.key] == true,
                                  onChanged: _busy ? null : (v) => setState(() => _values![s.key] = v),
                                )
                              : Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                  child: TextField(
                                    controller: _text[s.key],
                                    enabled: !_busy,
                                    keyboardType: TextInputType.numberWithOptions(decimal: s.isDouble),
                                    inputFormatters: s.isDouble
                                        ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
                                        : [FilteringTextInputFormatter.digitsOnly],
                                    decoration: InputDecoration(
                                      labelText: s.label,
                                      helperText: s.help,
                                      helperMaxLines: 3,
                                      suffixText: s.unit.isEmpty ? null : s.unit,
                                    ),
                                  ),
                                ),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_error != null) ...[MessageBanner(message: _error!), const SizedBox(height: 12)],
                  FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save settings')),
                  const SizedBox(height: 8),
                  const Text('Every change is recorded in the audit log.', textAlign: TextAlign.center),
                ],
              ),
      ),
    );
  }
}

// ================================================================ Audit ==

class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});

  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  static const _filters = {
    null: 'All',
    'auth': 'Sign-ins',
    'user': 'Users',
    'settings': 'Settings',
    'assignment': 'Assignments',
    'enrollment': 'Enrollments',
  };
  String? _action;
  final List<AuditEntry> _items = [];
  int _page = 0;
  bool _hasMore = true, _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _items.clear();
      _page = 0;
      _hasMore = true;
      _error = null;
    });
    await _more();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final p = await ref.read(managementRepositoryProvider).auditLogs(action: _action, page: _page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.items);
        _page = p.page;
        _hasMore = p.hasMore;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _describe(AuditEntry e) {
    final parts = <String>[];
    if (e.newValues != null && e.newValues!.isNotEmpty) {
      parts.add(e.newValues!.entries.map((x) => '${x.key}: ${x.value}').join(', '));
    }
    if (e.oldValues != null && e.oldValues!.isNotEmpty) {
      parts.add('was ${e.oldValues!.entries.map((x) => '${x.key}: ${x.value}').join(', ')}');
    }
    return parts.join(' — ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audit log')),
      body: RequiresServer(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                for (final f in _filters.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.value),
                      selected: _action == f.key,
                      onSelected: (_) {
                        _action = f.key;
                        _reload();
                      },
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _more();
                  return false;
                },
                child: RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final e in _items)
                        Card(
                          child: ListTile(
                            title: Text(e.action),
                            subtitle: Text([
                              '${formatDay(e.createdAt)} ${formatTime(e.createdAt)} · ${e.actorName ?? 'System'}',
                              if (_describe(e).isNotEmpty) _describe(e),
                            ].join('\n')),
                            isThreeLine: _describe(e).isNotEmpty,
                          ),
                        ),
                      if (_loading) const LoadingView(),
                      if (_error != null) ErrorView(error: _error!, onRetry: _items.isEmpty ? _reload : _more),
                      if (!_loading && _error == null && _items.isEmpty)
                        const EmptyState(icon: Icons.policy_outlined, title: 'No entries', message: 'Nothing recorded for this filter yet.'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

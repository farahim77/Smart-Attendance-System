import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../network/api_exception.dart';
import 'state_views.dart';

/// Wraps management screens. In demo mode it adds a reminder that changes
/// are sample data and are lost when the app closes.
class RequiresServer extends StatelessWidget {
  const RequiresServer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.useMockApi) return child;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: MessageBanner(
            kind: MessageKind.info,
            message: 'Demo mode: sample data only. Changes are kept until you close the app.',
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

String errorText(Object e) =>
    e is ApiException ? e.message : 'Something went wrong. Please try again.';

void showSnack(BuildContext context, String message, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? scheme.error : null,
  ));
}

/// Runs [action]; shows the server's message on failure. Returns success.
Future<bool> runGuarded(BuildContext context, Future<void> Function() action,
    {String? success}) async {
  try {
    await action();
    if (context.mounted && success != null) showSnack(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return false;
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: scheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Shows a temporary password exactly once, with a copy button.
Future<void> showTemporaryPassword(BuildContext context,
    {required String name, required String email, required String password}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      title: const Text('Temporary password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Give this to $name ($email). They must choose their own password '
              'at first sign-in.'),
          const SizedBox(height: 16),
          SelectableText(password,
              style: Theme.of(c).textTheme.headlineSmall?.copyWith(letterSpacing: 2)),
          const SizedBox(height: 12),
          const MessageBanner(
            kind: MessageKind.info,
            message: 'It is shown only now. If it is lost, reset the password again.',
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: password));
            showSnack(c, 'Copied');
          },
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Copy'),
        ),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
      ],
    ),
  );
}

/// One text field in [showFieldsDialog].
class DialogField {
  const DialogField(this.key, this.label,
      {this.initial = '', this.number = false, this.required = true, this.hint, this.upper = false});
  final String key, label, initial;
  final bool number, required, upper;
  final String? hint;
}

/// Simple form dialog. [onSubmit] receives the trimmed values; if it throws,
/// the server's message is shown inside the dialog and it stays open.
Future<bool> showFieldsDialog(
  BuildContext context, {
  required String title,
  required List<DialogField> fields,
  required Future<void> Function(Map<String, String> values) onSubmit,
  String submitLabel = 'Save',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _FieldsDialog(title, fields, onSubmit, submitLabel),
  );
  return result ?? false;
}

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog(this.title, this.fields, this.onSubmit, this.submitLabel);
  final String title, submitLabel;
  final List<DialogField> fields;
  final Future<void> Function(Map<String, String>) onSubmit;

  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.fields) f.key: TextEditingController(text: f.initial)
  };
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit({for (final e in _c.entries) e.key: e.value.text.trim()});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in widget.fields) ...[
                TextFormField(
                  controller: _c[f.key],
                  enabled: !_busy,
                  keyboardType: f.number ? TextInputType.number : TextInputType.text,
                  textCapitalization:
                      f.upper ? TextCapitalization.characters : TextCapitalization.sentences,
                  inputFormatters: f.number ? [FilteringTextInputFormatter.digitsOnly] : null,
                  decoration: InputDecoration(labelText: f.label, hintText: f.hint),
                  validator: (v) =>
                      f.required && (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) MessageBanner(message: _error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Saving…' : widget.submitLabel)),
      ],
    );
  }
}

/// Renders an AsyncValue list with loading / error / empty states.
class AsyncListView<T> extends StatelessWidget {
  const AsyncListView({
    super.key,
    required this.value,
    required this.itemBuilder,
    required this.onRetry,
    required this.emptyTitle,
    required this.emptyMessage,
    this.emptyIcon = Icons.inbox_outlined,
    this.header,
  });

  final AsyncValue<List<T>> value;
  final Widget Function(BuildContext, T) itemBuilder;
  final VoidCallback onRetry;
  final String emptyTitle, emptyMessage;
  final IconData emptyIcon;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => const LoadingView(),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: ErrorView(error: e, onRetry: onRetry),
      ),
      data: (items) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (header != null) header!,
          if (items.isEmpty)
            EmptyState(icon: emptyIcon, title: emptyTitle, message: emptyMessage)
          else
            for (final item in items) ...[itemBuilder(context, item), const SizedBox(height: 8)],
        ],
      ),
    );
  }
}

/// Dropdown that loads its options from a future.
class AsyncDropdown<T> extends StatelessWidget {
  const AsyncDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.idOf,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String? value;
  final AsyncValue<List<T>> items;
  final String Function(T) labelOf;
  final String Function(T) idOf;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final list = items.asData?.value ?? <T>[];
    final hasValue = value != null && list.any((i) => idOf(i) == value);
    return DropdownButtonFormField<String>(
      initialValue: hasValue ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        helperText: items.isLoading
            ? 'Loading…'
            : items.hasError
                ? errorText(items.error!)
                : null,
      ),
      items: [
        for (final i in list)
          DropdownMenuItem(value: idOf(i), child: Text(labelOf(i), overflow: TextOverflow.ellipsis)),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }
}

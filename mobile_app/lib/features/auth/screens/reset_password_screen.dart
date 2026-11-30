import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';

/// Second step of "forgot password": enter the 8-character emailed code.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.email});
  final String email;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).post('/auth/reset-password', auth: false, data: {
        'email': widget.email,
        'code': _code.text.trim().toUpperCase(),
        'new_password': _pw.text,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password changed. Sign in with your new password.')));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter reset code')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('We emailed a code to ${widget.email}. It is valid for 30 minutes.'),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 8,
                    decoration: const InputDecoration(labelText: '8-character code'),
                    validator: (v) => (v?.trim().length ?? 0) == 8 ? null : 'Enter the 8-character code',
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _pw,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'New password', helperText: 'At least 8 characters, with a letter and a number'),
                    validator: validateNewPassword,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirm,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Confirm new password'),
                    validator: (v) => v != _pw.text ? 'Passwords do not match' : null,
                  ),
                  const SizedBox(height: 20),
                  if (_error != null) ...[MessageBanner(message: _error!), const SizedBox(height: 12)],
                  FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Saving…' : 'Set new password')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

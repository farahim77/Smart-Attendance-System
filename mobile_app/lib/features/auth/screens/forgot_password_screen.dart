import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import 'reset_password_screen.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  String? _result;
  MessageKind _resultKind = MessageKind.info;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _result = null;
    });
    try {
      final message = await ref
          .read(authRepositoryProvider)
          .requestPasswordReset(_email.text);
      _show(message, MessageKind.success);
    } on ApiException catch (e) {
      if (e.code == 'email_not_configured') {
        _show(
          "Password reset by email isn't set up at your college yet. "
          'Please ask your administrator to reset your password.',
          MessageKind.info,
        );
      } else {
        _show(e.message, MessageKind.error);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(String message, MessageKind kind) {
    if (!mounted) return;
    setState(() {
      _result = message;
      _resultKind = kind;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Forgot your password?',
                        style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      'Enter your college email. If email delivery is set up, '
                      "we'll send you a link to choose a new password.",
                      style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      enabled: !_loading,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'College email',
                        prefixIcon: Icon(Icons.mail_outline_rounded),
                      ),
                      validator: validateEmail,
                    ),
                    const SizedBox(height: 16),
                    if (_result != null) ...[
                      MessageBanner(message: _result!, kind: _resultKind),
                      const SizedBox(height: 16),
                    ],
                    if (_resultKind == MessageKind.success && _result != null) ...[
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => ResetPasswordScreen(email: _email.text.trim()))),
                        child: const Text('I have a code'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton(
                      onPressed: _loading ? null : _submit,
                      child: Text(_loading ? 'Sending…' : 'Send reset link'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

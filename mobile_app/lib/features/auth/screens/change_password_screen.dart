import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../providers/auth_controller.dart';

/// Used two ways:
/// - **Forced**: accounts created by the admin start with a temporary
///   password; the router sends the user here until it is changed.
/// - **Voluntary**: opened from the Profile screen.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool forced}) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .changePassword(_current.text, _next.text);
      messenger.showSnackBar(
          const SnackBar(content: Text('Password changed successfully.')));
      if (!mounted) return;
      final state = ref.read(authControllerProvider);
      if (forced && state is AuthSignedIn) {
        context.go(state.user.role.homePath);
      } else {
        context.pop();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = watchCurrentUser(ref);
    final forced = user?.mustChangePassword ?? false;

    return PopScope(
      canPop: !forced,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Change password'),
          automaticallyImplyLeading: !forced,
          actions: [
            if (forced)
              TextButton(
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).logout(),
                child: const Text('Sign out'),
              ),
          ],
        ),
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
                      if (forced) ...[
                        const MessageBanner(
                          kind: MessageKind.info,
                          message: 'Your account was created with a temporary '
                              'password. Please choose your own password to continue.',
                        ),
                        const SizedBox(height: 20),
                      ],
                      TextFormField(
                        controller: _current,
                        obscureText: true,
                        enabled: !_loading,
                        decoration: InputDecoration(
                          labelText:
                              forced ? 'Temporary password' : 'Current password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Enter your current password'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _next,
                        obscureText: true,
                        enabled: !_loading,
                        decoration: const InputDecoration(
                          labelText: 'New password',
                          helperText:
                              'At least 8 characters, with a letter and a number',
                          prefixIcon: Icon(Icons.password_rounded),
                        ),
                        validator: (v) {
                          final basic = validateNewPassword(v);
                          if (basic != null) return basic;
                          if (v == _current.text) {
                            return 'Choose a password different from the current one';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _confirm,
                        obscureText: true,
                        enabled: !_loading,
                        onFieldSubmitted: (_) => _submit(forced: forced),
                        decoration: const InputDecoration(
                          labelText: 'Confirm new password',
                          prefixIcon: Icon(Icons.password_rounded),
                        ),
                        validator: (v) =>
                            v != _next.text ? 'Passwords do not match' : null,
                      ),
                      const SizedBox(height: 20),
                      if (_error != null) ...[
                        MessageBanner(message: _error!),
                        const SizedBox(height: 16),
                      ],
                      FilledButton(
                        onPressed:
                            _loading ? null : () => _submit(forced: forced),
                        child: Text(_loading ? 'Saving…' : 'Save new password'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import '../shell/main_shell.dart';

/// Shown when someone tries to sign in with an email that was invited
/// from a Care Team but hasn't set a password yet. They have to finish
/// this step before they can access the dashboard.
class AcceptInviteScreen extends StatefulWidget {
  final String email;
  final String name;
  const AcceptInviteScreen({super.key, required this.email, required this.name});

  @override
  State<AcceptInviteScreen> createState() => _AcceptInviteScreenState();
}

class _AcceptInviteScreenState extends State<AcceptInviteScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_submitting &&
      _passwordController.text.isNotEmpty &&
      _passwordController.text == _confirmController.text;

  Future<void> _accept() async {
    if (_passwordController.text != _confirmController.text) {
      setState(() => _error = 'Passwords don\'t match');
      return;
    }
    if (_passwordController.text.length < 6) {
      setState(() => _error = 'Use at least 6 characters');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final outcome = await context.read<AccountsState>().acceptInvite(
          email: widget.email,
          name: widget.name,
          password: _passwordController.text,
        );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (!outcome.success) {
      setState(() => _error = outcome.error ?? 'Could not finish accepting the invite.');
      return;
    }

    context.read<AuthState>().loginAs(
          name: widget.name,
          email: widget.email,
          uid: outcome.uid,
          familyId: outcome.familyId,
        );

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShell()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      appBar: AppBar(title: const Text('Accept invite')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFE9EAFC),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'You\'ve been invited as a Guardian for ${widget.name}\'s account '
                    '(${widget.email}). Set a password to finish joining.',
                    style: const TextStyle(color: AppColors.primary, height: 1.4, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          AppTextField(
            controller: _passwordController,
            label: 'New password',
            isPassword: true,
            prefixIcon: Icons.lock_outline,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            enabled: !_submitting,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _confirmController,
            label: 'Confirm password',
            isPassword: true,
            prefixIcon: Icons.lock_outline,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            enabled: !_submitting,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_canSubmit) _accept();
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            InlineNotice(message: _error!),
          ],
          const SizedBox(height: 24),
          AppPrimaryButton(
            label: 'Set password & continue',
            loading: _submitting,
            onPressed: _canSubmit ? _accept : null,
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_widgets.dart';

/// Real password reset now: sends a Firebase-hosted reset email instead
/// of the old two-step flow that let anyone type a new password inline
/// after just entering an email (that never verified anything — README
/// flagged it as a "before this handles real people's data" item).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  bool _submitting = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _sendReset() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final outcome = await context.read<AccountsState>().sendPasswordReset(_emailController.text.trim());
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (outcome.success) {
        _sent = true;
      } else {
        _error = outcome.error ?? 'Could not send the reset email.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      appBar: AppBar(title: const Text('Reset password')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_sent) ...[
            const Text(
              'Enter the email on your Guardian account and we\'ll send a link to reset your password.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _emailController,
              label: 'Email',
              hint: 'Enter your email address',
              prefixIcon: Icons.mail_outline,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              enabled: !_submitting,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (!_submitting && _emailController.text.trim().isNotEmpty) _sendReset();
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              InlineNotice(message: _error!),
            ],
            const SizedBox(height: 20),
            AppPrimaryButton(
              label: 'Send reset link',
              loading: _submitting,
              onPressed: (_submitting || _emailController.text.trim().isEmpty) ? null : _sendReset,
            ),
          ] else ...[
            const Icon(Icons.mark_email_read_outlined, color: AppColors.primary, size: 40),
            const SizedBox(height: 16),
            Text(
              'Check ${_emailController.text.trim()} for a link to reset your password.',
              style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 20),
            AppPrimaryButton(
              label: 'Back to sign in',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ],
      ),
    );
  }
}

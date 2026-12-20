import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import '../shell/main_shell.dart';
import 'accept_invite_screen.dart';
import 'forgot_password_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../legal/terms_screen.dart';
import 'signup_screen.dart';

/// Sign-in screen. There's only one role in this app — Guardian — so
/// the old Parent / Caregiver / Super Admin selector has been removed.
/// Anyone who signs in is a Guardian.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_submitting &&
      _emailController.text.trim().isNotEmpty &&
      _passwordController.text.isNotEmpty;

  // Same Firebase call path as Sign Up: AccountsState -> AuthRepository ->
  // FirebaseAuth.instance, wrapped in the same try/loading/error shape.
  Future<void> _signIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final outcome = await context.read<AccountsState>().signIn(email: email, password: password);
    if (!mounted) return;
    setState(() => _submitting = false);

    if (outcome.pendingInvite) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AcceptInviteScreen(email: email, name: outcome.inviteName ?? ''),
        ),
      );
      return;
    }

    if (!outcome.success) {
      setState(() => _error = outcome.error ?? 'Sign-in failed. Please try again.');
      return;
    }

    context.read<AuthState>().loginAs(
          name: outcome.name ?? email,
          email: email,
          phone: outcome.phone ?? '',
          uid: outcome.uid,
          familyId: outcome.familyId,
        );

    if (!mounted) return;
    // Same destination as Sign Up. If this account hasn't paired a watch
    // yet, the Dashboard shows the pairing flow inline — no separate
    // "have they paired?" branch needed here, and none of that logic can
    // strand a returning user on the wrong screen.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.wifi_tethering_rounded, color: Colors.white, size: 34),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'CalmWatch',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 26),
          ),
          const SizedBox(height: 4),
          const Text(
            'Companion for guardians',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 28),
          // Single-role badge — replaces the old Parent / Caregiver /
          // Super Admin selector. Everyone signing in is a Guardian.
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE9EAFC),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_outlined, size: 16, color: AppColors.primary),
                  SizedBox(width: 6),
                  Text(
                    'Signing in as Guardian',
                    style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          AppTextField(
            controller: _emailController,
            label: 'Email',
            hint: 'Enter your email address',
            prefixIcon: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            enabled: !_submitting,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _passwordController,
            label: 'Password',
            hint: 'Enter your email address',
            isPassword: true,
            prefixIcon: Icons.lock_outline,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            enabled: !_submitting,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_canSubmit) _signIn();
            },
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _submitting
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                      ),
              child: const Text('Forgot password?'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            InlineNotice(message: _error!),
          ],
          const SizedBox(height: 16),
          AppPrimaryButton(
            label: 'Sign in',
            loading: _submitting,
            onPressed: _canSubmit ? _signIn : null,
          ),
          const SizedBox(height: 16),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Don\'t have an account?',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SignUpScreen()),
                  ),
                  child: const Text('Sign up'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: RichText(
              textAlign: TextAlign.center,
              text: TextSpan(
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                children: [
                  const TextSpan(text: 'By signing in you agree to our '),
                  TextSpan(
                    text: 'Terms of Service',
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const TermsScreen()),
                          ),
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy',
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

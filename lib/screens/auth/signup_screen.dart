import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import '../onboarding/child_profile_setup_screen.dart';
import '../shell/main_shell.dart';

/// First-time account creation. Only Guardians can sign up here — once
/// they're in, they invite the rest of the care team (co-parents,
/// teacher, therapist, etc.) from Profile > Care Team instead of those
/// people creating their own accounts from scratch.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _submitting = false;
  bool _profileSetupComplete = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _error;

  Future<void> _continueToChildProfile() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty || _confirmController.text.isEmpty) {
      setState(() => _error = 'Complete your name, email, and both password fields to continue.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Your password must be at least 6 characters.');
      return;
    }
    if (password != _confirmController.text) {
      setState(() => _error = 'Passwords don\'t match.');
      return;
    }

    setState(() => _error = null);
    final setupComplete = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ChildProfileSetupScreen()),
    );
    if (!mounted) return;
    if (setupComplete == true) {
      setState(() => _profileSetupComplete = true);
    }
  }

  Future<void> _signUp() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();

    if (!_profileSetupComplete) {
      await _continueToChildProfile();
      return;
    }
    if (name.isEmpty || email.isEmpty || _passwordController.text.isEmpty) {
      setState(() => _error = 'Complete your guardian account details first.');
      return;
    }
    if (_passwordController.text.length < 6) {
      setState(() => _error = 'Your password must be at least 6 characters.');
      return;
    }
    if (_passwordController.text != _confirmController.text) {
      setState(() => _error = 'Passwords don\'t match.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final profile = context.read<ProfileState>().child;
    final childProfile = {
      'name': profile.name,
      'age': profile.age,
      'dob': profile.dob,
      'diagnosis': profile.diagnosis,
      'school': profile.school,
      'grade': profile.grade,
      'homeroom': profile.homeroom,
      'therapist': profile.therapist,
      'careNotes': profile.careNotes,
      'knownTriggers': List<String>.from(profile.knownTriggers),
    };

    final outcome = await context.read<AccountsState>().signUp(
          name: name,
          email: email,
          password: _passwordController.text,
          childProfile: childProfile,
          knownTriggers: List<String>.from(profile.knownTriggers),
        );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (!outcome.success) {
      setState(() => _error = outcome.error ?? 'Could not create your account.');
      return;
    }

    context.read<AuthState>().loginAs(
          name: name,
          email: email,
          uid: outcome.uid,
          familyId: outcome.familyId,
        );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainShell()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      appBar: AppBar(title: const Text('Create your account')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'You\'ll be the first Guardian on this account. Once you\'re '
            'set up, you can invite co-parents, teachers, or therapists '
            'from Profile > Care Team.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 20),
          AppTextField(
            controller: _nameController,
            label: 'Guardian name',
            hint: 'Enter your name',
            prefixIcon: Icons.person_outline,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            enabled: !_submitting,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _emailController,
            label: 'Email',
            hint: 'sarah.chen@email.com',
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
              if (!_submitting) _continueToChildProfile();
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            InlineNotice(message: _error!),
          ],
          const SizedBox(height: 24),
          AppPrimaryButton(
            label: _profileSetupComplete ? 'Create account' : 'Continue to child profile',
            loading: _submitting,
            onPressed: _submitting
                ? null
                : _profileSetupComplete
                    ? _signUp
                    : _continueToChildProfile,
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).popUntil((route) => route.isFirst),
              child: const Text('Already have an account? Sign in'),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/scope.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/photo_view.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      body: _HeroBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Reveal(
                  child: Column(
                    children: [
                      const VelvetBrand(iconSize: 56, fontSize: 30),
                      const SizedBox(height: 44),
                      Text(
                        'Tonight stays between us.',
                        textAlign: TextAlign.center,
                        style: theme.headlineMedium?.copyWith(fontSize: 34),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Meet people who want the same thing you do. '
                        'No promises, no pretending.',
                        textAlign: TextAlign.center,
                        style: theme.bodyLarge?.copyWith(
                          color: SagittarixColors.muted,
                        ),
                      ),
                      const SizedBox(height: 40),
                      SizedBox(
                        width: double.infinity,
                        child: NeonPulse(
                          intensity: .6,
                          child: context.readRepo.usesAccounts
                              ? FilledButton(
                                  onPressed: () => showDialog<void>(
                                    context: context,
                                    builder: (_) => const _SignInDialog(),
                                  ),
                                  child: const Text('Sign in'),
                                )
                              : FilledButton(
                                  onPressed: context.readRepo.signIn,
                                  child: const Text('Enter the demo'),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const RegisterScreen(),
                            ),
                          ),
                          child: const Text('Create your profile'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'For adults only (18+). Everyone in this demo is '
                        'fictional.',
                        textAlign: TextAlign.center,
                        style: theme.bodySmall,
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

class _HeroBackdrop extends StatelessWidget {
  const _HeroBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SagittarixBackdrop(
    overContent: true,
    child: Stack(
      fit: StackFit.expand,
      children: [
        const Opacity(
          opacity: .55,
          child: PhotoView(photo: VelvetPhoto.asset('assets/art/hero.jpg')),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 1,
              colors: [Color(0xCC0B0A12), Color(0x330B0A12)],
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// E-mail and password, only with a real backend.
class _SignInDialog extends StatefulWidget {
  const _SignInDialog();

  @override
  State<_SignInDialog> createState() => _SignInDialogState();
}

class _SignInDialogState extends State<_SignInDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await context.readRepo.signInWith(_email.text, _password.text);
      navigator.pop();
    } on ArgumentError catch (e) {
      setState(() => _error = '${e.message}');
    } catch (_) {
      setState(() => _error = 'Can\'t reach the server.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sign in'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'E-mail'),
        ),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(labelText: 'Password', errorText: _error),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: const Text('Come in'),
      ),
    ],
  );
}

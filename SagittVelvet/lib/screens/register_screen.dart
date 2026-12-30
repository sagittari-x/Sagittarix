import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/scope.dart';
import '../models/models.dart';

/// A new account: who you are, what you want, and the house rules. The age
/// comes from the birth date; under 18 never gets in.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nick = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  DateTime? _birth;
  Gender _gender = Gender.woman;
  SexualOrientation _orientation = SexualOrientation.bisexual;
  String _city = velvetCities.keys.first;
  final Set<ConnectionType> _looking = {};
  KinkRole? _role;
  bool _rules = false;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _nick.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 99),
      lastDate: now,
      helpText: 'Your date of birth',
    );
    if (picked != null) setState(() => _birth = picked);
  }

  Future<void> _create() async {
    final birth = _birth;
    if (birth == null) {
      setState(() => _error = 'Your date of birth, please.');
      return;
    }
    final registration = Registration(
      nick: _nick.text,
      birthDate: birth,
      gender: _gender,
      orientation: _orientation,
      city: _city,
      lookingFor: {..._looking},
      role: _role,
      acceptedRules: _rules,
      email: _email.text,
      password: _password.text,
    );
    final problem = registration.problem(DateTime.now());
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await context.readRepo.register(registration);
      navigator.pop();
    } on ArgumentError catch (error) {
      setState(() => _error = '${error.message}');
    } on Exception {
      setState(() => _error = "Can't reach the server.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final birth = _birth;
    return Scaffold(
      appBar: AppBar(title: const Text('Create your profile')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (context.readRepo.usesAccounts) ...[
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'E-mail'),
                  ),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: const InputDecoration(
                      labelText: 'Password (at least 8 characters)',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _nick,
                  maxLength: 24,
                  decoration: const InputDecoration(
                    labelText: 'Nickname (never your real name)',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickBirth,
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(
                    birth == null
                        ? 'Date of birth'
                        : 'Born ${birth.day}.${birth.month}.${birth.year} · '
                              '${ageOn(birth, DateTime.now())} years',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<Gender>(
                  initialValue: _gender,
                  decoration: const InputDecoration(labelText: 'Gender'),
                  items: [
                    for (final g in Gender.values)
                      DropdownMenuItem(value: g, child: Text(g.label)),
                  ],
                  onChanged: (v) => setState(() => _gender = v ?? _gender),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<SexualOrientation>(
                  initialValue: _orientation,
                  decoration: const InputDecoration(labelText: 'Orientation'),
                  items: [
                    for (final o in SexualOrientation.values)
                      DropdownMenuItem(value: o, child: Text(o.label)),
                  ],
                  onChanged: (v) =>
                      setState(() => _orientation = v ?? _orientation),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _city,
                  decoration: const InputDecoration(labelText: 'City'),
                  items: [
                    for (final c in velvetCities.keys)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setState(() => _city = v ?? _city),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<KinkRole?>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'In bed you are'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Rather not say yet'),
                    ),
                    for (final r in KinkRole.values)
                      DropdownMenuItem(value: r, child: Text(r.label)),
                  ],
                  onChanged: (v) => setState(() => _role = v),
                ),
                const SizedBox(height: 18),
                Text('Looking for', style: theme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in ConnectionType.values)
                      FilterChip(
                        label: Text(t.label),
                        selected: _looking.contains(t),
                        onSelected: (on) => setState(
                          () => on ? _looking.add(t) : _looking.remove(t),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                Text('House rules', style: theme.titleSmall),
                const SizedBox(height: 6),
                const Text(
                  '•  Adults only. Anyone who looks or says under 18 gets '
                  'reported and removed.\n'
                  '•  Yes means yes, and it can be taken back at any time.\n'
                  '•  Hard limits are hard. Ask before you push.\n'
                  '•  No pictures of anyone without their yes, and no '
                  'explicit photo without the other person choosing to look.',
                  style: TextStyle(color: SagittarixColors.muted, height: 1.5),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _rules,
                  onChanged: (v) => setState(() => _rules = v ?? false),
                  title: const Text('I am 18 or older and I accept the rules'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFFF8FA0)),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _busy ? null : _create,
                  child: Text(_busy ? 'Creating…' : 'Create my profile'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

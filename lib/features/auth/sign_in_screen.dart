import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/messages.dart';
import '../../core/providers.dart';
import '../app_logo.dart';
import 'secret_field.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _totp = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _noFingerprint = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // asked again on return: the fingerprint is added in Android's settings
    _lifecycle = AppLifecycleListener(onResume: _checkFingerprint);
    _checkFingerprint();
  }

  Future<void> _checkFingerprint() async {
    final available = await ref.read(biometricsProvider).available();
    if (mounted) setState(() => _noFingerprint = !available);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _email.dispose();
    _password.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final password = _password.text;
    final totp = _totp.text.trim();
    _password.clear();
    _totp.clear();
    try {
      await ref.read(sessionProvider.notifier).signIn(_email.text.trim(), password, totp);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = errorSentence(e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Team inbox')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const AppLogo(),
            const SizedBox(height: 16),
            TextField(
              key: const Key('email'),
              controller: _email,
              autocorrect: false,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            SecretField(key: const Key('password'), controller: _password, label: 'Password'),
            SecretField(key: const Key('totp'), controller: _totp, label: 'Authenticator code', digits: true),
            const SizedBox(height: 16),
            if (_noFingerprint)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Add a fingerprint in Android settings, or you’ll be signed out when you leave the app.'),
              ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(onPressed: _busy ? null : _submit, child: const Text('Sign in')),
          ],
        ),
      );
}

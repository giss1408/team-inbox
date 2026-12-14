import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/messages.dart';
import '../../core/providers.dart';
import 'secret_field.dart';

/// First sign-in: the temporary password handed over in person is replaced before anything else.
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final current = _current.text;
    final next = _next.text;
    if (next.length < 12) return setState(() => _error = 'Use at least 12 characters.');
    if (next != _again.text) return setState(() => _error = 'The two new passwords differ.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).changePassword(current, next);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = errorSentence(e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Choose your password')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SecretField(controller: _current, label: 'Temporary password'),
            SecretField(controller: _next, label: 'New password'),
            SecretField(controller: _again, label: 'New password again'),
            const SizedBox(height: 16),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(onPressed: _busy ? null : _submit, child: const Text('Save')),
            TextButton(onPressed: () => ref.read(sessionProvider.notifier).signOut(), child: const Text('Sign out')),
          ],
        ),
      );
}

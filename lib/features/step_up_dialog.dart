import 'package:material_ui/material_ui.dart';

import '../core/messages.dart';
import '../core/providers.dart';
import 'auth/secret_field.dart';

/// Runs [action]; if the server wants a fresh proof, asks password and code and runs it once more. Null if cancelled.
Future<T?> withStepUp<T>(BuildContext context, AuthApi api, Future<T> Function() action) async {
  try {
    return await action();
  } on ApiError catch (e) {
    if (e.code != 'step_up_required') rethrow;
  }
  if (!context.mounted) return null;
  final confirmed = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => _StepUpDialog(api));
  if (confirmed != true) return null;
  return action();
}

class _StepUpDialog extends StatefulWidget {
  const _StepUpDialog(this.api);

  final AuthApi api;

  @override
  State<_StepUpDialog> createState() => _StepUpDialogState();
}

class _StepUpDialogState extends State<_StepUpDialog> {
  final _password = TextEditingController();
  final _totp = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    final password = _password.text;
    final totp = _totp.text.trim();
    _password.clear();
    _totp.clear();
    try {
      await widget.api.stepUp(password, totp);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _error = errorSentence(e.code);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Confirm it is you'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SecretField(key: const Key('step-password'), controller: _password, label: 'Password', autofocus: true),
            SecretField(key: const Key('step-totp'), controller: _totp, label: 'Authenticator code', digits: true),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: _busy ? null : _confirm, child: const Text('Confirm')),
        ],
      );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/messages.dart';
import '../../core/providers.dart';
import '../inbox/inbox_screen.dart' show productName;
import '../settings_screen.dart';
import '../step_up_dialog.dart';

/// Look someone up by phone number; switch the account off if something is wrong. Switching it back on is done elsewhere.
class FindScreen extends ConsumerStatefulWidget {
  const FindScreen({super.key});

  @override
  ConsumerState<FindScreen> createState() => _FindScreenState();
}

class _FindScreenState extends ConsumerState<FindScreen> {
  final _phone = TextEditingController();
  Person? _person;
  String? _searched;
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on ApiError catch (e) {
      if (mounted) setState(() => _message = errorSentence(e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load(String phone) async {
    final person = await ref.read(apiProvider).findByPhone(phone);
    if (mounted) setState(() => _person = person);
  }

  Future<void> _search() => _run(() async {
        final phone = _phone.text.trim();
        if (phone.isEmpty) return;
        setState(() {
          _person = null;
          _searched = phone;
        });
        await _load(phone);
      });

  Future<void> _switchOff(Person person) async {
    final reason = await showDialog<String>(context: context, builder: (_) => const _ReasonDialog());
    if (reason == null || !mounted) return;
    final api = ref.read(apiProvider);
    await _run(() async {
      final done = await withStepUp(context, api, () async {
        await api.disable(person.id, reason);
        return true;
      });
      if (done == true && mounted) await _load(_searched!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final person = _person;
    return Scaffold(
      appBar: AppBar(title: const Text('Find a person'), actions: const [SettingsButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone number'),
            onSubmitted: (_) => _search(),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _search, child: const Text('Search')),
          if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
          if (person != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(person.displayName ?? 'No name', style: Theme.of(context).textTheme.titleMedium),
                    Text('${person.status} · ${person.phoneMasked ?? ''}'),
                    for (final (product, role) in person.memberships) Text('${productName(product)}: $role'),
                    if (person.status != 'disabled')
                      TextButton(onPressed: _busy ? null : () => _switchOff(person), child: const Text('Switch off')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _reason.text.trim();
    return AlertDialog(
      title: const Text('Switch this account off'),
      scrollable: true,
      content: TextField(
        key: const Key('reason'),
        controller: _reason,
        autofocus: true,
        maxLength: 300,
        decoration: const InputDecoration(labelText: 'Why (10 characters or more)'),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: reason.length < 10 ? null : () => Navigator.of(context).pop(reason), child: const Text('Switch off account')),
      ],
    );
  }
}

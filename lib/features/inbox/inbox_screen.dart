import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../settings_screen.dart';
import '../step_up_dialog.dart';
import 'inbox_controller.dart';

const _products = {'scolaris': 'Scolaris', 'eventafrik': 'eventAfrik', 'supermarket': 'Supermarket', 'fidelia': 'Fidelia', 'flariane': 'Flariane'};

const _purposes = {
  'activation': 'Activation',
  'password_reset': 'Password reset',
  'phone_change': 'New number code',
  'phone_change_alert': 'Warn old number',
  'phone_changed_notice': 'Number changed notice',
};

String productName(String key) => _products[key] ?? key;

String _age(Duration d) {
  if (d.inMinutes < 1) return '<1 min';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h';
  return '${d.inDays} d';
}

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _load);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) await ref.read(inboxProvider.notifier).load();
  }

  Future<void> _send(QueueItem item) =>
      ref.read(inboxProvider.notifier).send(item, (action) => withStepUp(context, ref.read(apiProvider), action));

  Future<void> _reject(QueueItem item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject this request?'),
        content: Text('The number of ${item.displayName ?? item.phoneMasked} is released. They must register again.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Reject request')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await ref.read(inboxProvider.notifier).reject(item, (action) => withStepUp(context, ref.read(apiProvider), action));
  }

  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(inboxProvider);
    final rows = inbox.rows;
    final sent = ref.watch(sentLinkProvider);
    final now = ref.watch(clockProvider)().toUtc();
    return Scaffold(
      key: const Key('inbox'),
      appBar: AppBar(
        title: Text(rows == null ? 'Team inbox' : 'Team inbox (${rows.length})'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh'), const SettingsButton()],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(8),
          children: [
            if (sent != null) _SentCard(sent),
            if (inbox.message != null) Padding(padding: const EdgeInsets.all(8), child: Text(inbox.message!)),
            if (rows != null && rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Nothing is waiting.')),
            if (rows != null && rows.length >= 200) const Padding(padding: EdgeInsets.all(8), child: Text('Showing the 200 oldest.')),
            for (final item in rows ?? const <QueueItem>[])
              Card(
                key: Key('row-${item.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${productName(item.product)} · ${_purposes[item.purpose] ?? item.purpose}', style: Theme.of(context).textTheme.titleMedium),
                      Text('${item.displayName ?? 'No name'} · ${item.phoneMasked ?? ''}'),
                      Wrap(
                        spacing: 8,
                        children: [
                          Text(_age(now.difference(item.createdAt))),
                          if (item.status == 'sent') const Text('already sent'),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: inbox.busy.contains(item.id) ? null : () => _send(item),
                            child: const Text('Send on WhatsApp'),
                          ),
                          // the server can only reject an activation
                          if (item.purpose == 'activation')
                            TextButton(onPressed: inbox.busy.contains(item.id) ? null : () => _reject(item), child: const Text('Reject')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SentCard extends ConsumerWidget {
  const _SentCard(this.sent);

  final SentLink sent;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Message for ${sent.who}'),
              if (!sent.opened) const Text('WhatsApp did not open.'),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(onPressed: () => ref.read(inboxProvider.notifier).openAgain(), child: const Text('Open again')),
                  TextButton(onPressed: () => ref.read(sentLinkProvider.notifier).done(), child: const Text('Done')),
                ],
              ),
            ],
          ),
        ),
      );
}

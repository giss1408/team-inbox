import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import 'settings_screen.dart';

/// Product work (schools, events, shops) stays on each product's own web screens.
class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Products'), actions: const [SettingsButton()]),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final link in ref.watch(configProvider).links.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    if (!await ref.read(linkOpenerProvider)(Uri.parse(link.value))) {
                      messenger.showSnackBar(const SnackBar(content: Text('Could not open the page.')));
                    }
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: Text('Open ${link.key}'),
                ),
              ),
          ],
        ),
      );
}

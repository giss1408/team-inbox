import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../app_logo.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  @override
  void initState() {
    super.initState();
    // ask at once, but only when the app is in front: a prompt raised in the background is lost
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final life = WidgetsBinding.instance.lifecycleState;
      if (mounted && (life == null || life == AppLifecycleState.resumed)) ref.read(sessionProvider.notifier).unlock();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLogo(),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => ref.read(sessionProvider.notifier).unlock(), child: const Text('Unlock')),
              TextButton(onPressed: () => ref.read(sessionProvider.notifier).signOut(), child: const Text('Sign out')),
            ],
          ),
        ),
      );
}

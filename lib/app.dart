import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'features/auth/lock_screen.dart';
import 'features/auth/new_password_screen.dart';
import 'features/auth/sign_in_screen.dart';
import 'features/inbox/inbox_screen.dart';

class TeamInboxApp extends ConsumerStatefulWidget {
  const TeamInboxApp({super.key});

  @override
  ConsumerState<TeamInboxApp> createState() => _TeamInboxAppState();
}

class _TeamInboxAppState extends ConsumerState<TeamInboxApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = ref.read(sessionProvider.notifier);
    final now = ref.read(clockProvider)();
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) session.onPaused(now);
    if (state == AppLifecycleState.resumed) session.onResumed(now);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final env = ref.watch(configProvider).envName;
    return MaterialApp(
      // a new navigator per state: locking or signing out leaves no page or dialog behind it
      key: ValueKey(session),
      title: 'Team inbox',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0F5F5C)),
      builder: (context, child) => EnvBanner(envName: env, child: child!),
      home: switch (session) {
        SessionState.signedOut => const SignInScreen(),
        SessionState.mustChangePassword => const NewPasswordScreen(),
        SessionState.locked => const LockScreen(),
        SessionState.open => const InboxScreen(),
      },
    );
  }
}

/// Which server this build talks to, on every screen.
class EnvBanner extends StatelessWidget {
  const EnvBanner({super.key, required this.envName, required this.child});

  final String envName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = envName == 'PRODUCTION' ? const Color(0xFFB3261E) : const Color(0xFF8A5A00);
    return ColoredBox(
      color: color,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(envName, style: const TextStyle(color: Colors.white, fontSize: 12, decoration: TextDecoration.none)),
            ),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
          ],
        ),
      ),
    );
  }
}

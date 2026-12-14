import 'package:material_ui/material_ui.dart';

import 'inbox/inbox_screen.dart';
import 'people/find_screen.dart';
import 'products_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: const [InboxScreen(), FindScreen(), ProductsScreen()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.inbox_outlined), label: 'Inbox'),
            NavigationDestination(icon: Icon(Icons.search), label: 'Find a person'),
            NavigationDestination(icon: Icon(Icons.apps), label: 'Products'),
          ],
        ),
      );
}

import 'package:flutter/material.dart';

import '../features/connect/connect_screen.dart';
import '../features/discover/discover_screen.dart';
import '../features/learn/learn_screen.dart';
import 'theme/vyra_theme.dart';

class VyraApp extends StatelessWidget {
  const VyraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VYRA',
      debugShowCheckedModeBanner: false,
      theme: VyraTheme.light,
      darkTheme: VyraTheme.dark,
      themeMode: ThemeMode.system,
      home: const VyraHome(),
    );
  }
}

class VyraHome extends StatefulWidget {
  const VyraHome({super.key});

  @override
  State<VyraHome> createState() => _VyraHomeState();
}

class _VyraHomeState extends State<VyraHome> {
  int _selectedIndex = 0;

  static const _screens = <Widget>[
    ConnectScreen(),
    LearnScreen(),
    DiscoverScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum_rounded),
            label: 'Connect',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            selectedIcon: Icon(Icons.school_rounded),
            label: 'Learn',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Discover',
          ),
        ],
      ),
    );
  }
}

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
          ),
          Positioned(
            top: -100,
            right: -90,
            child: _GlowOrb(color: colors.primary.withValues(alpha: .13)),
          ),
          Positioned(
            bottom: 100,
            left: -130,
            child: _GlowOrb(color: colors.tertiary.withValues(alpha: .10)),
          ),
          SafeArea(
            bottom: false,
            child: IndexedStack(
              index: _selectedIndex,
              children: _screens,
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              decoration: BoxDecoration(
                color: colors.surface.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark ? .78 : .78,
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: .35),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .07),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: NavigationBar(
                height: 72,
                backgroundColor: Colors.transparent,
                elevation: 0,
                indicatorColor: colors.primary.withValues(alpha: .13),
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
            ),
          ),
        ),
      ),
    );
  }
}

class VyraBrand extends StatelessWidget {
  const VyraBrand({super.key, this.size = 38, this.showWordmark = true});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/brand/vyra_mark.svg',
          width: size,
          height: size,
        ),
        if (showWordmark) ...[
          const SizedBox(width: 10),
          Text(
            'VYRA',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.2,
                ),
          ),
        ],
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 280,
          height: 280,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color, blurRadius: 100, spreadRadius: 35)],
          ),
        ),
      );
}

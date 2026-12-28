import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../features/connect/connect_screen.dart';
import '../features/discover/discover_screen.dart';
import '../features/learn/learn_screen.dart';
import 'theme/vyra_theme.dart';
import 'theme/vyra_theme_controller.dart';

class VyraApp extends StatelessWidget {
  const VyraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: VyraThemeController.mode,
      builder: (context, mode, _) => MaterialApp(
        title: 'VYRA',
        debugShowCheckedModeBanner: false,
        theme: VyraTheme.light,
        darkTheme: VyraTheme.dark,
        themeMode: mode,
        home: const _VyraLaunchScreen(),
      ),
    );
  }
}


class _VyraLaunchScreen extends StatefulWidget {
  const _VyraLaunchScreen();

  @override
  State<_VyraLaunchScreen> createState() => _VyraLaunchScreenState();
}

class _VyraLaunchScreenState extends State<_VyraLaunchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  late final Animation<double> _markOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .62, curve: Curves.easeOut),
  );
  late final Animation<double> _markScale = Tween<double>(
    begin: .72,
    end: 1,
  ).animate(CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .72, curve: Curves.easeOutBack),
  ));
  late final Animation<double> _wordOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.42, 1, curve: Curves.easeOut),
  );
  late final Animation<Offset> _wordSlide = Tween<Offset>(
    begin: const Offset(0, .24),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _controller,
    curve: const Interval(.42, 1, curve: Curves.easeOutCubic),
  ));

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _openApp();
  }

  Future<void> _openApp() async {
    await Future<void>.delayed(const Duration(milliseconds: 2700));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const AuthGate(),
        transitionDuration: const Duration(milliseconds: 420),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF10101A),
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF10101A), Color(0xFF21113A), Color(0xFF10101A)],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: -100,
                right: -90,
                child: _GlowOrb(color: const Color(0x55E52AAB)),
              ),
              Positioned(
                bottom: -120,
                left: -110,
                child: _GlowOrb(color: const Color(0x55366BFF)),
              ),
              SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FadeTransition(
                            opacity: _markOpacity,
                            child: ScaleTransition(
                              scale: _markScale,
                              child: SvgPicture.asset(
                                'assets/brand/vyra_mark.svg',
                                width: 154,
                                height: 154,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          FadeTransition(
                            opacity: _wordOpacity,
                            child: SlideTransition(
                              position: _wordSlide,
                              child: const Text(
                                'VYRA',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 9,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FadeTransition(
                            opacity: _wordOpacity,
                            child: const Text(
                              'Your world. Your people.',
                              style: TextStyle(
                                color: Color(0xFFBDB5CE),
                                fontSize: 13,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return const VyraHome();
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
          Positioned.fill(child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor)),
          Positioned(top: -100, right: -90, child: _GlowOrb(color: colors.primary.withValues(alpha: .13))),
          Positioned(bottom: 100, left: -130, child: _GlowOrb(color: colors.tertiary.withValues(alpha: .10))),
          SafeArea(
            bottom: false,
            child: IndexedStack(index: _selectedIndex, children: _screens),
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
                color: colors.surface.withValues(alpha: .78),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: colors.outlineVariant.withValues(alpha: .35)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .07), blurRadius: 28, offset: const Offset(0, 10))],
              ),
              child: NavigationBar(
                height: 72,
                backgroundColor: Colors.transparent,
                elevation: 0,
                indicatorColor: colors.primary.withValues(alpha: .13),
                selectedIndex: _selectedIndex,
                onDestinationSelected: (index) => setState(() => _selectedIndex = index),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum_rounded), label: 'Connect'),
                  NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school_rounded), label: 'Learn'),
                  NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Discover'),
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
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset('assets/brand/vyra_mark.svg', width: size, height: size),
          if (showWordmark) ...[
            const SizedBox(width: 10),
            Text('VYRA', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 2.2)),
          ],
        ],
      );
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: 280,
          height: 280,
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: color, blurRadius: 100, spreadRadius: 35)]),
        ),
      );
}

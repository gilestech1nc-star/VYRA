import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../features/connect/connect_screen.dart';
import '../features/discover/discover_screen.dart';
import '../features/messaging/inbox_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/auth/auth_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
  late final StreamSubscription<AuthState> _authChanges;

  @override
  void initState() {
    super.initState();
    _authChanges = Supabase.instance.client.auth.onAuthStateChange.listen((event) {
      if (event.session == null && mounted && _selectedIndex >= 3) {
        setState(() => _selectedIndex = 0);
      }
    });
  }

  @override
  void dispose() {
    _authChanges.cancel();
    super.dispose();
  }

  List<Widget> get _screens => [
    ConnectScreen(key: ConnectScreen.navigatorKey),
    const DiscoverScreen(),
    InboxScreen(key: InboxScreen.navigatorKey),
    ProfileScreen(key: ProfileScreen.navigatorKey),
  ];

  int get _screenIndex => switch (_selectedIndex) {
    0 => 0,
    1 => 1,
    3 => 2,
    4 => 3,
    _ => 0,
  };

  Future<bool> _requireAccount() async {
    if (Supabase.instance.client.auth.currentUser != null) return true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const AuthScreen(),
    );
    return Supabase.instance.client.auth.currentUser != null;
  }

  Future<void> _selectDestination(int index) async {
    if (index == 2) {
      if (!await _requireAccount() || !mounted) return;
      setState(() => _selectedIndex = 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ConnectScreen.navigatorKey.currentState?.openComposer();
      });
      return;
    }
    if ((index == 3 || index == 4) && !await _requireAccount()) return;
    if (mounted) {
      setState(() => _selectedIndex = index);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (index == 0) ConnectScreen.navigatorKey.currentState?.refreshFeed();
        if (index == 3) InboxScreen.navigatorKey.currentState?.refreshInbox();
        if (index == 4) ProfileScreen.navigatorKey.currentState?.refresh();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor)),
        Positioned(top: -100, right: -90, child: _GlowOrb(color: colors.primary.withValues(alpha: .13))),
        Positioned(bottom: 100, left: -130, child: _GlowOrb(color: colors.tertiary.withValues(alpha: .10))),
        SafeArea(child: IndexedStack(index: _screenIndex, children: _screens)),
      ]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: .82),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: colors.outlineVariant.withValues(alpha: .35)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .07), blurRadius: 24, offset: const Offset(0, 8))],
              ),
              child: NavigationBar(
                height: 70,
                backgroundColor: Colors.transparent,
                elevation: 0,
                indicatorColor: colors.primary.withValues(alpha: .13),
                selectedIndex: _selectedIndex,
                onDestinationSelected: _selectDestination,
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
                  NavigationDestination(icon: Icon(Icons.play_circle_outline_rounded), selectedIcon: Icon(Icons.play_circle_fill_rounded), label: 'Videos'),
                  NavigationDestination(icon: Icon(Icons.add_circle_outline_rounded, size: 30), selectedIcon: Icon(Icons.add_circle_rounded, size: 30), label: 'Create'),
                  NavigationDestination(icon: Icon(Icons.chat_bubble_outline_rounded), selectedIcon: Icon(Icons.chat_bubble_rounded), label: 'Chats'),
                  NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Profile'),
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

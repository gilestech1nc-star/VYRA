import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/vyra_app.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _creatingAccount = false;
  bool _busy = false;
  bool _obscurePassword = true;
  String? _message;
  bool _isError = false;
  bool _closingAfterAuth = false;
  late final StreamSubscription<AuthState> _authSubscription;

  @override
  void initState() {
    super.initState();
    // Supabase Flutter completes the incoming OAuth deep link and emits the
    // signed-in event. Close this guest-mode sign-in sheet when that happens.
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (state.session == null || !mounted || _closingAfterAuth) return;
        _closingAfterAuth = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        });
      },
    );
  }

  @override
  void dispose() {
    unawaited(_authSubscription.cancel());
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _busy = true; _message = null; });
    try {
      final auth = Supabase.instance.client.auth;
      if (_creatingAccount) {
        final result = await auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'display_name': _name.text.trim()},
        );
        if (result.session == null && mounted) {
          setState(() {
            _message = 'Check your email to confirm your account, then sign in.';
            _isError = false;
          });
        }
      } else {
        await auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
    } on SocketException {
      if (mounted) setState(() {
        _message = 'VYRA cannot reach the sign-in server. Check your internet connection or try another network.';
        _isError = true;
      });
    } on AuthException catch (error) {
      if (mounted) setState(() { _message = error.message; _isError = true; });
    } catch (_) {
      if (mounted) setState(() { _message = 'Something went wrong. Please try again.'; _isError = true; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _socialSignIn(OAuthProvider provider, String label) async {
    setState(() { _busy = true; _message = null; });
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        provider,
        redirectTo: 'com.gilestech.vyra://login-callback/',
      );
    } on SocketException {
      if (mounted) setState(() {
        _message = 'VYRA cannot reach the sign-in provider. Check your connection and try again.';
        _isError = true;
      });
    } on AuthException catch (error) {
      if (mounted) setState(() { _message = error.message; _isError = true; });
    } catch (_) {
      if (mounted) setState(() {
        _message = '$label sign-in could not start. Please try again.';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor)),
          Positioned(top: -120, right: -90, child: _AuthGlow(color: const Color(0xFFEF329B).withValues(alpha: .22))),
          Positioned(bottom: -120, left: -90, child: _AuthGlow(color: const Color(0xFF2869F5).withValues(alpha: .20))),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: VyraBrand(size: 74)),
                      const SizedBox(height: 34),
                      Text(
                        _creatingAccount ? 'Join your world.' : 'Welcome back.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1.1),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _creatingAccount ? 'Create your VYRA account and find your people.' : 'Your people, ideas and learning space are waiting.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.onSurfaceVariant, height: 1.4),
                      ),
                      const SizedBox(height: 28),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: colors.surface.withValues(alpha: .78),
                              borderRadius: BorderRadius.circular(28),
                              border: Border.all(color: colors.outlineVariant.withValues(alpha: .4)),
                            ),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_creatingAccount) ...[
                                    TextFormField(
                                      controller: _name,
                                      textCapitalization: TextCapitalization.words,
                                      decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_outline_rounded)),
                                      validator: (value) => (value == null || value.trim().length < 2) ? 'Enter your name.' : null,
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                  TextFormField(
                                    controller: _email,
                                    keyboardType: TextInputType.emailAddress,
                                    autocorrect: false,
                                    decoration: const InputDecoration(labelText: 'Email address', prefixIcon: Icon(Icons.mail_outline_rounded)),
                                    validator: (value) => (value == null || !value.contains('@')) ? 'Enter a valid email address.' : null,
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _password,
                                    obscureText: _obscurePassword,
                                    decoration: InputDecoration(
                                      labelText: 'Password',
                                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                        icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                      ),
                                    ),
                                    validator: (value) => (value == null || value.length < 8) ? 'Use at least 8 characters.' : null,
                                  ),
                                  if (!_creatingAccount) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      'If you originally joined with Google, use Continue with Google. A Google account does not automatically have a password.',
                                      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4),
                                    ),
                                  ],
                                  if (_message != null) ...[
                                    const SizedBox(height: 14),
                                    Text(_message!, style: TextStyle(color: _isError ? colors.error : colors.primary, fontSize: 13)),
                                  ],
                                  const SizedBox(height: 20),
                                  FilledButton(
                                    onPressed: _busy ? null : _submit,
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 17),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                                      backgroundColor: const Color(0xFF7825E8),
                                    ),
                                    child: _busy
                                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : Text(_creatingAccount ? 'Create account' : 'Sign in', style: const TextStyle(fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!_creatingAccount) ...[
                        Row(children: [
                          Expanded(child: Divider(color: colors.outlineVariant)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text('OR CONTINUE WITH', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
                          ),
                          Expanded(child: Divider(color: colors.outlineVariant)),
                        ]),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _socialSignIn(OAuthProvider.google, 'Google'),
                          icon: SvgPicture.asset('assets/brand/google_g.svg', width: 19, height: 19),
                          label: const Text('Continue with Google'),
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _socialSignIn(OAuthProvider.github, 'GitHub'),
                          icon: SvgPicture.asset('assets/brand/github_mark.svg', width: 19, height: 19, colorFilter: ColorFilter.mode(colors.onSurface, BlendMode.srcIn)),
                          label: const Text('Continue with GitHub'),
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        ),
                      ],
                      const SizedBox(height: 18),
                      TextButton(
                        onPressed: _busy ? null : () => setState(() { _creatingAccount = !_creatingAccount; _message = null; }),
                        child: Text(_creatingAccount ? 'Already have an account? Sign in' : 'New to VYRA? Create an account'),
                      ),
                      TextButton(onPressed: _busy ? null : () => Navigator.of(context).maybePop(), child: const Text('Continue exploring as a guest')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthGlow extends StatelessWidget {
  const _AuthGlow({required this.color});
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

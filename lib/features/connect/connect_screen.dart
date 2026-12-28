import 'dart:ui';

import 'package:flutter/material.dart';

import '../../app/vyra_app.dart';

class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverAppBar(
          floating: true,
          title: const VyraBrand(size: 34),
          actions: [
            IconButton(
              onPressed: () {},
              icon: const Icon(Icons.notifications_none_rounded),
              tooltip: 'Notifications',
            ),
            const SizedBox(width: 8),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 118),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Text('Your people, your space.',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.1,
                      )),
              const SizedBox(height: 8),
              Text('Stay close to the conversations that matter.',
                  style: TextStyle(color: colors.onSurfaceVariant, fontSize: 15)),
              const SizedBox(height: 22),
              const TextField(
                decoration: InputDecoration(
                  hintText: 'Search people, groups and communities',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 26),
              _SectionTitle(title: 'Your communities', action: 'Explore'),
              const SizedBox(height: 14),
              _GlassPanel(
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF236BFA), Color(0xFF9B35E8), Color(0xFFEF329A)],
                        ),
                      ),
                      child: const Icon(Icons.groups_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Find your community', style: TextStyle(fontWeight: FontWeight.w800)),
                          SizedBox(height: 5),
                          Text('Meet people who share your interests.',
                              style: TextStyle(fontSize: 12.5)),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 15),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const _SectionTitle(title: 'Recent conversations'),
              const SizedBox(height: 12),
              const _ChatRow(initials: 'VC', title: 'VYRA Community',
                  message: 'Your next conversation starts here.', time: 'New'),
              const Divider(height: 22),
              const _ChatRow(initials: 'SC', title: 'Study Circle',
                  message: 'Create a group with your classmates.', time: 'Start'),
            ]),
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action});
  final String title;
  final String? action;
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          if (action != null) TextButton(onPressed: () {}, child: Text(action!)),
        ],
      );
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: .72),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outlineVariant.withValues(alpha: .38)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.initials, required this.title, required this.message, required this.time});
  final String initials, title, message, time;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 5),
      leading: CircleAvatar(
        radius: 25,
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: Text(initials, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(message, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(time, style: TextStyle(color: colors.primary, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

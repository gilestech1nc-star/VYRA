import 'package:flutter/material.dart';

class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 120),
      children: [
        Text('Learn together.',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900, letterSpacing: -1,
                )),
        const SizedBox(height: 8),
        Text('A shared space to study, teach and grow.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 15)),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF236BFA), Color(0xFF7825E8), Color(0xFFB62EC4)],
            ),
            boxShadow: [BoxShadow(color: colors.primary.withValues(alpha: .18), blurRadius: 26, offset: const Offset(0, 12))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 32),
              const SizedBox(height: 22),
              const Text('Make learning a team effort',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text('Create a classroom, share resources and work through ideas together.',
                  style: TextStyle(color: Colors.white70, height: 1.45)),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF6429D9)),
                onPressed: () {},
                child: const Text('Create a classroom'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Text('Learning spaces',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        const _LearnTile(icon: Icons.menu_book_rounded, title: 'Classrooms',
            subtitle: 'Organise lessons, classmates and study material.'),
        const SizedBox(height: 10),
        const _LearnTile(icon: Icons.groups_2_rounded, title: 'Study sessions',
            subtitle: 'Plan collaborative sessions and track progress.'),
        const SizedBox(height: 10),
        const _LearnTile(icon: Icons.folder_copy_rounded, title: 'Shared resources',
            subtitle: 'Keep useful notes and files in one place.'),
      ],
    );
  }
}

class _LearnTile extends StatelessWidget {
  const _LearnTile({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        leading: CircleAvatar(
          radius: 25,
          backgroundColor: colors.primary.withValues(alpha: .10),
          foregroundColor: colors.primary,
          child: Icon(icon),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle)),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

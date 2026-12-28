import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_screen.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});
  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  final _client = Supabase.instance.client;
  bool _busy = false;

  Future<List<Map<String, dynamic>>> _classrooms() async {
    if (_client.auth.currentUser == null) return [];
    final rows = await _client.from('classrooms').select('id, name, description, join_code, created_at').order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<bool> _requireAccount() async {
    if (_client.auth.currentUser != null) return true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const AuthScreen(),
    );
    return _client.auth.currentUser != null;
  }

  Future<void> _createClassroom() async {
    if (!await _requireAccount()) return;
    final name = TextEditingController();
    final description = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Create a classroom'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Classroom name')),
        const SizedBox(height: 12),
        TextField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'What will you learn?')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
      ],
    ));
    if (result != true || name.text.trim().length < 2) { name.dispose(); description.dispose(); return; }
    setState(() => _busy = true);
    try {
      await _client.from('classrooms').insert({'owner_id': _client.auth.currentUser!.id, 'name': name.text.trim(), 'description': description.text.trim()});
      if (mounted) { setState(() {}); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Classroom created. You are the teacher.'))); }
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      name.dispose(); description.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinClassroom() async {
    if (!await _requireAccount()) return;
    final code = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Join a classroom'),
      content: TextField(controller: code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Invitation code', hintText: 'Enter your classroom code')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Join')),
      ],
    ));
    if (result != true || code.text.trim().isEmpty) { code.dispose(); return; }
    setState(() => _busy = true);
    try {
      await _client.rpc('join_classroom_with_code', params: {'p_join_code': code.text.trim()});
      if (mounted) { setState(() {}); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You joined the classroom.'))); }
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      code.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async { setState(() {}); await _classrooms(); },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
        children: [
          Text('Learn together.', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.6)),
          const SizedBox(height: 6),
          Text('A shared space to study, teach and grow.', style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [colors.primary, Color.lerp(colors.primary, colors.tertiary, .55)!]),
              boxShadow: [BoxShadow(color: colors.primary.withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, 10))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.auto_stories_rounded, color: Colors.white, size: 30),
              const SizedBox(height: 18),
              const Text('Make learning a team effort', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              const SizedBox(height: 7),
              const Text('Create a classroom, invite classmates and keep useful learning resources together.', style: TextStyle(color: Colors.white, height: 1.4)),
              const SizedBox(height: 18),
              Wrap(spacing: 10, runSpacing: 8, children: [
                FilledButton.icon(onPressed: _busy ? null : _createClassroom, style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: colors.primary), icon: const Icon(Icons.add_rounded), label: const Text('Create classroom')),
                OutlinedButton.icon(onPressed: _busy ? null : _joinClassroom, style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70)), icon: const Icon(Icons.key_rounded), label: const Text('Join with code')),
              ]),
            ]),
          ),
          const SizedBox(height: 28),
          Row(children: [Text('Your classrooms', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)), const Spacer(), if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))]),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _classrooms(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
              if (snapshot.hasError) return _EmptyLearning(icon: Icons.cloud_off_rounded, title: 'Could not load classrooms', detail: 'Please check your connection and try again.');
              final rooms = snapshot.data ?? [];
              if (rooms.isEmpty) {
                if (_client.auth.currentUser == null) {
                  return const _EmptyLearning(
                    icon: Icons.lock_outline_rounded,
                    title: 'Your learning space is waiting',
                    detail: 'Sign in to see your classrooms, join with an invitation code or create a learning space.',
                  );
                }
                return const _EmptyLearning(
                  icon: Icons.school_outlined,
                  title: 'Your learning space is ready',
                  detail: 'Create a classroom or join one with an invitation code.',
                );
              }
              return Column(children: rooms.map((room) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: colors.surface.withValues(alpha: .88), borderRadius: BorderRadius.circular(20), border: Border.all(color: colors.outlineVariant.withValues(alpha: .45))),
                  child: Row(children: [
                    CircleAvatar(backgroundColor: colors.primaryContainer, foregroundColor: colors.onPrimaryContainer, child: const Icon(Icons.menu_book_rounded)),
                    const SizedBox(width: 13),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(room['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                      if ((room['description'] as String? ?? '').isNotEmpty) Text(room['description'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                      const SizedBox(height: 5),
                      Text('Invite code: ${room['join_code']}', style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700, fontSize: 12)),
                    ])),
                    IconButton(tooltip: 'Copy invitation code', onPressed: () async { final code = room['join_code'] as String; await Clipboard.setData(ClipboardData(text: code)); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invitation code copied.'))); }, icon: const Icon(Icons.copy_rounded)),
                  ]),
                ),
              )).toList());
            },
          ),
        ],
      ),
    );
  }
}

class _EmptyLearning extends StatelessWidget {
  const _EmptyLearning({required this.icon, required this.title, required this.detail});
  final IconData icon;
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20), child: Column(children: [
    Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
    const SizedBox(height: 12),
    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    const SizedBox(height: 6),
    Text(detail, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  ]));
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_screen.dart';

class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({super.key});

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends State<CommunitiesScreen> {
  final _client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _communities;

  @override
  void initState() {
    super.initState();
    _communities = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    if (_client.auth.currentUser == null) return [];
    final rows = await _client
        .from('communities')
        .select('id, name, slug, description, avatar_url, is_private, created_at')
        .eq('is_private', false)
        .order('created_at', ascending: false)
        .limit(60);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _communities = next);
    await next;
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

  Future<void> _create() async {
    if (!await _requireAccount() || !mounted) return;
    final name = TextEditingController();
    final description = TextEditingController();
    final key = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create a community'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                autofocus: true,
                maxLength: 50,
                decoration: const InputDecoration(labelText: 'Community name'),
                validator: (v) => v == null || v.trim().length < 3
                    ? 'Use at least 3 characters.'
                    : null,
              ),
              TextField(
                controller: description,
                maxLength: 180,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      final base = name.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
      final slug = '$base-${DateTime.now().microsecondsSinceEpoch}';
      try {
        await _client.from('communities').insert({
          'owner_id': _client.auth.currentUser!.id,
          'name': name.text.trim(),
          'slug': slug,
          'description': description.text.trim(),
          'is_private': false,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Your community is live.')),
          );
          await _refresh();
        }
      } on PostgrestException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.message)),
          );
        }
      }
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _join(Map<String, dynamic> community) async {
    if (!await _requireAccount()) return;
    final user = _client.auth.currentUser!;
    try {
      await _client.from('community_members').upsert({
        'community_id': community['id'],
        'user_id': user.id,
        'role': 'member',
      }, onConflict: 'community_id,user_id', ignoreDuplicates: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('You joined ${community['name']}.')),
        );
        await _refresh();
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final guest = _client.auth.currentUser == null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Communities', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Create community',
            onPressed: _create,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: guest
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(28),
                children: [
                  const SizedBox(height: 110),
                  Icon(Icons.groups_rounded, size: 54, color: colors.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Find your people.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Join communities around your interests, share ideas and learn together. Sign in to explore and join.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _requireAccount,
                    child: const Text('Sign in to explore communities'),
                  ),
                ],
              )
            : FutureBuilder<List<Map<String, dynamic>>>(
                future: _communities,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('Communities could not load. Pull to retry.')),
                      ],
                    );
                  }
                  final items = snapshot.data ?? [];
                  if (items.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(30),
                      children: [
                        const SizedBox(height: 85),
                        Icon(Icons.groups_outlined, size: 48, color: colors.primary),
                        const SizedBox(height: 14),
                        const Text('Your community starts here.', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
                        const SizedBox(height: 8),
                        Text('Create a space around an interest, subject or shared goal.', textAlign: TextAlign.center, style: TextStyle(color: colors.onSurfaceVariant)),
                        const SizedBox(height: 18),
                        Center(child: FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded), label: const Text('Create community'))),
                      ],
                    );
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.outlineVariant.withValues(alpha: .5)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: colors.primaryContainer,
                              child: Icon(Icons.groups_rounded, color: colors.onPrimaryContainer),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 3),
                                  Text(item['description'] as String? ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => _join(item),
                              child: const Text('Join'),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

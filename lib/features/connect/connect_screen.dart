import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_screen.dart';
import '../communities/communities_screen.dart';
import '../messaging/inbox_screen.dart';
import '../profile/profile_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _client = Supabase.instance.client;
  final _composer = TextEditingController();
  bool _posting = false;

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadFeed() async {
    final rows = await _client
        .from('posts')
        .select('id, body, media_url, created_at, author_id, profiles!posts_author_id_fkey(display_name, username, avatar_url)')
        .eq('visibility', 'public')
        .order('created_at', ascending: false)
        .limit(40);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _createPost() async {
    final body = _composer.text.trim();
    final user = _client.auth.currentUser;
    if (body.isEmpty || user == null) return;
    setState(() => _posting = true);
    try {
      await _client.from('posts').insert({'author_id': user.id, 'body': body});
      _composer.clear();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your post is live.')));
        setState(() {});
      }
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _openComposer() async {
    if (_client.auth.currentUser == null) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => const AuthScreen(),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Create a post', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextField(controller: _composer, autofocus: true, minLines: 3, maxLines: 7, maxLength: 3000, decoration: const InputDecoration(hintText: 'What would you like to share?', alignLabelWithHint: true)),
            const SizedBox(height: 12),
            FilledButton(onPressed: _posting ? null : _createPost, child: _posting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Publish post')),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleLike(String postId, bool liked) async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    try {
      if (liked) {
        await _client.from('post_likes').delete().eq('post_id', postId).eq('user_id', user.id);
      } else {
        await _client.from('post_likes').insert({'post_id': postId, 'user_id': user.id});
      }
      if (mounted) setState(() {});
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _showComments(String postId) async {
    final input = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, refresh) => Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _client.from('post_comments').select('id, body, created_at, profiles!post_comments_author_id_fkey(display_name, username)').eq('post_id', postId).order('created_at').then((rows) => List<Map<String, dynamic>>.from(rows)),
          builder: (context, snapshot) {
            final comments = snapshot.data ?? [];
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Comments', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting) const Center(child: CircularProgressIndicator())
              else if (comments.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Be the first to comment.', textAlign: TextAlign.center))
              else SizedBox(height: 260, child: ListView(children: comments.map((comment) {
                final profile = comment['profiles'] as Map<String, dynamic>?;
                return ListTile(dense: true, title: Text((profile?['display_name'] as String?)?.isNotEmpty == true ? profile!['display_name'] as String : 'VYRA member'), subtitle: Text(comment['body'] as String));
              }).toList())),
              if (_client.auth.currentUser == null)
                OutlinedButton.icon(
                  onPressed: () async {
                    await showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) => const AuthScreen(),
                    );
                  },
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('Sign in to join the conversation'),
                )
              else
                Row(children: [
                  Expanded(child: TextField(controller: input, maxLength: 3000, decoration: const InputDecoration(hintText: 'Write a comment', counterText: ''))),
                  IconButton.filled(onPressed: () async {
                    final user = _client.auth.currentUser;
                    final body = input.text.trim();
                    if (user == null || body.isEmpty) return;
                    try {
                      await _client.from('post_comments').insert({'post_id': postId, 'author_id': user.id, 'body': body});
                      input.clear();
                      refresh(() {});
                    } on PostgrestException catch (error) {
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
                    }
                  }, icon: const Icon(Icons.send_rounded)),
                ]),
            ]);
          },
        ),
      )),
    );
    input.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async { setState(() {}); await _loadFeed(); },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            pinned: true,
            title: const Text('VYRA', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
            actions: [
              IconButton(
                tooltip: 'Communities',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CommunitiesScreen()),
                ),
                icon: const Icon(Icons.groups_outlined),
              ),
              IconButton(
                tooltip: 'Messages',
                onPressed: () async {
                  if (_client.auth.currentUser == null) {
                    await showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) => const AuthScreen(),
                    );
                    return;
                  }
                  if (!mounted) return;
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const InboxScreen()),
                  );
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded),
              ),
              IconButton(tooltip: 'Create a post', onPressed: _openComposer, icon: const Icon(Icons.add_box_outlined)),
              IconButton(
                tooltip: 'Account',
                onPressed: () async {
                  if (_client.auth.currentUser == null) {
                    await showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) => const AuthScreen(),
                    );
                  } else {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProfileScreen()),
                    );
                  }
                },
                icon: const Icon(Icons.account_circle_outlined),
              ),
              IconButton(tooltip: 'Notifications', onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notifications are coming in the next release.'))), icon: const Icon(Icons.notifications_none_rounded)),
              const SizedBox(width: 8),
            ],
          ),
          SliverPadding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 28), sliver: SliverList(delegate: SliverChildListDelegate([
            Text('Your people, your space.', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -.6)),
            const SizedBox(height: 5),
            Text('Good conversations start with a hello.', style: TextStyle(color: colors.onSurfaceVariant)),
            const SizedBox(height: 18),
            InkWell(
              onTap: _openComposer,
              borderRadius: BorderRadius.circular(22),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: colors.surface.withValues(alpha: .82), borderRadius: BorderRadius.circular(22), border: Border.all(color: colors.outlineVariant.withValues(alpha: .5))),
                child: Row(children: [CircleAvatar(backgroundColor: colors.primaryContainer, child: Icon(Icons.person_rounded, color: colors.onPrimaryContainer)), const SizedBox(width: 12), Expanded(child: Text('Share something with your community…', style: TextStyle(color: colors.onSurfaceVariant))), Icon(Icons.edit_rounded, color: colors.primary)]),
              ),
            ),
            const SizedBox(height: 24),
            Row(children: [Text('Community feed', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)), const Spacer(), Icon(Icons.public_rounded, color: colors.primary, size: 19)]),
            const SizedBox(height: 12),
          ]))),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _loadFeed(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()));
              if (snapshot.hasError) return SliverToBoxAdapter(child: _FeedMessage(icon: Icons.cloud_off_rounded, title: 'Could not load the feed', detail: 'Check your connection and try again.'));
              final posts = snapshot.data ?? [];
              if (posts.isEmpty) return const SliverToBoxAdapter(child: _FeedMessage(icon: Icons.forum_outlined, title: 'Your feed starts here', detail: 'Share the first idea and give your community something to talk about.'));
              return SliverList(delegate: SliverChildBuilderDelegate((context, index) {
                final post = posts[index];
                final profile = post['profiles'] as Map<String, dynamic>?;
                final name = (profile?['display_name'] as String?)?.trim();
                final username = (profile?['username'] as String?)?.trim();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _PostCard(
                    post: post,
                    author: name?.isNotEmpty == true ? name! : 'VYRA member',
                    username: username,
                    onLike: _toggleLike,
                    onComment: _showComments,
                  ),
                );
              }, childCount: posts.length));
            },
          ),
        ],
      ),
    );
  }
}

class _PostCard extends StatefulWidget {
  const _PostCard({required this.post, required this.author, required this.username, required this.onLike, required this.onComment});
  final Map<String, dynamic> post;
  final String author;
  final String? username;
  final Future<void> Function(String, bool) onLike;
  final Future<void> Function(String) onComment;

  @override
  State<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<_PostCard> {
  bool? _liked;
  int? _likes;

  Future<void> _loadLikeState() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final postId = widget.post['id'] as String;
    final rows = await Supabase.instance.client.from('post_likes').select('user_id').eq('post_id', postId);
    if (!mounted) return;
    setState(() {
      _likes = rows.length;
      _liked = rows.any((row) => row['user_id'] == user.id);
    });
  }

  @override
  void initState() { super.initState(); _loadLikeState(); }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final postId = widget.post['id'] as String;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
      decoration: BoxDecoration(color: colors.surface.withValues(alpha: .88), borderRadius: BorderRadius.circular(22), border: Border.all(color: colors.outlineVariant.withValues(alpha: .42))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(backgroundColor: colors.secondaryContainer, foregroundColor: colors.onSecondaryContainer, child: Text(widget.author.isNotEmpty ? widget.author.characters.first.toUpperCase() : 'V')),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.author, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(widget.username == null || widget.username!.isEmpty ? 'VYRA community' : '@${widget.username}', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
          ])),
          Icon(Icons.more_horiz_rounded, color: colors.onSurfaceVariant),
        ]),
        const SizedBox(height: 14),
        Text(widget.post['body'] as String, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45)),
        const SizedBox(height: 12),
        Row(children: [
          _Action(icon: _liked == true ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: _liked == true ? colors.error : colors.onSurfaceVariant, label: _likes?.toString() ?? 'Like', onTap: () async { await widget.onLike(postId, _liked == true); if (mounted) { setState(() { _liked = !(_liked ?? false); _likes = (_likes ?? 0) + (_liked == true ? 1 : -1); }); } }),
          const SizedBox(width: 20),
          _Action(icon: Icons.chat_bubble_outline_rounded, label: 'Comment', onTap: () => widget.onComment(postId)),
          const Spacer(),
          Icon(Icons.public_rounded, size: 16, color: colors.onSurfaceVariant),
        ]),
      ]),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) => InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3), child: Row(children: [Icon(icon, size: 19, color: color ?? Theme.of(context).colorScheme.onSurfaceVariant), const SizedBox(width: 6), Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color ?? Theme.of(context).colorScheme.onSurfaceVariant))])));
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({required this.icon, required this.title, required this.detail});
  final IconData icon;
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(28, 45, 28, 50), child: Column(children: [Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 12), Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)), const SizedBox(height: 6), Text(detail, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))]));
}

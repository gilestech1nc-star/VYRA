import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../settings/settings_screen.dart';
import 'post_media.dart';
import 'profile_post_detail.dart';
import 'post_events.dart';

import '../auth/auth_screen.dart';
import '../communities/communities_screen.dart';
import '../messaging/inbox_screen.dart';
import '../profile/profile_screen.dart';
import '../learn/learn_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});
  static final GlobalKey<ConnectScreenState> navigatorKey = GlobalKey<ConnectScreenState>();

  @override
  State<ConnectScreen> createState() => ConnectScreenState();
}

class ConnectScreenState extends State<ConnectScreen> {
  void openComposer() => _openComposer();
  Future<void> refreshFeed() async {
    final next = _loadFeed();
    if (mounted) setState(() => _feedFuture = next);
    try { await next; } catch (_) {}
  }
  final _client = Supabase.instance.client;
  final _composer = TextEditingController();
  final _picker = ImagePicker();
  late Future<List<Map<String, dynamic>>> _feedFuture;
  XFile? _pickedMedia;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _feedFuture = _loadFeed();
    PostEvents.revision.addListener(_onPostsChanged);
  }

  void _onPostsChanged() { if (mounted) refreshFeed(); }

  @override
  void dispose() {
    PostEvents.revision.removeListener(_onPostsChanged);
    _composer.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadFeed() async {
    final rows = await _client
        .from('posts')
        .select('id, body, media_url, created_at, author_id, profiles!posts_author_id_fkey(display_name, username, avatar_url)')
        .eq('visibility', 'public')
        .order('created_at', ascending: false)
        .limit(40)
        .timeout(const Duration(seconds: 20));
    return List<Map<String, dynamic>>.from(rows);
  }

  String _friendlyError(Object error) {
    final value = error.toString().toLowerCase();
    if (value.contains('socket') || value.contains('host lookup') || value.contains('network') || value.contains('timeout')) {
      return 'No internet connection. Check your connection and try again.';
    }
    if (error is PostgrestException) return error.message;
    return 'We could not complete that action. Please try again.';
  }

  Future<void> _createPost() async {
    final body = _composer.text.trim();
    final user = _client.auth.currentUser;
    final media = _pickedMedia;
    if ((body.isEmpty && media == null) || user == null) return;
    setState(() => _posting = true);
    try {
      String? mediaUrl;
      if (media != null) {
        final extension = media.name.split('.').last.toLowerCase();
        final isVideo = ['mp4', 'mov', 'm4v', 'webm'].contains(extension);
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          'gif' => 'image/gif',
          'mov' => 'video/quicktime',
          'webm' => 'video/webm',
          _ => 'video/mp4',
        };
        final size = await media.length();
        if (size > (isVideo ? 100 : 15) * 1024 * 1024) {
          throw Exception(isVideo
              ? 'Videos must be 100 MB or smaller.'
              : 'Images must be 15 MB or smaller.');
        }
        final bytes = await media.readAsBytes();
        final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
        await _client.storage.from('post-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
        mediaUrl = _client.storage.from('post-media').getPublicUrl(path);
      }
      await _client.from('posts').insert({
        'author_id': user.id,
        'body': body,
        'media_url': mediaUrl,
      });
      PostEvents.notifyChanged();
      _composer.clear();
      _pickedMedia = null;
      _feedFuture = _loadFeed();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your post is live.')));
        setState(() {});
      }
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(error))));
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _chooseMedia(bool video, void Function(void Function()) refreshSheet, {ImageSource source = ImageSource.gallery}) async {
    try {
      final picked = video
          ? await _picker.pickVideo(source: source, maxDuration: const Duration(minutes: 3))
          : await _picker.pickImage(source: source, imageQuality: 88, maxWidth: 2200);
      if (picked == null || !mounted) return;
      final size = await picked.length();
      final limit = video ? 100 * 1024 * 1024 : 15 * 1024 * 1024;
      if (size > limit) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(video ? 'Videos must be 100 MB or smaller.' : 'Images must be 15 MB or smaller.'),
        ));
        return;
      }
      refreshSheet(() => _pickedMedia = picked);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open your media library.')),
      );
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
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refreshSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Create a post', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(controller: _composer, autofocus: true, minLines: 3, maxLines: 7, maxLength: 3000, decoration: const InputDecoration(hintText: 'What would you like to share?', alignLabelWithHint: true)),
              if (_pickedMedia != null) ...[
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_pickedMedia!.name.toLowerCase().endsWith('.mp4') || _pickedMedia!.name.toLowerCase().endsWith('.mov') ? Icons.video_file_outlined : Icons.image_outlined),
                  title: Text(_pickedMedia!.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(onPressed: () => refreshSheet(() => _pickedMedia = null), icon: const Icon(Icons.close_rounded)),
                ),
              ],
              const SizedBox(height: 8),
              Row(children: [
                OutlinedButton.icon(onPressed: _posting ? null : () => _chooseMedia(false, refreshSheet), icon: const Icon(Icons.photo_outlined), label: const Text('Photo')),
                const SizedBox(width: 10),
                OutlinedButton.icon(onPressed: _posting ? null : () => _chooseMedia(true, refreshSheet), icon: const Icon(Icons.video_library_outlined), label: const Text('Video')),
                const SizedBox(width: 10),
                OutlinedButton.icon(onPressed: _posting ? null : () => _chooseMedia(false, refreshSheet, source: ImageSource.camera), icon: const Icon(Icons.camera_alt_outlined), label: const Text('Camera photo')),
                const SizedBox(width: 10),
                OutlinedButton.icon(onPressed: _posting ? null : () => _chooseMedia(true, refreshSheet, source: ImageSource.camera), icon: const Icon(Icons.videocam_outlined), label: const Text('Record video')),
              ]),
              const SizedBox(height: 12),
              FilledButton(onPressed: _posting ? null : _createPost, child: _posting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Publish post')),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _toggleLike(String postId, bool liked) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => const AuthScreen(),
      );
      return false;
    }
    try {
      if (liked) {
        await _client.from('post_likes').delete().eq('post_id', postId).eq('user_id', user.id);
      } else {
        await _client.from('post_likes').insert({'post_id': postId, 'user_id': user.id});
      }
      if (mounted) setState(() {});
      return true;
    } on PostgrestException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      return false;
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
          future: _client.from('post_comments').select('id, body, created_at, profiles!post_comments_author_id_fkey(display_name, username, avatar_url)').eq('post_id', postId).order('created_at').then((rows) => List<Map<String, dynamic>>.from(rows)),
          builder: (context, snapshot) {
            final comments = snapshot.data ?? [];
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Comments', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              if (snapshot.connectionState == ConnectionState.waiting) const Center(child: CircularProgressIndicator())
              else if (comments.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Be the first to comment.', textAlign: TextAlign.center))
              else SizedBox(height: 260, child: ListView(children: comments.map((comment) {
                final profile = comment['profiles'] as Map<String, dynamic>?;
                return ListTile(dense: true,
                  leading: CircleAvatar(backgroundImage: (profile?['avatar_url'] as String?)?.isNotEmpty == true ? NetworkImage(profile!['avatar_url'] as String) : null,
                    child: (profile?['avatar_url'] as String?)?.isNotEmpty == true ? null : Text(((profile?['display_name'] as String?)?.trim().isNotEmpty == true ? (profile!['display_name'] as String).trim()[0] : 'V').toUpperCase())),
                  title: Text((profile?['display_name'] as String?)?.isNotEmpty == true ? profile!['display_name'] as String : 'VYRA member'),
                  subtitle: Text(comment['body'] as String));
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
      onRefresh: () async { final next = _loadFeed(); setState(() => _feedFuture = next); await next; },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            pinned: true,
            title: const Text('VYRA', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
            actions: [
            IconButton(
              tooltip: 'Learning hub',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LearnScreen())),
              icon: const Icon(Icons.school_outlined),
            ),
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
              IconButton(
                tooltip: 'Settings and appearance',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                icon: const Icon(Icons.tune_rounded),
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
            future: _feedFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const SliverToBoxAdapter(child: _FeedSkeleton());
              if (snapshot.hasError) return SliverToBoxAdapter(child: _FeedRetry(onRetry: () { setState(() => _feedFuture = _loadFeed()); }));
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
                    avatarUrl: profile?['avatar_url'] as String?,
                    onLike: _toggleLike,
                    onComment: _showComments,
                    onPostChanged: () => setState(() => _feedFuture = _loadFeed()),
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
  const _PostCard({required this.post, required this.author, required this.username, required this.avatarUrl, required this.onLike, required this.onComment, required this.onPostChanged});
  final Map<String, dynamic> post;
  final String author;
  final String? username;
  final String? avatarUrl;
  final Future<bool> Function(String, bool) onLike;
  final Future<void> Function(String) onComment;
  final VoidCallback onPostChanged;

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
          CircleAvatar(backgroundColor: colors.secondaryContainer, foregroundColor: colors.onSecondaryContainer,
            backgroundImage: widget.avatarUrl == null || widget.avatarUrl!.isEmpty ? null : NetworkImage(widget.avatarUrl!),
            child: widget.avatarUrl == null || widget.avatarUrl!.isEmpty ? Text(widget.author.isNotEmpty ? widget.author.characters.first.toUpperCase() : 'V') : null),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.author, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(widget.username == null || widget.username!.isEmpty ? 'VYRA community' : '@${widget.username}', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
          ])),
          IconButton(
            tooltip: 'Post options',
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => ProfilePostDetail(post: widget.post)));
              widget.onPostChanged();
            },
            icon: Icon(Icons.more_horiz_rounded, color: colors.onSurfaceVariant),
          ),
        ]),
        const SizedBox(height: 14),
        if ((widget.post['body'] as String? ?? '').isNotEmpty)
          Text(widget.post['body'] as String, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.45)),
        if ((widget.post['media_url'] as String?)?.isNotEmpty == true) ...[
          const SizedBox(height: 12),
          PostMedia(url: widget.post['media_url'] as String),
        ],
        const SizedBox(height: 12),
        Row(children: [
          _Action(icon: _liked == true ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: _liked == true ? colors.error : colors.onSurfaceVariant, label: _likes?.toString() ?? 'Like', onTap: () async { final changed = await widget.onLike(postId, _liked == true); if (changed && mounted) { setState(() { _liked = !(_liked ?? false); _likes = (_likes ?? 0) + (_liked == true ? 1 : -1); }); } }),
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


class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();
  @override
  Widget build(BuildContext context) {
    final shade = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      child: Column(children: List.generate(3, (index) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Container(
          height: 260,
          decoration: BoxDecoration(color: shade, borderRadius: BorderRadius.circular(22)),
        ),
      ))),
    );
  }
}

class _FeedRetry extends StatelessWidget {
  const _FeedRetry({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 42, 28, 48),
    child: Column(children: [
      Icon(Icons.cloud_off_rounded, size: 38, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 12),
      const Text('No internet connection. Check your connection and try again', textAlign: TextAlign.center),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: const Text('Retry')),
    ]),
  );
}

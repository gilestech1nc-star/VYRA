import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../connect/profile_post_detail.dart';

class ReelPlayerScreen extends StatefulWidget {
  const ReelPlayerScreen({super.key, required this.posts, this.initialIndex = 0});
  final List<Map<String, dynamic>> posts;
  final int initialIndex;
  @override
  State<ReelPlayerScreen> createState() => _ReelPlayerScreenState();
}

class _ReelPlayerScreenState extends State<ReelPlayerScreen> {
  final _db = Supabase.instance.client;
  late final PageController _pages;
  VideoPlayerController? _video;
  int _index = 0;
  bool _loading = true, _failed = false, _muted = false, _liked = false, _saved = false, _following = false, _busy = false;
  int _likes = 0;
  String? _error;
  bool _heartVisible = false;
  Timer? _heartTimer;
  Map<String, dynamic> get _post => widget.posts[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.posts.length - 1).toInt();
    _pages = PageController(initialPage: _index);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    final old = _video;
    final url = _post['media_url'] as String? ?? '';
    final next = VideoPlayerController.networkUrl(Uri.parse(url));
    _video = next;
    if (mounted) setState(() { _loading = true; _failed = false; _error = null; });
    await old?.dispose();
    try {
      await next.initialize().timeout(const Duration(seconds: 20));
      await next.setLooping(true);
      await next.setVolume(_muted ? 0 : 1);
      await next.play();
      await _loadLikeState();
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      await next.dispose();
      if (mounted) setState(() { _video = null; _loading = false; _failed = true; _error = 'This video could not be loaded. Check your connection and retry.'; });
    }
  }

  Future<void> _loadLikeState() async {
    final user = _db.auth.currentUser;
    try {
      final rows = await _db.from('post_likes').select('user_id').eq('post_id', _post['id'] as String);
      if (!mounted) return;
      final saved = user == null ? [] : await _db.from('post_saves').select('post_id').eq('post_id', _post['id'] as String).eq('user_id', user.id);
      final follows = user == null ? [] : await _db.from('follows').select('following_id').eq('follower_id', user.id).eq('following_id', _post['author_id'] as String);
      if (!mounted) return;
      setState(() {
        _likes = rows.length;
        _liked = user != null && rows.any((r) => r['user_id'] == user.id);
        _saved = saved.isNotEmpty;
        _following = follows.isNotEmpty;
      });
    } catch (_) {}
  }

  void _doubleTapLike() {
    _toggleLike();
    _heartTimer?.cancel();
    setState(() => _heartVisible = true);
    _heartTimer = Timer(const Duration(milliseconds: 650), () { if (mounted) setState(() => _heartVisible = false); });
  }

  Future<void> _toggleLike() async {
    final user = _db.auth.currentUser;
    if (user == null || _busy) return;
    final nextLiked = !_liked;
    setState(() { _busy = true; _liked = nextLiked; _likes += nextLiked ? 1 : -1; });
    try {
      if (nextLiked) {
        await _db.from('post_likes').insert({'post_id': _post['id'], 'user_id': user.id});
      } else {
        await _db.from('post_likes').delete().eq('post_id', _post['id'] as String).eq('user_id', user.id);
      }
    } catch (_) {
      if (mounted) setState(() { _liked = !nextLiked; _likes += nextLiked ? -1 : 1; });
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _toggleSave() async {
    final user = _db.auth.currentUser;
    if (user == null) return;
    final next = !_saved;
    setState(() => _saved = next);
    try {
      if (next) {
        await _db.from('post_saves').insert({'user_id': user.id, 'post_id': _post['id']});
      } else {
        await _db.from('post_saves').delete().eq('user_id', user.id).eq('post_id', _post['id'] as String);
      }
    } catch (_) { if (mounted) setState(() => _saved = !next); }
  }

  Future<void> _toggleFollow() async {
    final user = _db.auth.currentUser;
    final authorId = _post['author_id'] as String?;
    if (user == null || authorId == null || user.id == authorId) return;
    final next = !_following;
    setState(() => _following = next);
    try {
      if (next) {
        await _db.from('follows').insert({'follower_id': user.id, 'following_id': authorId});
      } else {
        await _db.from('follows').delete().eq('follower_id', user.id).eq('following_id', authorId);
      }
    } catch (_) { if (mounted) setState(() => _following = !next); }
  }

  Future<void> _comments() async {
    final input = TextEditingController();
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) => Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.viewInsetsOf(context).bottom + 18),
        child: SizedBox(height: MediaQuery.sizeOf(context).height * .58, child: Column(children: [
          Text('Comments', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _db.from('post_comments').select('id, body, created_at, profiles!post_comments_author_id_fkey(display_name, username, avatar_url)')
              .eq('post_id', _post['id'] as String).order('created_at').then((rows) => List<Map<String, dynamic>>.from(rows)),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError) return const Center(child: Text('Comments could not be loaded.'));
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) return const Center(child: Text('Be the first to comment.'));
              return ListView(children: rows.map((row) {
                final p = row['profiles'] as Map<String, dynamic>?;
                final avatar = p?['avatar_url'] as String?;
                return ListTile(leading: CircleAvatar(backgroundImage: avatar?.isNotEmpty == true ? NetworkImage(avatar!) : null,
                  child: avatar?.isNotEmpty == true ? null : const Icon(Icons.person_outline)),
                  title: Text((p?['display_name'] as String?) ?? 'VYRA member'),
                  subtitle: Text(row['body'] as String? ?? ''));
              }).toList());
            })),
          if (_db.auth.currentUser != null) Row(children: [
            Expanded(child: TextField(controller: input, maxLength: 3000, decoration: const InputDecoration(hintText: 'Add a comment', counterText: ''))),
            IconButton.filled(onPressed: () async {
              final body = input.text.trim(), user = _db.auth.currentUser;
              if (body.isEmpty || user == null) return;
              try {
                await _db.from('post_comments').insert({'post_id': _post['id'], 'author_id': user.id, 'body': body});
                input.clear(); refresh(() {});
              } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not send comment.'))); }
            }, icon: const Icon(Icons.send_rounded)),
          ]),
        ])),
      )));
    input.dispose();
  }

  void _onPage(int index) {
    if (index == _index) return;
    setState(() { _index = index; _liked = false; _saved = false; _following = false; _likes = 0; });
    _loadCurrent();
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _heartTimer?.cancel();
    _pages.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.posts.isEmpty) return const Scaffold(body: Center(child: Text('No videos available.')));
    final p = _post;
    final profile = p['profiles'] as Map<String, dynamic>?;
    final name = (profile?['display_name'] as String?)?.trim();
    final username = (profile?['username'] as String?)?.trim();
    final avatar = profile?['avatar_url'] as String?;
    final caption = p['body'] as String? ?? '';
    final controller = _video;
    return Scaffold(backgroundColor: Colors.black, body: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () { if (controller != null && controller.value.isInitialized) setState(() { controller.value.isPlaying ? controller.pause() : controller.play(); }); },
      onDoubleTap: _doubleTapLike,
      child: Stack(fit: StackFit.expand, children: [
        PageView.builder(controller: _pages, scrollDirection: Axis.vertical, itemCount: widget.posts.length,
          onPageChanged: _onPage, itemBuilder: (_, i) => const ColoredBox(color: Colors.black)),
        if (_heartVisible) Center(child: IgnorePointer(child: AnimatedScale(
          scale: _heartVisible ? 1 : .5, duration: const Duration(milliseconds: 180),
          child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 96),
        ))),
        if (_loading) const Center(child: CircularProgressIndicator(color: Colors.white))
        else if (_failed) Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 42), const SizedBox(height: 12),
          Text(_error ?? 'Video unavailable', style: const TextStyle(color: Colors.white)),
          TextButton(onPressed: _loadCurrent, child: const Text('Retry')),
        ]))
        else if (controller != null && controller.value.isInitialized)
          Center(child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: controller.value.size.width, height: controller.value.size.height, child: VideoPlayer(controller)))),
        Positioned(top: MediaQuery.paddingOf(context).top + 8, left: 8, child: IconButton.filledTonal(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded))),
        Positioned(top: MediaQuery.paddingOf(context).top + 8, right: 14, child: Row(children: [
          IconButton.filledTonal(onPressed: () { setState(() => _muted = !_muted); controller?.setVolume(_muted ? 0 : 1); }, icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded)),
          if (_db.auth.currentUser?.id == p['author_id'])
            IconButton.filledTonal(onPressed: () async {
              final deleted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ProfilePostDetail(post: p)));
              if (deleted == true && mounted) Navigator.pop(context);
            }, icon: const Icon(Icons.more_horiz_rounded)),
        ])),
        Positioned(right: 12, bottom: 130, child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(radius: 23, backgroundImage: avatar?.isNotEmpty == true ? NetworkImage(avatar!) : null, child: avatar?.isNotEmpty == true ? null : const Icon(Icons.person)),
            if (_db.auth.currentUser?.id != p['author_id'])
              Positioned(right: -5, bottom: -8, child: InkWell(onTap: _toggleFollow,
                child: CircleAvatar(radius: 10, backgroundColor: Colors.pinkAccent,
                  child: Icon(_following ? Icons.check_rounded : Icons.add_rounded, size: 14, color: Colors.white)))),
          ]),
          const SizedBox(height: 18),
          IconButton(onPressed: _toggleLike, icon: Icon(_liked ? Icons.favorite : Icons.favorite_border, color: _liked ? Colors.pinkAccent : Colors.white, size: 34)),
          Text('$_likes', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          const SizedBox(height: 15),
          IconButton(onPressed: _comments, icon: const Icon(Icons.mode_comment_outlined, color: Colors.white, size: 30)),
          const SizedBox(height: 15),
          IconButton(onPressed: () async { await Clipboard.setData(ClipboardData(text: 'VYRA post ' + (p['id'] as String))); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post reference copied.'))); }, icon: const Icon(Icons.share_outlined, color: Colors.white, size: 30)),
          const SizedBox(height: 12),
          IconButton(onPressed: _toggleSave, icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_border_rounded, color: Colors.white, size: 30)),
        ])),
        Positioned(left: 16, right: 84, bottom: 35, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('@' + (username?.isNotEmpty == true ? username! : (name?.isNotEmpty == true ? name! : 'vyra_creator')), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
          if (caption.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7), child: Text(caption, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white))),
          const SizedBox(height: 12),
          if (controller != null && controller.value.isInitialized) VideoProgressIndicator(controller, allowScrubbing: true, colors: const VideoProgressColors(playedColor: Colors.pinkAccent, bufferedColor: Colors.white54, backgroundColor: Colors.white24)),
        ])),

      ]),
    ));
  }
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_screen.dart';
import '../connect/post_events.dart';
import '../connect/post_media.dart';
import 'reel_player_screen.dart';
import 'scholar_screen.dart';
import '../live/live_lobby_widget.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> with SingleTickerProviderStateMixin {
  final _client = Supabase.instance.client;
  final _search = TextEditingController();
  late final TabController _tabs;
  late Future<List<Map<String, dynamic>>> _videos;
  late Future<List<Map<String, dynamic>>> _creators;
  late Future<List<Map<String, dynamic>>> _following;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _videos = _loadVideos();
    _creators = _loadCreators();
    _following = _loadFollowingVideos();
    _search.addListener(() { if (mounted) setState(() {}); });
    PostEvents.revision.addListener(_onPostsChanged);
  }
  void _onPostsChanged() {
    if (!mounted) return;
    setState(() { _videos = _loadVideos(); _following = _loadFollowingVideos(); });
  }
  @override
  void dispose() {
    PostEvents.revision.removeListener(_onPostsChanged);
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  bool _isVideo(Map<String, dynamic> post) {
    final url = (post['media_url'] as String? ?? '').toLowerCase().split('?').first;
    return ['.mp4', '.mov', '.m4v', '.webm'].any(url.endsWith);
  }

  Future<List<Map<String, dynamic>>> _loadVideos() async {
    final rows = await _client.from('posts')
      .select('id, author_id, body, media_url, created_at, profiles!posts_author_id_fkey(display_name, username, avatar_url)')
      .eq('visibility', 'public').not('media_url', 'is', null)
      .order('created_at', ascending: false).limit(60).timeout(const Duration(seconds: 20));
    return List<Map<String, dynamic>>.from(rows).where(_isVideo).toList();
  }

  Future<List<Map<String, dynamic>>> _loadCreators() async {
    final rows = await _client.from('profiles').select('id, username, display_name, avatar_url, bio, created_at')
      .order('created_at', ascending: false).limit(60);
    final user = _client.auth.currentUser;
    final creators = List<Map<String, dynamic>>.from(rows).where((p) => user == null || p['id'] != user.id).toList();
    if (user == null || creators.isEmpty) return creators;
    final follows = await _client.from('follows').select('following_id').eq('follower_id', user.id);
    final ids = follows.map((r) => r['following_id'] as String).toSet();
    return creators.map((p) => {...p, 'is_following': ids.contains(p['id'])}).toList();
  }

  Future<List<Map<String, dynamic>>> _loadFollowingVideos() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    final follows = await _client.from('follows').select('following_id').eq('follower_id', user.id);
    final ids = follows.map((r) => r['following_id'] as String).toList();
    if (ids.isEmpty) return [];
    final rows = await _client.from('posts')
      .select('id, author_id, body, media_url, created_at, profiles!posts_author_id_fkey(display_name, username, avatar_url)')
      .inFilter('author_id', ids).eq('visibility', 'public').not('media_url', 'is', null)
      .order('created_at', ascending: false).limit(60);
    return List<Map<String, dynamic>>.from(rows).where(_isVideo).toList();
  }

  Future<void> _refresh() async {
    final videos = _loadVideos(), creators = _loadCreators(), following = _loadFollowingVideos();
    setState(() { _videos = videos; _creators = creators; _following = following; });
    await Future.wait([videos, creators, following]);
  }

  Future<void> _follow(Map<String, dynamic> creator) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      await showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true, builder: (_) => const AuthScreen());
      return;
    }
    final id = creator['id'] as String;
    if (id == user.id) return;
    try {
      final existing = await _client.from('follows').select('follower_id').eq('follower_id', user.id).eq('following_id', id).maybeSingle();
      if (existing == null) {
        await _client.from('follows').insert({'follower_id': user.id, 'following_id': id});
      } else {
        await _client.from('follows').delete().eq('follower_id', user.id).eq('following_id', id);
      }
      if (mounted) setState(() { _creators = _loadCreators(); _following = _loadFollowingVideos(); });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not update follow. Please retry.')));
    }
  }

  void _openReel(List<Map<String, dynamic>> rows, int index) {
    if (rows.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReelPlayerScreen(posts: rows, initialIndex: index)));
  }

  Widget _videoGrid(List<Map<String, dynamic>> rows, {String empty = 'Videos from the community will appear here.'}) {
    final query = _search.text.trim().toLowerCase();
    final filtered = rows.where((p) {
      final profile = p['profiles'] as Map<String, dynamic>?;
      final caption = (p['body'] as String? ?? '').toLowerCase();
      final username = (profile?['username'] as String? ?? '').toLowerCase();
      final name = (profile?['display_name'] as String? ?? '').toLowerCase();
      return query.isEmpty || caption.contains(query) || username.contains(query) || name.contains(query);
    }).toList();
    if (filtered.isEmpty) return _EmptyState(icon: Icons.video_library_outlined, title: query.isEmpty ? 'No videos yet' : 'No matching videos', detail: query.isEmpty ? empty : 'Try another creator name or caption.');
    return GridView.builder(
      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 12, bottom: 28),
      itemCount: filtered.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 9, mainAxisSpacing: 9, childAspectRatio: .78),
      itemBuilder: (context, index) {
        final post = filtered[index];
        final profile = post['profiles'] as Map<String, dynamic>?;
        return GestureDetector(
          onTap: () => _openReel(filtered, index),
          child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest),
            FittedBox(fit: BoxFit.cover, child: SizedBox(width: 150, height: 230, child: PostMedia(url: post['media_url'] as String, controls: false))),
            const Positioned(top: 7, right: 7, child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22)),
            Positioned(left: 7, right: 5, bottom: 7, child: Text((profile?['username'] as String?)?.isNotEmpty == true ? '@${profile!['username']}' : 'VYRA video',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, shadows: [Shadow(color: Colors.black, blurRadius: 5)]))),
          ])),
        );
      },
    );
  }

  Widget _forYou() => RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 90), children: [
    _hero('A fresh perspective, every scroll.', 'Discover videos, creators and ideas shared across VYRA.', Icons.explore_rounded),
    const SizedBox(height: 18),
    _searchBox('Search videos, creators or captions'),
    const SizedBox(height: 18),
    Row(children: [Text('Videos to explore', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)), const Spacer(), const Icon(Icons.play_circle_fill_rounded)]),
    FutureBuilder<List<Map<String, dynamic>>>(future: _videos, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const _GridSkeleton();
      if (snap.hasError) return _EmptyState(icon: Icons.cloud_off_rounded, title: 'Videos could not load', detail: 'Pull down to retry.');
      return _videoGrid(snap.data ?? []);
    }),
  ]));

  Widget _discover() => RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 90), children: [
    _hero('Find your people.', 'Meet creators and explore the VYRA community.', Icons.people_alt_rounded),
    const SizedBox(height: 16), _searchBox('Search creators or videos'),
    const SizedBox(height: 20),
    FutureBuilder<List<Map<String, dynamic>>>(future: _creators, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const _CreatorSkeleton();
      if (snap.hasError) return _EmptyState(icon: Icons.cloud_off_rounded, title: 'Creators could not load', detail: 'Pull down to retry.');
      final query = _search.text.trim().toLowerCase();
      final people = (snap.data ?? []).where((p) {
        final name = (p['display_name'] as String? ?? '').toLowerCase();
        final username = (p['username'] as String? ?? '').toLowerCase();
        return query.isEmpty || name.contains(query) || username.contains(query);
      }).toList();
      if (people.isEmpty) return _EmptyState(icon: Icons.people_outline_rounded, title: 'No creators found', detail: 'New creators will appear as they join VYRA.');
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Creators to discover', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        ...people.map((p) => _CreatorTile(creator: p, onFollow: () => _follow(p))),
      ]);
    }),
    const SizedBox(height: 18),
    Text('Videos to explore', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
    FutureBuilder<List<Map<String, dynamic>>>(future: _videos, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const _GridSkeleton();
      if (snap.hasError) return _EmptyState(icon: Icons.cloud_off_rounded, title: 'Videos could not load', detail: 'Pull down to retry.');
      return _videoGrid(snap.data ?? []);
    }),
  ]));

  Widget _followingPage() => RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 90), children: [
    _hero('Your circle, your feed.', 'The latest videos from creators you follow.', Icons.people_alt_outlined),
    FutureBuilder<List<Map<String, dynamic>>>(future: _following, builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const _GridSkeleton();
      if (snap.hasError) return _EmptyState(icon: Icons.cloud_off_rounded, title: 'Following feed unavailable', detail: 'Pull down to retry.');
      return _videoGrid(snap.data ?? [], empty: 'Follow creators to see their videos here.');
    }),
  ]));

  Widget _scholarPage() => const ScholarScreen();

  Widget _livePage() => RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.fromLTRB(18, 22, 18, 90), children: [
    _hero('VYRA Live', 'Teach, learn and meet people in real time.', Icons.sensors_rounded),
    const SizedBox(height: 20),
    const LiveLobbyWidget(),
  ]));

  Widget _hero(String title, String subtitle, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [colors.primary, Color.lerp(colors.primary, colors.tertiary, .58)!])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: Colors.white, size: 27), const SizedBox(height: 15),
        Text(title, softWrap: true, maxLines: 3, overflow: TextOverflow.visible, style: const TextStyle(color: Colors.white, fontSize: 21, height: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 7), Text(subtitle, softWrap: true, style: const TextStyle(color: Colors.white, height: 1.35)),
      ]));
  }

  Widget _searchBox(String hint) => TextField(controller: _search, textInputAction: TextInputAction.search,
    decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _search.clear, icon: const Icon(Icons.close_rounded))));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Row(children: [
        Text('VYRA', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 2)),
        const Spacer(), IconButton(tooltip: 'Refresh', onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
      ])),
      Material(color: colors.surface, child: TabBar(controller: _tabs, isScrollable: true, tabAlignment: TabAlignment.start,
        labelColor: colors.primary, unselectedLabelColor: colors.onSurfaceVariant, indicatorColor: colors.primary,
        tabs: const [
          Tab(icon: Icon(Icons.auto_awesome_rounded), text: 'For You'),
          Tab(icon: Icon(Icons.explore_outlined), text: 'Discover'),
          Tab(icon: Icon(Icons.school_outlined), text: 'Scholar'),
          Tab(icon: Icon(Icons.sensors_rounded), text: 'Live'),
          Tab(icon: Icon(Icons.people_outline_rounded), text: 'Following'),
        ])),
      Expanded(child: TabBarView(controller: _tabs, children: [_forYou(), _discover(), _scholarPage(), _livePage(), _followingPage()])),
    ]);
  }
}

class _CreatorTile extends StatelessWidget {
  const _CreatorTile({required this.creator, required this.onFollow});
  final Map<String, dynamic> creator;
  final VoidCallback onFollow;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatar = creator['avatar_url'] as String?;
    final name = (creator['display_name'] as String?)?.trim();
    final username = (creator['username'] as String?)?.trim();
    return Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(17), border: Border.all(color: colors.outlineVariant.withValues(alpha: .4))),
      child: Row(children: [
        CircleAvatar(radius: 23, backgroundImage: avatar?.isNotEmpty == true ? NetworkImage(avatar!) : null,
          child: avatar?.isNotEmpty == true ? null : Text((name?.isNotEmpty == true ? name![0] : 'V').toUpperCase())),
        const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name?.isNotEmpty == true ? name! : 'VYRA creator', style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(username?.isNotEmpty == true ? '@' + username! : 'Creator', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
        ])),
        OutlinedButton(onPressed: onFollow, child: Text(creator['is_following'] == true ? 'Following' : 'Follow')),
      ]));
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.detail});
  final IconData icon; final String title; final String detail;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18), child: Column(children: [
      Container(width: 68, height: 68, decoration: BoxDecoration(color: colors.primaryContainer, shape: BoxShape.circle),
        child: Icon(icon, size: 32, color: colors.primary)),
      const SizedBox(height: 12), Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 5), Text(detail, textAlign: TextAlign.center, style: TextStyle(color: colors.onSurfaceVariant)),
    ]));
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();
  @override
  Widget build(BuildContext context) => GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.only(top: 12),
    itemCount: 6, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 9, mainAxisSpacing: 9, childAspectRatio: .78),
    itemBuilder: (_, __) => Container(decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10))));
}

class _CreatorSkeleton extends StatelessWidget {
  const _CreatorSkeleton();
  @override
  Widget build(BuildContext context) => Column(children: List.generate(3, (_) => Container(height: 68, margin: const EdgeInsets.only(bottom: 9),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)))));
}

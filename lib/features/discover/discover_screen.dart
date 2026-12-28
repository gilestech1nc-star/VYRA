import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _client = Supabase.instance.client;
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _creators;
  String _topic = 'All';

  static const _topics = [
    ('All', Icons.grid_view_rounded),
    ('Creative', Icons.palette_outlined),
    ('Technology', Icons.memory_rounded),
    ('Learning', Icons.lightbulb_outline_rounded),
    ('Culture', Icons.public_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _creators = _loadCreators();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCreators() async {
    final rows = await _client
        .from('profiles')
        .select('id, username, display_name, avatar_url, bio, created_at')
        .order('created_at', ascending: false)
        .limit(60);
    final creators = List<Map<String, dynamic>>.from(rows);
    final user = _client.auth.currentUser;
    if (user == null) return creators;
    final follows = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', user.id);
    final followedIds = follows.map((row) => row['following_id'] as String).toSet();
    return creators.map((creator) => {
      ...creator,
      'is_following': followedIds.contains(creator['id']),
    }).toList();
  }

  Future<void> _refresh() async {
    final next = _loadCreators();
    setState(() => _creators = next);
    await next;
  }

  Future<void> _follow(Map<String, dynamic> creator) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => const AuthScreen(),
      );
      return;
    }
    final creatorId = creator['id'] as String;
    if (creatorId == user.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This is your profile.')),
      );
      return;
    }
    try {
      final existing = await _client
          .from('follows')
          .select('follower_id')
          .eq('follower_id', user.id)
          .eq('following_id', creatorId)
          .maybeSingle();
      if (existing == null) {
        await _client.from('follows').insert({
          'follower_id': user.id,
          'following_id': creatorId,
        });
      } else {
        await _client
            .from('follows')
            .delete()
            .eq('follower_id', user.id)
            .eq('following_id', creatorId);
      }
      if (mounted) setState(() => _creators = _loadCreators());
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
    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            pinned: true,
            title: const Text(
              'Discover',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh creators',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
              const SizedBox(width: 8),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  'Find your next inspiration.',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.6,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Explore people, ideas and communities across VYRA.',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search creators',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: _search.clear,
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _topics.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final topic = _topics[index];
                      final selected = _topic == topic.$1;
                      return ChoiceChip(
                        selected: selected,
                        avatar: Icon(topic.$2, size: 17),
                        label: Text(topic.$1),
                        onSelected: (_) => setState(() => _topic = topic.$1),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      colors: [
                        colors.primary,
                        Color.lerp(colors.primary, colors.tertiary, .62)!,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'A world of ideas, one discovery at a time.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          height: 1.2,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'Meet creators and explore what the community is sharing.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .9),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Text(
                      'Creators to discover',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    const Spacer(),
                    Text(
                      'COMMUNITY',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: colors.primary,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ]),
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _creators,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return SliverToBoxAdapter(
                  child: _DiscoverMessage(
                    icon: Icons.cloud_off_rounded,
                    title: 'Creators are taking a moment',
                    detail: 'Pull down to refresh and try again.',
                  ),
                );
              }
              final query = _search.text.trim().toLowerCase();
              final userId = _client.auth.currentUser?.id;
              final creators = (snapshot.data ?? []).where((creator) {
                if (userId != null && creator['id'] == userId) return false;
                final name =
                    (creator['display_name'] as String? ?? '').toLowerCase();
                final username =
                    (creator['username'] as String? ?? '').toLowerCase();
                final bio = (creator['bio'] as String? ?? '').toLowerCase();
                return query.isEmpty ||
                    name.contains(query) ||
                    username.contains(query) ||
                    bio.contains(query);
              }).toList();
              if (creators.isEmpty) {
                return SliverToBoxAdapter(
                  child: _DiscoverMessage(
                    icon: Icons.people_outline_rounded,
                    title: query.isEmpty
                        ? 'The creator community is growing'
                        : 'No creators found',
                    detail: query.isEmpty
                        ? 'New VYRA creators will appear here as they join.'
                        : 'Try another name or username.',
                  ),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _CreatorCard(
                      creator: creators[index],
                      onFollow: () => _follow(creators[index]),
                    ),
                    childCount: creators.length,
                  ),
                ),
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 90)),
        ],
      ),
    );
  }
}

class _CreatorCard extends StatelessWidget {
  const _CreatorCard({required this.creator, required this.onFollow});

  final Map<String, dynamic> creator;
  final VoidCallback onFollow;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = (creator['display_name'] as String?)?.trim();
    final username = (creator['username'] as String?)?.trim();
    final avatar = creator['avatar_url'] as String?;
    final bio = (creator['bio'] as String?)?.trim() ?? '';
    final title = name?.isNotEmpty == true ? name! : 'VYRA creator';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: .86),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: .42),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: colors.secondaryContainer,
            foregroundImage: avatar == null || avatar.isEmpty
                ? null
                : NetworkImage(avatar),
            child: avatar == null || avatar.isEmpty
                ? Text(
                    title.characters.first.toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                if (username?.isNotEmpty == true)
                  Text(
                    '@$username',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                if (bio.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    bio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: onFollow,
            child: const Text('Follow'),
          ),
        ],
      ),
    );
  }
}

class _DiscoverMessage extends StatelessWidget {
  const _DiscoverMessage({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 35, 28, 45),
      child: Column(
        children: [
          Icon(icon, size: 38, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

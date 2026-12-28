import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../messaging/inbox_screen.dart';
import '../settings/settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with SingleTickerProviderStateMixin {
  final _db = Supabase.instance.client;
  late Future<Map<String, dynamic>> _future;
  late final TabController _tabs;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _future = _load();
  }
  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<Map<String, dynamic>> _load() async {
    final user = _db.auth.currentUser;
    if (user == null) throw const AuthException('Sign in to view your profile.');
    final data = await Future.wait<dynamic>([
      _db.from('profiles').select('id, username, display_name, avatar_url, bio').eq('id', user.id).single(),
      _db.from('posts').select('id, media_url, body, created_at').eq('author_id', user.id).order('created_at', ascending: false).limit(100),
      _db.from('follows').select('follower_id').eq('following_id', user.id),
      _db.from('follows').select('following_id').eq('follower_id', user.id),
    ]).timeout(const Duration(seconds: 20));
    final posts = List<Map<String, dynamic>>.from(data[1] as List);
    return {...Map<String, dynamic>.from(data[0] as Map), 'posts': posts,
      'post_count': posts.length, 'follower_count': (data[2] as List).length,
      'following_count': (data[3] as List).length};
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    try { await next; } catch (_) {}
  }

  String _error(Object? error) {
    final value = (error ?? '').toString().toLowerCase();
    if (value.contains('socket') || value.contains('host lookup') || value.contains('network') || value.contains('timeout')) {
      return 'No internet connection. Check your connection and try again.';
    }
    if (error is PostgrestException) return error.message;
    return 'Something went wrong. Please try again.';
  }

  Future<void> _edit(Map<String, dynamic> p) async {
    final name = TextEditingController(text: p['display_name'] as String? ?? '');
    final username = TextEditingController(text: p['username'] as String? ?? '');
    final bio = TextEditingController(text: p['bio'] as String? ?? '');
    final key = GlobalKey<FormState>();
    final save = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Edit profile'),
      content: Form(key: key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: name, maxLength: 60, decoration: const InputDecoration(labelText: 'Display name'),
          validator: (v) => v == null || v.trim().length < 2 ? 'Enter at least 2 characters.' : null),
        TextFormField(controller: username, maxLength: 24, decoration: const InputDecoration(labelText: 'Username', prefixText: '@')),
        TextFormField(controller: bio, maxLength: 160, maxLines: 3, decoration: const InputDecoration(labelText: 'Bio')),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(c, true); }, child: const Text('Save')),
      ],
    ));
    if (save == true) {
      try {
        await _db.from('profiles').update({'display_name': name.text.trim(),
          'username': username.text.trim().isEmpty ? null : username.text.trim(),
          'bio': bio.text.trim(), 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', _db.auth.currentUser!.id).timeout(const Duration(seconds: 20));
        if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated.'))); await _refresh(); }
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_error(e)))); }
    }
    name.dispose(); username.dispose(); bio.dispose();
  }

  bool _isVideo(String? url) {
    final path = Uri.tryParse(url ?? '')?.path.toLowerCase() ?? '';
    return path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.m4v') || path.endsWith('.webm');
  }

  Widget _grid(List<Map<String, dynamic>> posts, bool videos) {
    final items = posts.where((p) {
      final url = p['media_url'] as String?;
      return url != null && url.isNotEmpty && _isVideo(url) == videos;
    }).toList();
    if (items.isEmpty) return Padding(padding: const EdgeInsets.all(34), child: Column(children: [
      Icon(videos ? Icons.movie_outlined : Icons.photo_library_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 12),
      Text(videos ? 'No videos yet' : 'No posts yet', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6), const Text('Share your first moment with the VYRA community.', textAlign: TextAlign.center),
    ]));
    return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.only(top: 3, bottom: 24),
      itemCount: items.length, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 3, mainAxisSpacing: 3),
      itemBuilder: (c, i) {
        final url = items[i]['media_url'] as String;
        return Stack(fit: StackFit.expand, children: [
          ColoredBox(color: Theme.of(c).colorScheme.surfaceContainerHighest),
          if (!_isVideo(url)) Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined))),
          if (_isVideo(url)) const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 36)),
        ]);
      });
  }

  Widget _skeleton() {
    final shade = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ListView(padding: const EdgeInsets.all(18), children: [
      Container(height: 140, decoration: BoxDecoration(color: shade, borderRadius: BorderRadius.circular(22))),
      const SizedBox(height: 18), Center(child: CircleAvatar(radius: 42, backgroundColor: shade)),
      const SizedBox(height: 18), Center(child: Container(width: 150, height: 16, color: shade)),
      const SizedBox(height: 22), Container(height: 50, decoration: BoxDecoration(color: shade, borderRadius: BorderRadius.circular(14))),
      const SizedBox(height: 18), GridView.count(crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 4, mainAxisSpacing: 4, children: List.generate(6, (_) => Container(color: shade))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [IconButton(tooltip: 'Settings', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          icon: const Icon(Icons.settings_outlined))]),
      body: RefreshIndicator(onRefresh: _refresh, child: FutureBuilder<Map<String, dynamic>>(future: _future, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return _skeleton();
        if (snapshot.hasError || !snapshot.hasData) return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(28), children: [
          const SizedBox(height: 90), Icon(Icons.cloud_off_rounded, size: 46, color: colors.primary),
          const SizedBox(height: 14), const Text('Your profile could not load.', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8), Text(_error(snapshot.error), textAlign: TextAlign.center),
          const SizedBox(height: 16), FilledButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Retry')),
        ]);
        final p = snapshot.data!;
        final posts = List<Map<String, dynamic>>.from(p['posts'] as List);
        final n = (p['display_name'] as String?)?.trim();
        final username = (p['username'] as String?)?.trim();
        final bio = (p['bio'] as String?)?.trim() ?? '';
        final title = n?.isNotEmpty == true ? n! : 'VYRA member';
        final avatar = p['avatar_url'] as String?;
        return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 28), children: [
          Container(height: 140, decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF24113D), Color(0xFF5540A4), Color(0xFFDB4B9A)])),
            child: const Align(alignment: Alignment.bottomLeft, child: Padding(padding: EdgeInsets.all(18),
              child: Text('YOUR VYRA SPACE', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 10))))),
          Transform.translate(offset: const Offset(0, -40), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(radius: 47, backgroundColor: colors.primaryContainer,
                foregroundImage: avatar == null || avatar.isEmpty ? null : NetworkImage(avatar),
                child: avatar == null || avatar.isEmpty ? Text(title.characters.first.toUpperCase(), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)) : null),
              const SizedBox(height: 10), Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              if (username?.isNotEmpty == true) Text('@' + username!, style: TextStyle(color: colors.onSurfaceVariant)),
              if (bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(bio)),
              const SizedBox(height: 16),
              Row(children: [
                _Stat(p['post_count'].toString(), 'Posts'),
                _Stat(p['follower_count'].toString(), 'Followers', onTap: () => _people('Followers', 'follower_id', 'following_id')),
                _Stat(p['following_count'].toString(), 'Following', onTap: () => _people('Following', 'following_id', 'follower_id')),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: FilledButton.icon(onPressed: () => _edit(p), icon: const Icon(Icons.edit_rounded, size: 18), label: const Text('Edit profile'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: username?.isNotEmpty == true ? 'Find me on VYRA: @' + username! : 'Find me on VYRA'));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile details copied.')));
                }, icon: const Icon(Icons.share_outlined, size: 18), label: const Text('Share'))),
                const SizedBox(width: 8),
                IconButton.filledTonal(tooltip: 'Messages', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InboxScreen())),
                  icon: const Icon(Icons.chat_bubble_outline_rounded)),
              ]),
            ]))),
          Transform.translate(offset: const Offset(0, -26), child: Column(children: [
            TabBar(controller: _tabs, labelColor: colors.primary, unselectedLabelColor: colors.onSurfaceVariant,
              tabs: const [Tab(icon: Icon(Icons.grid_on_rounded), text: 'Posts'), Tab(icon: Icon(Icons.video_library_outlined), text: 'Videos')]),
            AnimatedBuilder(animation: _tabs, builder: (c, _) => _grid(posts, _tabs.index == 1)),
          ])),
        ]);
      })),
    );
  }

  Future<void> _people(String title, String column, String filter) async {
    final user = _db.auth.currentUser;
    if (user == null) return;
    try {
      final rows = await _db.from('follows').select(column).eq(filter, user.id);
      final ids = rows.map((r) => r[column] as String?).whereType<String>().toList();
      final people = ids.isEmpty ? <dynamic>[] : await _db.from('profiles').select('display_name, username, avatar_url').inFilter('id', ids);
      if (!mounted) return;
      await showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (c) => SafeArea(
        child: SizedBox(height: 420, child: Column(children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(title, style: Theme.of(c).textTheme.titleLarge)),
          Expanded(child: people.isEmpty ? const Center(child: Text('No one here yet.')) : ListView(children: people.map<Widget>((p) {
            final name = (p['display_name'] as String?)?.trim();
            final handle = (p['username'] as String?)?.trim();
            final image = p['avatar_url'] as String?;
            return ListTile(leading: CircleAvatar(backgroundImage: image == null || image.isEmpty ? null : NetworkImage(image),
              child: image == null || image.isEmpty ? Text((name?.isNotEmpty == true ? name! : 'V')[0]) : null),
              title: Text(name?.isNotEmpty == true ? name! : 'VYRA member'),
              subtitle: Text(handle?.isNotEmpty == true ? '@' + handle! : 'VYRA member'));
          }).toList())),
        ])),
      ));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_error(e)))); }
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.onTap});
  final String value, label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 3), Text(label, style: Theme.of(context).textTheme.labelMedium),
    ]))));
}

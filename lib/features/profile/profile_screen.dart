import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _client = Supabase.instance.client;
  late Future<Map<String, dynamic>> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _loadProfile();
  }

  Future<Map<String, dynamic>> _loadProfile() async {
    final user = _client.auth.currentUser!;
    final profile = await _client
        .from('profiles')
        .select('id, username, display_name, avatar_url, bio, created_at')
        .eq('id', user.id)
        .single();
    final posts = await _client
        .from('posts')
        .select('id')
        .eq('author_id', user.id);
    final followers = await _client
        .from('follows')
        .select('follower_id')
        .eq('following_id', user.id);
    final following = await _client
        .from('follows')
        .select('following_id')
        .eq('follower_id', user.id);
    return {
      ...Map<String, dynamic>.from(profile),
      'post_count': posts.length,
      'follower_count': followers.length,
      'following_count': following.length,
    };
  }

  Future<void> _refresh() async {
    final next = _loadProfile();
    setState(() => _profile = next);
    await next;
  }

  Future<void> _editProfile(Map<String, dynamic> profile) async {
    final name = TextEditingController(text: profile['display_name'] as String? ?? '');
    final username = TextEditingController(text: profile['username'] as String? ?? '');
    final bio = TextEditingController(text: profile['bio'] as String? ?? '');
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit profile'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Display name'),
                  validator: (value) => value == null || value.trim().length < 2
                      ? 'Enter at least 2 characters.'
                      : null,
                ),
                TextFormField(
                  controller: username,
                  maxLength: 24,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixText: '@',
                    helperText: '3–24 letters, numbers, underscores or dots.',
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return null;
                    return RegExp(r'^[a-zA-Z0-9_.]{3,24}$').hasMatch(v)
                        ? null
                        : 'Use 3–24 valid characters.';
                  },
                ),
                TextFormField(
                  controller: bio,
                  maxLength: 160,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Bio'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == true) {
      try {
        await _client.from('profiles').update({
          'display_name': name.text.trim(),
          'username': username.text.trim().isEmpty ? null : username.text.trim(),
          'bio': bio.text.trim(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', _client.auth.currentUser!.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile updated.')),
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
    username.dispose();
    bio.dispose();
  }

  Future<void> _signOut() async {
    await _client.auth.signOut();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your profile', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<Map<String, dynamic>>(
          future: _profile,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Center(child: Text('Your profile could not load. Pull to retry.')),
                ],
              );
            }
            final profile = snapshot.data!;
            final name = (profile['display_name'] as String?)?.trim();
            final username = (profile['username'] as String?)?.trim();
            final bio = (profile['bio'] as String?)?.trim() ?? '';
            final title = name?.isNotEmpty == true ? name! : 'VYRA member';
            final avatar = profile['avatar_url'] as String?;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 40),
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: colors.primaryContainer,
                    foregroundImage: avatar == null || avatar.isEmpty
                        ? null
                        : NetworkImage(avatar),
                    child: avatar == null || avatar.isEmpty
                        ? Text(
                            title.characters.first.toUpperCase(),
                            style: TextStyle(
                              color: colors.onPrimaryContainer,
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
                if (username?.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    '@$username',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ],
                if (bio.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(bio, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Stat(value: profile['post_count'].toString(), label: 'Posts'),
                    _Stat(value: profile['follower_count'].toString(), label: 'Followers'),
                    _Stat(value: profile['following_count'].toString(), label: 'Following'),
                  ],
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: () => _editProfile(profile),
                  icon: const Icon(Icons.edit_rounded),
                  label: const Text('Edit profile'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      );
}

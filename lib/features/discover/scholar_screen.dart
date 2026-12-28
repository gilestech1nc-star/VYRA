import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../learn/learn_screen.dart';
import '../live/live_lobby_widget.dart';

class ScholarScreen extends StatefulWidget {
  const ScholarScreen({super.key});
  @override
  State<ScholarScreen> createState() => _ScholarScreenState();
}

class _ScholarScreenState extends State<ScholarScreen> {
  final _db = Supabase.instance.client;
  final _search = TextEditingController();
  static const _categories = <_Category>[
    _Category('All', Icons.apps_rounded),
    _Category('Coding', Icons.code_rounded),
    _Category('Design', Icons.palette_outlined),
    _Category('Business', Icons.business_center_outlined),
    _Category('School', Icons.school_outlined),
    _Category('Languages', Icons.translate_rounded),
    _Category('Money', Icons.account_balance_wallet_outlined),
    _Category('Tech', Icons.memory_rounded),
    _Category('Exams/WASSCE', Icons.assignment_outlined),
    _Category('Music', Icons.music_note_rounded),
    _Category('Health', Icons.health_and_safety_outlined),
  ];
  String _category = 'All';
  late Future<_ScholarData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _search.addListener(() { if (mounted) setState(() {}); });
  }

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<_ScholarData> _load() async {
    final raw = await _db.from('scholar_lessons')
      .select('id, creator_id, title, description, category, video_url, thumbnail_url, duration_seconds, level, access_type, views_count, created_at, profiles!scholar_lessons_creator_id_fkey(display_name, username, avatar_url)')
      .eq('is_published', true).order('views_count', ascending: false).order('created_at', ascending: false).limit(100)
      .timeout(const Duration(seconds: 20));
    final lessons = List<Map<String, dynamic>>.from(raw);
    final user = _db.auth.currentUser;
    if (user == null) return _ScholarData(lessons, {}, {}, {}, {});
    final results = await Future.wait([
      _db.from('scholar_saves').select('lesson_id').eq('user_id', user.id),
      _db.from('scholar_progress').select('lesson_id,watched_seconds').eq('user_id', user.id).gt('watched_seconds', 0),
      _db.from('lesson_likes').select('lesson_id').eq('user_id', user.id),
      _db.from('follows').select('following_id').eq('follower_id', user.id),
    ]);
    return _ScholarData(
      lessons,
      (results[0] as List).map((r) => r['lesson_id'] as String).toSet(),
      {for (final r in results[1] as List) r['lesson_id'] as String: r['watched_seconds'] as int},
      (results[2] as List).map((r) => r['lesson_id'] as String).toSet(),
      (results[3] as List).map((r) => r['following_id'] as String).toSet(),
    );
  }

  Future<void> _refresh() async {
    final next = _load();
    if (mounted) setState(() => _future = next);
    await next;
  }

  void _openLesson(List<Map<String, dynamic>> lessons, int index) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
      _ScholarLessonScreen(lessons: lessons, initialIndex: index)));
  }

  Future<void> _toggleFollow(String creatorId, bool following) async {
    final user = _db.auth.currentUser;
    if (user == null) {
      _message('Sign in to follow teachers.');
      return;
    }
    if (creatorId == user.id) return;
    try {
      if (following) {
        await _db.from('follows').delete().eq('follower_id', user.id).eq('following_id', creatorId);
      } else {
        await _db.from('follows').insert({'follower_id': user.id, 'following_id': creatorId});
      }
      await _refresh();
    } catch (_) { _message('We could not update your following list. Please try again.'); }
  }

  Future<void> _toggleSave(String id, bool saved) async {
    final user = _db.auth.currentUser;
    if (user == null) { _message('Sign in to save lessons.'); return; }
    try {
      if (saved) {
        await _db.from('scholar_saves').delete().eq('user_id', user.id).eq('lesson_id', id);
      } else {
        await _db.from('scholar_saves').insert({'user_id': user.id, 'lesson_id': id});
      }
      await _refresh();
    } catch (_) { _message('We could not update saved lessons. Please try again.'); }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _uploadLesson() async {
    final user = _db.auth.currentUser;
    if (user == null) { _message('Sign in to upload a lesson.'); return; }
    final title = TextEditingController();
    final description = TextEditingController();
    String category = 'Coding', level = 'Beginner';
    XFile? video, thumbnail;
    bool busy = false;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(sheetContext).bottom + 22),
          child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text('Upload a lesson', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              const Text('Share something useful with the VYRA learning community.'),
              const SizedBox(height: 16),
              TextField(controller: title, maxLength: 140, decoration: const InputDecoration(labelText: 'Lesson title')),
              TextField(controller: description, maxLines: 3, maxLength: 1200, decoration: const InputDecoration(labelText: 'Description')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'Category'),
                items: _categories.where((c) => c.name != 'All').map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
                onChanged: busy ? null : (v) => setSheet(() => category = v ?? category)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(value: level, decoration: const InputDecoration(labelText: 'Level'),
                items: const ['Beginner','Intermediate','Advanced'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                onChanged: busy ? null : (v) => setSheet(() => level = v ?? level)),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: busy ? null : () async {
                final picked = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 30));
                if (picked != null) setSheet(() => video = picked);
              }, icon: const Icon(Icons.video_library_outlined), label: Text(video == null ? 'Choose lesson video' : video!.name)),
              OutlinedButton.icon(onPressed: busy ? null : () async {
                final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: 1800);
                if (picked != null) setSheet(() => thumbnail = picked);
              }, icon: const Icon(Icons.image_outlined), label: Text(thumbnail == null ? 'Choose thumbnail (optional)' : thumbnail!.name)),
              const SizedBox(height: 14),
              FilledButton.icon(onPressed: busy ? null : () async {
                if (title.text.trim().length < 3 || video == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add a title and choose a lesson video first.')));
                  return;
                }
                setSheet(() => busy = true);
                try {
                  final videoSize = await video!.length();
                  if (videoSize > 100 * 1024 * 1024) {
                    setSheet(() => busy = false);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lesson videos must be 100 MB or smaller.')));
                    return;
                  }
                  if (thumbnail != null && await thumbnail!.length() > 15 * 1024 * 1024) {
                    setSheet(() => busy = false);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thumbnails must be 15 MB or smaller.')));
                    return;
                  }
                  var durationSeconds = 0;
                  final metadataController = VideoPlayerController.file(File(video!.path));
                  try {
                    await metadataController.initialize().timeout(const Duration(seconds: 20));
                    durationSeconds = metadataController.value.duration.inSeconds;
                  } finally {
                    await metadataController.dispose();
                  }
                  final stamp = DateTime.now().microsecondsSinceEpoch;
                  final videoExt = video!.name.split('.').last.toLowerCase();
                  final videoPath = '${user.id}/lessons/$stamp.$videoExt';
                  await _db.storage.from('scholar-media').uploadBinary(videoPath, await video!.readAsBytes(),
                    fileOptions: FileOptions(contentType: _videoMime(videoExt), upsert: false));
                  final videoUrl = _db.storage.from('scholar-media').getPublicUrl(videoPath);
                  String? thumbUrl;
                  if (thumbnail != null) {
                    final ext = thumbnail!.name.split('.').last.toLowerCase();
                    final path = '${user.id}/thumbnails/$stamp.$ext';
                    await _db.storage.from('scholar-media').uploadBinary(path, await thumbnail!.readAsBytes(),
                      fileOptions: FileOptions(contentType: _imageMime(ext), upsert: false));
                    thumbUrl = _db.storage.from('scholar-media').getPublicUrl(path);
                  }
                  await _db.from('scholar_lessons').insert({
                    'creator_id': user.id, 'title': title.text.trim(), 'description': description.text.trim(),
                    'category': category, 'video_url': videoUrl, 'thumbnail_url': thumbUrl,
                    'level': level, 'access_type': 'Free', 'duration_seconds': durationSeconds, 'is_published': true,
                  });
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  await _refresh();
                  _message('Your lesson is published.');
                } catch (_) {
                  setSheet(() => busy = false);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('We could not upload your lesson. Check your connection and try again.')));
                }
              }, icon: busy ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white)) : const Icon(Icons.cloud_upload_outlined),
                label: Text(busy ? 'Uploading…' : 'Publish lesson')),
            ],
          )),
        ),
      ),
    );
    title.dispose(); description.dispose();
  }

  String _videoMime(String ext) => switch (ext) {
    'mov' => 'video/quicktime', 'webm' => 'video/webm', _ => 'video/mp4'
  };
  String _imageMime(String ext) => switch (ext) {
    'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg'
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(onRefresh: _refresh, child: FutureBuilder<_ScholarData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return ListView(padding: const EdgeInsets.all(18), children: [
            _hero(colors), const SizedBox(height: 24), const Center(child: CircularProgressIndicator()),
          ]);
        }
        if (snapshot.hasError) return ListView(padding: const EdgeInsets.all(18), children: [
          _hero(colors), const SizedBox(height: 18),
          _EmptyState(onUpload: _uploadLesson, onRetry: _refresh),
          const SizedBox(height: 10), OutlinedButton(onPressed: _refresh, child: const Text('Retry')),
        ]);
        final data = snapshot.data ?? _ScholarData([], {}, {}, {}, {});
        final query = _search.text.trim().toLowerCase();
        final filtered = data.lessons.where((l) {
          final cat = _category == 'All' || l['category'] == _category;
          final creator = l['profiles'] as Map<String, dynamic>?;
          final haystack = '${l['title']} ${l['description']} ${creator?['display_name']} ${creator?['username']}'.toLowerCase();
          return cat && (query.isEmpty || haystack.contains(query));
        }).toList();
        final continuing = filtered.where((l) => data.progress.containsKey(l['id'])).toList();
        final creators = <String, Map<String, dynamic>>{};
        for (final l in data.lessons) {
          final id = l['creator_id'] as String;
          final p = l['profiles'] as Map<String, dynamic>?;
          if (p != null && id != _db.auth.currentUser?.id) creators[id] = p;
        }
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
          _hero(colors),
          const SizedBox(height: 14),
          TextField(controller: _search, textInputAction: TextInputAction.search,
            decoration: InputDecoration(hintText: 'Search lessons, teachers, topics', prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _search.clear, icon: const Icon(Icons.close_rounded)))),
          const SizedBox(height: 13),
          SizedBox(height: 74, child: ListView(scrollDirection: Axis.horizontal, children: _categories.map((c) =>
            Padding(padding: const EdgeInsets.only(right: 9), child: _CategoryChip(category: c, selected: _category == c.name,
              onTap: () => setState(() => _category = c.name)))).toList())),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text('Live classrooms', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
            TextButton.icon(onPressed: _uploadLesson, icon: const Icon(Icons.add_rounded), label: const Text('Upload lesson')),
          ]),
          const LiveLobbyWidget(compact: true),
          if (continuing.isNotEmpty) ...[
            const SizedBox(height: 22), _sectionTitle(context, 'Continue learning', Icons.play_circle_outline_rounded),
            ...continuing.take(3).map((l) => _ContinueCard(lesson: l, watched: data.progress[l['id']] ?? 0,
              onTap: () => _openLesson(filtered, filtered.indexOf(l)))),
          ],
          const SizedBox(height: 22),
          _sectionTitle(context, 'Popular lessons', Icons.local_fire_department_outlined),
          if (filtered.isEmpty)
            _EmptyState(onUpload: _uploadLesson, onRetry: _refresh)
          else
            GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .70),
              itemBuilder: (context, index) => _LessonCard(
                lesson: filtered[index], saved: data.saved.contains(filtered[index]['id']),
                onTap: () => _openLesson(filtered, index),
                onSave: () => _toggleSave(filtered[index]['id'] as String, data.saved.contains(filtered[index]['id'])))),
          if (creators.isNotEmpty) ...[
            const SizedBox(height: 24), _sectionTitle(context, 'Teachers to follow', Icons.school_outlined),
            ...creators.entries.take(8).map((entry) => _TeacherTile(
              id: entry.key, profile: entry.value, following: data.following.contains(entry.key),
              onFollow: () => _toggleFollow(entry.key, data.following.contains(entry.key)))),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LearnScreen())),
            icon: const Icon(Icons.groups_2_outlined), label: const Text('Open your classrooms')),
        ]);
      },
    ));
  }

  Widget _hero(ColorScheme colors) => Container(
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(24),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [colors.primary, Color.lerp(colors.primary, colors.tertiary, .62)!])),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.school_rounded, color: Colors.white, size: 30), const SizedBox(height: 12),
      const Text('Scholar', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
      const SizedBox(height: 5),
      const Text('Learn something today. Build skills with people who love to teach.',
        style: TextStyle(color: Colors.white, height: 1.35)),
      const SizedBox(height: 14),
      Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
        onPressed: _uploadLesson,
        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: colors.primary),
        icon: const Icon(Icons.cloud_upload_outlined), label: const Text('Upload lesson'),
      )),
    ]),
  );

  Widget _sectionTitle(BuildContext context, String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 11), child: Row(children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 8),
      Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
    ]),
  );
}

class _Category {
  const _Category(this.name, this.icon);
  final String name;
  final IconData icon;
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category, required this.selected, required this.onTap});
  final _Category category; final bool selected; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(16), child: AnimatedContainer(
      duration: const Duration(milliseconds: 180), width: 72, padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
      decoration: BoxDecoration(color: selected ? c.primaryContainer : c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16), border: Border.all(color: selected ? c.primary : c.outlineVariant.withValues(alpha:.45))),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(category.icon, size: 20, color: selected ? c.primary : c.onSurfaceVariant),
        const SizedBox(height: 5), Text(category.name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: selected ? c.primary : c.onSurfaceVariant)),
      ]),
    ));
  }
}

class _ScholarData {
  _ScholarData(this.lessons, this.saved, this.progress, this.liked, this.following);
  final List<Map<String,dynamic>> lessons;
  final Set<String> saved, liked, following;
  final Map<String,int> progress;
}

class _LessonCard extends StatelessWidget {
  const _LessonCard({required this.lesson, required this.saved, required this.onTap, required this.onSave});
  final Map<String,dynamic> lesson; final bool saved; final VoidCallback onTap, onSave;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final thumb = lesson['thumbnail_url'] as String?;
    final profile = lesson['profiles'] as Map<String,dynamic>?;
    final duration = (lesson['duration_seconds'] as int? ?? 0);
    return Material(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(18), clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Stack(fit: StackFit.expand, children: [
          if (thumb?.isNotEmpty == true) Image.network(thumb!, fit: BoxFit.cover,
            errorBuilder: (_,__,___) => _thumbPlaceholder(c)) else _thumbPlaceholder(c),
          Positioned(left: 8, top: 8, child: _smallBadge(lesson['level'] as String? ?? 'Beginner', c.primary)),
          Positioned(right: 8, top: 8, child: _smallBadge(lesson['access_type'] as String? ?? 'Free', Colors.black87)),
          Positioned(right: 8, bottom: 8, child: _smallBadge(duration > 0 ? _duration(duration) : 'Video', Colors.black87)),
          const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 40)),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(10, 9, 8, 9), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(lesson['category'] as String? ?? 'Learning', maxLines: 1, style: TextStyle(color: c.primary, fontSize: 10, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(lesson['title'] as String? ?? 'Untitled lesson', maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, height: 1.15)),
          const SizedBox(height: 7),
          Row(children: [
            CircleAvatar(radius: 10, backgroundImage: (profile?['avatar_url'] as String?)?.isNotEmpty == true ? NetworkImage(profile!['avatar_url'] as String) : null,
              child: (profile?['avatar_url'] as String?)?.isNotEmpty == true ? null : const Icon(Icons.person, size: 12)),
            const SizedBox(width: 5), Expanded(child: Text((profile?['display_name'] as String?) ?? 'VYRA teacher',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: c.onSurfaceVariant))),
            IconButton(visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width:30,height:30),
              padding: EdgeInsets.zero, onPressed: onSave, icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, size: 18, color: c.primary)),
          ]),
          Text('${lesson['views_count'] ?? 0} views', style: TextStyle(fontSize: 10, color: c.onSurfaceVariant)),
        ])),
      ])),
    );
  }
  Widget _thumbPlaceholder(ColorScheme c) => Container(color: c.primaryContainer,
    child: Center(child: Icon(Icons.auto_stories_rounded, size: 38, color: c.primary)));
  Widget _smallBadge(String label, Color color) => Container(padding: const EdgeInsets.symmetric(horizontal:7,vertical:4),
    decoration: BoxDecoration(color: color.withValues(alpha:.88), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)));
  String _duration(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2,'0')}';
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.lesson, required this.watched, required this.onTap});
  final Map<String,dynamic> lesson; final int watched; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final total = lesson['duration_seconds'] as int? ?? 0;
    final progress = total > 0 ? (watched / total).clamp(0.0,1.0) : 0.15;
    final c = Theme.of(context).colorScheme;
    return Card(child: ListTile(onTap: onTap, leading: const CircleAvatar(child: Icon(Icons.play_arrow_rounded)),
      title: Text(lesson['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Padding(padding: const EdgeInsets.only(top:7), child: LinearProgressIndicator(value: progress)),
      trailing: Text('${(progress*100).round()}%', style: TextStyle(color:c.primary,fontWeight:FontWeight.w800))));
  }
}

class _TeacherTile extends StatelessWidget {
  const _TeacherTile({required this.id, required this.profile, required this.following, required this.onFollow});
  final String id; final Map<String,dynamic> profile; final bool following; final VoidCallback onFollow;
  @override
  Widget build(BuildContext context) {
    final avatar = profile['avatar_url'] as String?;
    return ListTile(contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(radius:22, backgroundImage: avatar?.isNotEmpty == true ? NetworkImage(avatar!) : null,
        child: avatar?.isNotEmpty == true ? null : const Icon(Icons.person_outline_rounded)),
      title: Text(profile['display_name'] as String? ?? 'Teacher', style: const TextStyle(fontWeight:FontWeight.w800)),
      subtitle: Text('@${profile['username'] ?? 'teacher'}'),
      trailing: OutlinedButton(onPressed:onFollow, child:Text(following?'Following':'Follow')));
  }
}

class _LiveClassPreview extends StatelessWidget {
  const _LiveClassPreview();
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18), color: c.surfaceContainerLow,
      border: Border.all(color:c.outlineVariant.withValues(alpha:.4))),
      child: Row(children: [
        Container(width:45,height:45,decoration:BoxDecoration(color:c.primaryContainer,borderRadius:BorderRadius.circular(14)),
          child:Icon(Icons.sensors_rounded,color:c.primary)),
        const SizedBox(width:12), const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Live learning rooms',style:TextStyle(fontWeight:FontWeight.w900)),
          SizedBox(height:3),Text('Live classes will appear here when a teacher starts a session.',style:TextStyle(fontSize:12)),
        ])),
        const Icon(Icons.arrow_forward_ios_rounded,size:15),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onUpload, required this.onRetry});
  final VoidCallback onUpload; final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final c=Theme.of(context).colorScheme;
    return Container(margin:const EdgeInsets.only(top:4),padding:const EdgeInsets.fromLTRB(18,22,18,20),
      decoration:BoxDecoration(color:c.surfaceContainerLow,borderRadius:BorderRadius.circular(22),
        border:Border.all(color:c.outlineVariant.withValues(alpha:.45))),
      child:Column(children:[
        Container(width:76,height:76,decoration:BoxDecoration(shape:BoxShape.circle,color:c.primaryContainer),
          child:Icon(Icons.auto_stories_rounded,size:36,color:c.primary)),
        const SizedBox(height:13),const Text('Your next big idea starts here',style:TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
        const SizedBox(height:6),Text('There are no lessons in this category yet. Be the first to share a useful lesson with the community.',
          textAlign:TextAlign.center,style:TextStyle(color:c.onSurfaceVariant,height:1.4,fontSize:12)),
        const SizedBox(height:14),FilledButton.icon(onPressed:onUpload,icon:const Icon(Icons.cloud_upload_outlined),label:const Text('Upload a lesson')),
        TextButton(onPressed:onRetry,child:const Text('Refresh lessons')),
      ]),
    );
  }
}

class _ScholarLessonScreen extends StatefulWidget {
  const _ScholarLessonScreen({required this.lessons, required this.initialIndex});
  final List<Map<String,dynamic>> lessons; final int initialIndex;
  @override
  State<_ScholarLessonScreen> createState()=>_ScholarLessonScreenState();
}

class _ScholarLessonScreenState extends State<_ScholarLessonScreen> {
  final _db=Supabase.instance.client;
  final _notes=TextEditingController();
  VideoPlayerController? _video;
  bool _loading=true,_failed=false,_liked=false,_saved=false,_notesSaving=false;
  int _index=0,_lastProgress=0;
  Map<String,dynamic> get lesson=>widget.lessons[_index];

  @override
  void initState(){super.initState();_index=widget.initialIndex;_loadLesson();}
  Future<void> _loadLesson() async {
    setState(()=>_loading=true);
    await _video?.dispose(); _video=null;
    final url=lesson['video_url'] as String?;
    final user=_db.auth.currentUser;
    try {
      if(user!=null){
        final values=await Future.wait([
          _db.from('lesson_likes').select('lesson_id').eq('user_id',user.id).eq('lesson_id',lesson['id']).maybeSingle(),
          _db.from('scholar_saves').select('lesson_id').eq('user_id',user.id).eq('lesson_id',lesson['id']).maybeSingle(),
          _db.from('scholar_notes').select('body').eq('user_id',user.id).eq('lesson_id',lesson['id']).maybeSingle(),
        ]);
        _liked=values[0]!=null; _saved=values[1]!=null; _notes.text=values[2]?['body'] as String? ?? '';
      }
      if(user!=null){await _db.rpc('increment_scholar_lesson_view',params:{'p_lesson_id':lesson['id']});}
      if(url!=null && url.isNotEmpty){
        final controller=VideoPlayerController.networkUrl(Uri.parse(url)); _video=controller;
        await controller.initialize().timeout(const Duration(seconds:25));
        controller.addListener(_onTick); await controller.play();
      }
      if(mounted)setState(()=>_loading=false);
    }catch(_){
      if(mounted)setState(()=>_loading=false);
      if(url!=null && url.isNotEmpty && _video!=null){setState(()=>_failed=true);}
    }
  }
  void _onTick(){
    final v=_video;if(v==null||!v.value.isInitialized||!v.value.isPlaying)return;
    final s=v.value.position.inSeconds;if(s>=_lastProgress+10){_lastProgress=s;_saveProgress(s);}
  }
  Future<void> _saveProgress(int seconds) async{
    final user=_db.auth.currentUser;if(user==null)return;
    try{await _db.from('scholar_progress').upsert({'user_id':user.id,'lesson_id':lesson['id'],'watched_seconds':seconds,'updated_at':DateTime.now().toUtc().toIso8601String()},onConflict:'user_id,lesson_id');}catch(_){}
  }
  Future<void> _like() async{
    final user=_db.auth.currentUser;if(user==null){_snack('Sign in to like lessons.');return;}
    try{
      if(_liked){await _db.from('lesson_likes').delete().eq('user_id',user.id).eq('lesson_id',lesson['id']);}
      else{await _db.from('lesson_likes').insert({'user_id':user.id,'lesson_id':lesson['id']});}
      setState(()=>_liked=!_liked);
    }catch(_){_snack('Could not update your like. Please retry.');}
  }
  Future<void> _save() async{
    final user=_db.auth.currentUser;if(user==null){_snack('Sign in to save lessons.');return;}
    try{
      if(_saved){await _db.from('scholar_saves').delete().eq('user_id',user.id).eq('lesson_id',lesson['id']);}
      else{await _db.from('scholar_saves').insert({'user_id':user.id,'lesson_id':lesson['id']});}
      setState(()=>_saved=!_saved);
    }catch(_){_snack('Could not update saved lessons. Please retry.');}
  }
  Future<void> _comments() async{
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,showDragHandle:true,
      builder:(ctx)=>_LessonComments(lessonId:lesson['id'] as String));
  }
  Future<void> _saveNotes() async{
    final user=_db.auth.currentUser;if(user==null){_snack('Sign in to save your notes.');return;}
    setState(()=>_notesSaving=true);
    try{
      await _db.from('scholar_notes').upsert({'user_id':user.id,'lesson_id':lesson['id'],'body':_notes.text,'updated_at':DateTime.now().toUtc().toIso8601String()},onConflict:'user_id,lesson_id');
      _snack('Your notes are saved.');
    }catch(_){_snack('Could not save notes. Please try again.');}
    finally{if(mounted)setState(()=>_notesSaving=false);}
  }
  void _snack(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> _next() async{if(_index+1>=widget.lessons.length)return;_index++;_lastProgress=0;_notes.clear();await _loadLesson();}
  @override
  void dispose(){_video?.removeListener(_onTick);_video?.dispose();_notes.dispose();super.dispose();}
  @override
  Widget build(BuildContext context){
    final c=Theme.of(context).colorScheme;final v=_video;final p=lesson['profiles'] as Map<String,dynamic>?;
    return Scaffold(appBar:AppBar(title:const Text('Lesson'),actions:[
      IconButton(onPressed:()=>Share.share('${lesson['title']} on VYRA Scholar'),icon:const Icon(Icons.share_outlined)),
      IconButton(onPressed:_save,icon:Icon(_saved?Icons.bookmark:Icons.bookmark_border)),
    ]),body:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,30),children:[
      ClipRRect(borderRadius:BorderRadius.circular(18),child:AspectRatio(aspectRatio:16/9,child:Container(color:Colors.black,
        child:_loading?const Center(child:CircularProgressIndicator()):_failed?Center(child:TextButton(onPressed:_loadLesson,child:const Text('Retry video'))):
        v!=null&&v.value.isInitialized?Stack(fit:StackFit.expand,children:[VideoPlayer(v),Center(child:IconButton.filledTonal(onPressed:()=>setState(()=>v.value.isPlaying?v.pause():v.play()),icon:Icon(v.value.isPlaying?Icons.pause:Icons.play_arrow),iconSize:40)),Positioned(left:8,right:8,bottom:5,child:VideoProgressIndicator(v,allowScrubbing:true))]):const Center(child:Icon(Icons.play_circle_outline,color:Colors.white,size:50))))),
      const SizedBox(height:16),Text(lesson['title'] as String,style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w900)),
      const SizedBox(height:6),Text(lesson['description'] as String? ?? '',style:TextStyle(color:c.onSurfaceVariant)),
      const SizedBox(height:12),Row(children:[
        CircleAvatar(backgroundImage:(p?['avatar_url'] as String?)?.isNotEmpty==true?NetworkImage(p!['avatar_url'] as String):null,child:(p?['avatar_url'] as String?)?.isNotEmpty==true?null:const Icon(Icons.person)),
        const SizedBox(width:9),Expanded(child:Text(p?['display_name'] as String? ?? 'VYRA teacher',style:const TextStyle(fontWeight:FontWeight.w800))),
        Text('${lesson['views_count']??0} views',style:TextStyle(color:c.onSurfaceVariant,fontSize:12)),
      ]),
      const Divider(height:26),
      Wrap(spacing:8,children:[
        OutlinedButton.icon(onPressed:_like,icon:Icon(_liked?Icons.favorite:Icons.favorite_border,color:_liked?Colors.pink:null),label:const Text('Like')),
        OutlinedButton.icon(onPressed:_comments,icon:const Icon(Icons.mode_comment_outlined),label:const Text('Comment')),
        OutlinedButton.icon(onPressed:()=>Share.share('${lesson['title']} on VYRA Scholar'),icon:const Icon(Icons.share_outlined),label:const Text('Share')),
        OutlinedButton.icon(onPressed:_save,icon:Icon(_saved?Icons.bookmark:Icons.bookmark_border),label:const Text('Save')),
      ]),
      const SizedBox(height:18),Text('Your lesson notes',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w900)),
      const SizedBox(height:8),TextField(controller:_notes,minLines:3,maxLines:7,decoration:const InputDecoration(hintText:'Write down key ideas…',alignLabelWithHint:true)),
      const SizedBox(height:8),Align(alignment:Alignment.centerRight,child:FilledButton(onPressed:_notesSaving?null:_saveNotes,child:Text(_notesSaving?'Saving…':'Save notes'))),
      if(_index+1<widget.lessons.length)FilledButton.icon(onPressed:_next,icon:const Icon(Icons.skip_next_rounded),label:const Text('Next lesson')),
    ]));
  }
}

class _LessonComments extends StatefulWidget{
  const _LessonComments({required this.lessonId});final String lessonId;
  @override State<_LessonComments> createState()=>_LessonCommentsState();
}
class _LessonCommentsState extends State<_LessonComments>{
  final _db=Supabase.instance.client;final _text=TextEditingController();late Future<List<Map<String,dynamic>>> _future;bool _sending=false;
  @override void initState(){super.initState();_future=_load();}
  Future<List<Map<String,dynamic>>> _load()async{final r=await _db.from('lesson_comments').select('id,body,created_at,profiles!lesson_comments_author_id_fkey(display_name,username,avatar_url)').eq('lesson_id',widget.lessonId).order('created_at',ascending:false).limit(100);return List<Map<String,dynamic>>.from(r);}
  Future<void> _send()async{final u=_db.auth.currentUser;final body=_text.text.trim();if(u==null||body.isEmpty)return;setState(()=>_sending=true);try{await _db.from('lesson_comments').insert({'lesson_id':widget.lessonId,'author_id':u.id,'body':body});_text.clear();setState(()=>_future=_load());}catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not send your comment. Try again.')));}finally{if(mounted)setState(()=>_sending=false);}}
  @override void dispose(){_text.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Padding(padding:EdgeInsets.fromLTRB(16,8,16,MediaQuery.viewInsetsOf(context).bottom+16),child:Column(mainAxisSize:MainAxisSize.min,children:[
    const Text('Lesson comments',style:TextStyle(fontWeight:FontWeight.w900,fontSize:18)),const SizedBox(height:10),
    Flexible(child:FutureBuilder<List<Map<String,dynamic>>>(future:_future,builder:(context,s){if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());final rows=s.data??[];if(rows.isEmpty)return const Padding(padding:EdgeInsets.all(24),child:Text('No comments yet. Start the conversation.'));return ListView.builder(shrinkWrap:true,itemCount:rows.length,itemBuilder:(context,i){final r=rows[i];final p=r['profiles'] as Map<String,dynamic>?;return ListTile(leading:const CircleAvatar(child:Icon(Icons.person)),title:Text(p?['display_name'] as String? ?? 'Learner'),subtitle:Text(r['body'] as String));});})),
    Row(children:[Expanded(child:TextField(controller:_text,decoration:const InputDecoration(hintText:'Add a comment…'))),IconButton(onPressed:_sending?_nullSend:_send,icon:const Icon(Icons.send_rounded))]),
  ]));
  VoidCallback? get _nullSend=>null;
}

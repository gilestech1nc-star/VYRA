import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../learn/learn_screen.dart';
import '../connect/post_media.dart';
import 'package:video_player/video_player.dart';

class ScholarScreen extends StatefulWidget {
  const ScholarScreen({super.key});
  @override
  State<ScholarScreen> createState() => _ScholarScreenState();
}

class _ScholarScreenState extends State<ScholarScreen> {
  final _db = Supabase.instance.client;
  final _search = TextEditingController();
  static const _categories = ['All', 'Tech', 'Business', 'School', 'Coding', 'Money'];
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
    final lessonsRaw = await _db.from('scholar_lessons')
      .select('id, creator_id, title, description, category, video_url, thumbnail_url, duration_seconds, created_at, profiles!scholar_lessons_creator_id_fkey(display_name, username, avatar_url)')
      .eq('is_published', true).order('created_at', ascending: false).limit(80);
    final lessons = List<Map<String, dynamic>>.from(lessonsRaw);
    final user = _db.auth.currentUser;
    if (user == null) return _ScholarData(lessons, <String>{}, <String>{});
    final savedRaw = await _db.from('scholar_saves').select('lesson_id').eq('user_id', user.id);
    final progressRaw = await _db.from('scholar_progress').select('lesson_id').eq('user_id', user.id).gt('watched_seconds', 0);
    return _ScholarData(lessons, savedRaw.map((r) => r['lesson_id'] as String).toSet(),
      progressRaw.map((r) => r['lesson_id'] as String).toSet());
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  Future<void> _toggleSave(String id, bool saved) async {
    final user = _db.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in to save lessons.')));
      return;
    }
    try {
      if (saved) {
        await _db.from('scholar_saves').delete().eq('user_id', user.id).eq('lesson_id', id);
      } else {
        await _db.from('scholar_saves').insert({'user_id': user.id, 'lesson_id': id});
      }
      await _refresh();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not update saved lessons.')));
    }
  }

  void _openLesson(Map<String, dynamic> lesson) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ScholarLessonScreen(lesson: lesson)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(onRefresh: _refresh, child: FutureBuilder<_ScholarData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return ListView(padding: const EdgeInsets.all(18), children: [
          _hero(colors), const SizedBox(height: 20), const Center(child: CircularProgressIndicator()),
        ]);
        if (snapshot.hasError) return ListView(padding: const EdgeInsets.all(24), children: [
          _hero(colors), const SizedBox(height: 20),
          const _ScholarEmpty(icon: Icons.cloud_off_rounded, title: 'Scholar is taking a moment', detail: 'Check your connection and pull down to try again.'),
        ]);
        final data = snapshot.data ?? _ScholarData([], <String>{}, <String>{});
        final query = _search.text.trim().toLowerCase();
        final filtered = data.lessons.where((lesson) {
          final categoryMatch = _category == 'All' || lesson['category'] == _category;
          final title = (lesson['title'] as String? ?? '').toLowerCase();
          final description = (lesson['description'] as String? ?? '').toLowerCase();
          final creator = lesson['profiles'] as Map<String, dynamic>?;
          final username = (creator?['username'] as String? ?? '').toLowerCase();
          return categoryMatch && (query.isEmpty || title.contains(query) || description.contains(query) || username.contains(query));
        }).toList();
        final saved = filtered.where((l) => data.saved.contains(l['id'])).toList();
        final continuing = filtered.where((l) => data.progress.contains(l['id'])).toList();
        final creators = <String, Map<String, dynamic>>{};
        for (final lesson in filtered) {
          final creator = lesson['profiles'] as Map<String, dynamic>?;
          if (creator != null) creators[lesson['creator_id'] as String] = creator;
        }
        return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 96), children: [
          _hero(colors),
          const SizedBox(height: 16),
          TextField(controller: _search, textInputAction: TextInputAction.search,
            decoration: InputDecoration(hintText: 'Search courses, topics or teachers', prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty ? null : IconButton(onPressed: _search.clear, icon: const Icon(Icons.close_rounded)))),
          const SizedBox(height: 15),
          SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, children: _categories.map((category) => Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(label: Text(category), selected: _category == category, onSelected: (_) => setState(() => _category = category)),
          )).toList())),
          const SizedBox(height: 22),
          if (continuing.isNotEmpty) ...[
            _sectionTitle('Continue learning', Icons.play_circle_outline_rounded),
            ...continuing.take(3).map((l) => _lessonTile(l, data)),
            const SizedBox(height: 18),
          ],
          if (saved.isNotEmpty) ...[
            _sectionTitle('Saved lessons', Icons.bookmark_outline_rounded),
            ...saved.take(3).map((l) => _lessonTile(l, data)),
            const SizedBox(height: 18),
          ],
          _sectionTitle('Trending lessons', Icons.trending_up_rounded),
          if (filtered.isEmpty)
            const _ScholarEmpty(icon: Icons.auto_stories_rounded, title: 'Your learning feed is getting ready', detail: 'Courses and lessons will appear here as teachers publish them. Try another category or come back soon.')
          else
            ...filtered.take(12).map((l) => _lessonTile(l, data)),
          if (creators.isNotEmpty) ...[
            const SizedBox(height: 18), _sectionTitle('Creators who teach', Icons.cast_for_education_rounded),
            ...creators.entries.map((entry) {
              final p = entry.value; final avatar = p['avatar_url'] as String?;
              return ListTile(contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(backgroundImage: avatar?.isNotEmpty == true ? NetworkImage(avatar!) : null, child: avatar?.isNotEmpty == true ? null : const Icon(Icons.person)),
                title: Text((p['display_name'] as String?) ?? 'Teacher'),
                subtitle: Text('@' + ((p['username'] as String?) ?? 'teacher')),
              );
            }),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LearnScreen())),
            icon: const Icon(Icons.groups_2_outlined), label: const Text('Open your classrooms')),
        ]);
      },
    ));
  }

  Widget _hero(ColorScheme colors) => Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(24), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [colors.primary, Color.lerp(colors.primary, colors.tertiary, .6)!])),
    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.school_rounded, color: Colors.white, size: 30), SizedBox(height: 14),
      Text('Scholar by VYRA', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
      SizedBox(height: 6), Text('Learn practical skills, discover teachers and keep your progress moving.', style: TextStyle(color: Colors.white, height: 1.4)),
    ]));

  Widget _sectionTitle(String title, IconData icon) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [
    Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 8),
    Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
  ]));

  Widget _lessonTile(Map<String, dynamic> lesson, _ScholarData data) {
    final colors = Theme.of(context).colorScheme;
    final profile = lesson['profiles'] as Map<String, dynamic>?;
    final saved = data.saved.contains(lesson['id']);
    final thumbnail = lesson['thumbnail_url'] as String?;
    final video = lesson['video_url'] as String?;
    return Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(17), border: Border.all(color: colors.outlineVariant.withValues(alpha: .4))),
      child: Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(width: 82, height: 92,
          child: thumbnail?.isNotEmpty == true ? Image.network(thumbnail!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _lessonPlaceholder(colors))
            : video?.isNotEmpty == true ? PostMedia(url: video!) : _lessonPlaceholder(colors))),
        const SizedBox(width: 12),
        Expanded(child: InkWell(onTap: () => _openLesson(lesson), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((lesson['category'] as String? ?? 'Learning').toUpperCase(), style: TextStyle(color: colors.primary, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .8)),
          const SizedBox(height: 4), Text(lesson['title'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4), Text((profile?['display_name'] as String?) ?? 'VYRA teacher', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
        ]))),
        IconButton(tooltip: saved ? 'Remove saved lesson' : 'Save lesson', onPressed: () => _toggleSave(lesson['id'] as String, saved),
          icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border_rounded, color: colors.primary)),
      ]));
  }

  Widget _lessonPlaceholder(ColorScheme colors) => Container(color: colors.primaryContainer, child: Icon(Icons.play_circle_fill_rounded, color: colors.primary, size: 30));
}

class _ScholarData {
  _ScholarData(this.lessons, this.saved, this.progress);
  final List<Map<String, dynamic>> lessons;
  final Set<String> saved;
  final Set<String> progress;
}

class _ScholarLessonScreen extends StatefulWidget {
  const _ScholarLessonScreen({required this.lesson});
  final Map<String, dynamic> lesson;
  @override
  State<_ScholarLessonScreen> createState() => _ScholarLessonScreenState();
}

class _ScholarLessonScreenState extends State<_ScholarLessonScreen> {
  final _db = Supabase.instance.client;
  VideoPlayerController? _controller;
  bool _loading = true, _failed = false, _saving = false;
  int _lastSavedSecond = 0;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final url = widget.lesson['video_url'] as String?;
    if (url == null || url.isEmpty) { if (mounted) setState(() => _loading = false); return; }
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      final user = _db.auth.currentUser;
      if (user != null) {
        final progress = await _db.from('scholar_progress').select('watched_seconds')
          .eq('user_id', user.id).eq('lesson_id', widget.lesson['id'] as String).maybeSingle();
        final seconds = progress?['watched_seconds'] as int? ?? 0;
        if (seconds > 0 && seconds < controller.value.duration.inSeconds - 2) {
          await controller.seekTo(Duration(seconds: seconds));
          _lastSavedSecond = seconds;
        }
      }
      controller.addListener(_onTick);
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() { _controller = null; _loading = false; _failed = true; });
    }
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || !controller.value.isPlaying || _saving) return;
    final seconds = controller.value.position.inSeconds;
    if (seconds >= _lastSavedSecond + 10) {
      _lastSavedSecond = seconds;
      _saveProgress(seconds);
    }
  }

  Future<void> _saveProgress([int? atSecond]) async {
    final user = _db.auth.currentUser;
    final controller = _controller;
    if (user == null || controller == null || !controller.value.isInitialized) return;
    final seconds = atSecond ?? controller.value.position.inSeconds;
    if (seconds <= 0) return;
    _saving = true;
    try {
      await _db.from('scholar_progress').upsert({
        'user_id': user.id,
        'lesson_id': widget.lesson['id'],
        'watched_seconds': seconds,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,lesson_id');
    } catch (_) {} finally { _saving = false; }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      controller.removeListener(_onTick);
      _saveProgress();
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.lesson['video_url'] as String?;
    final controller = _controller;
    return Scaffold(appBar: AppBar(title: const Text('Scholar lesson')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 32), children: [
        if (video?.isNotEmpty == true) ...[
          if (_loading) const SizedBox(height: 220, child: Center(child: CircularProgressIndicator()))
          else if (_failed) Center(child: Column(children: [
            const Icon(Icons.cloud_off_rounded, size: 36), const Text('Lesson video could not load.'),
            TextButton(onPressed: () { setState(() { _loading = true; _failed = false; }); _initialize(); }, child: const Text('Retry')),
          ]))
          else if (controller != null && controller.value.isInitialized) ClipRRect(borderRadius: BorderRadius.circular(16), child: AspectRatio(
            aspectRatio: controller.value.aspectRatio, child: Stack(alignment: Alignment.center, children: [
              VideoPlayer(controller),
              IconButton.filledTonal(onPressed: () => setState(() { controller.value.isPlaying ? controller.pause() : controller.play(); }),
                iconSize: 42, icon: Icon(controller.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded)),
              Positioned(left: 8, right: 8, bottom: 4, child: VideoProgressIndicator(controller, allowScrubbing: true,
                colors: const VideoProgressColors(playedColor: Colors.pinkAccent, bufferedColor: Colors.white54, backgroundColor: Colors.white24))),
            ]))),
          const SizedBox(height: 16),
        ],
        Text(widget.lesson['title'] as String, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8), Text((widget.lesson['description'] as String?) ?? ''),
        const SizedBox(height: 12), Text('By ' + (((widget.lesson['profiles'] as Map<String, dynamic>?)?['display_name'] as String?) ?? 'VYRA teacher')),
      ])));
  }
}

class _ScholarEmpty extends StatelessWidget {
  const _ScholarEmpty({required this.icon, required this.title, required this.detail});
  final IconData icon; final String title; final String detail;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18), child: Column(children: [
    Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 12),
    Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900)),
    const SizedBox(height: 6), Text(detail, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  ]));
}

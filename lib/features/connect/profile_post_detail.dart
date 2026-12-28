import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'post_media.dart';
import 'post_events.dart';

class ProfilePostDetail extends StatefulWidget {
  const ProfilePostDetail({super.key, required this.post});
  final Map<String, dynamic> post;
  @override
  State<ProfilePostDetail> createState() => _ProfilePostDetailState();
}

class _ProfilePostDetailState extends State<ProfilePostDetail> {
  final _db = Supabase.instance.client;
  late String _body;
  bool _busy = false;
  bool get _mine => _db.auth.currentUser?.id == widget.post['author_id'];

  @override
  void initState() { super.initState(); _body = widget.post['body'] as String? ?? ''; }

  Future<void> _menu() async {
    final choice = await showModalBottomSheet<String>(context: context, showDragHandle: true,
      builder: (c) => SafeArea(child: Wrap(children: [
        if (_mine) ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit caption'), onTap: () => Navigator.pop(c, 'edit')),
        if (_mine) ListTile(leading: const Icon(Icons.delete_outline, color: Colors.red), title: const Text('Delete post'), onTap: () => Navigator.pop(c, 'delete')),
        ListTile(leading: const Icon(Icons.share_outlined), title: const Text('Share / copy link'), onTap: () => Navigator.pop(c, 'share')),
      ])));
    if (choice == 'edit') await _edit();
    if (choice == 'delete') await _delete();
    if (choice == 'share') {
      await Clipboard.setData(ClipboardData(text: 'VYRA post: ' + (widget.post['id'] as String)));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post reference copied.')));
    }
  }

  Future<void> _edit() async {
    final input = TextEditingController(text: _body);
    final saved = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Edit caption'),
      content: TextField(controller: input, maxLines: 5, maxLength: 3000, decoration: const InputDecoration(hintText: 'Write a caption')),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save'))],
    ));
    if (saved == true) {
      try {
        await _db.from('posts').update({'body': input.text.trim(), 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', widget.post['id'] as String).eq('author_id', _db.auth.currentUser!.id);
        widget.post['body'] = input.text.trim();
        if (mounted) setState(() => _body = input.text.trim());
        PostEvents.notifyChanged();
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save caption. Please retry.')));
      }
    }
    input.dispose();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Delete this post?'),
      content: const Text('This removes the post from your feed and profile. This cannot be undone.'),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), style: FilledButton.styleFrom(backgroundColor: Colors.red), child: const Text('Delete'))],
    ));
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      final url = widget.post['media_url'] as String?;
      final id = widget.post['id'] as String;
      await _db.from('posts').delete().eq('id', id).eq('author_id', _db.auth.currentUser!.id);
      if (url != null && url.isNotEmpty) {
        final uri = Uri.tryParse(url);
        const marker = '/storage/v1/object/public/post-media/';
        final path = uri == null || !uri.path.contains(marker) ? '' : uri.path.split(marker).last;
        if (path.isNotEmpty) {
          final decodedPath = Uri.decodeComponent(path);
          PaintingBinding.instance.imageCache.evict(NetworkImage(url));
          try {
            await _db.storage.from('post-media').remove([decodedPath]);
          } catch (_) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post deleted. Its media file could not be removed yet.')));
          }
        }
      }
      PostEvents.notifyChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post deleted.')));
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not finish deleting the post. Refresh and check its status.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Post'), actions: [IconButton(onPressed: _busy ? null : _menu, icon: const Icon(Icons.more_horiz_rounded))]),
    body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if ((widget.post['media_url'] as String?)?.isNotEmpty == true) PostMedia(url: widget.post['media_url'] as String),
      const SizedBox(height: 14), Text(_body, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 8), Text(DateTime.tryParse(widget.post['created_at'] as String? ?? '')?.toLocal().toString() ?? '',
        style: Theme.of(context).textTheme.labelSmall),
    ])),
  );
}

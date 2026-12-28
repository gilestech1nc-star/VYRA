import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class PostMedia extends StatefulWidget {
  const PostMedia({super.key, required this.url, this.controls = true});
  final String url;
  final bool controls;
  @override
  State<PostMedia> createState() => _PostMediaState();
}

class _PostMediaState extends State<PostMedia> {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _loading = false;
  bool _muted = false;

  bool get _isVideo {
    final path = Uri.tryParse(widget.url)?.path.toLowerCase() ?? widget.url.toLowerCase();
    return path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.m4v') || path.endsWith('.webm');
  }

  @override
  void initState() {
    super.initState();
    if (_isVideo) _initialize();
  }

  Future<void> _initialize() async {
    final previous = _controller;
    final next = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller = next;
    if (mounted) setState(() { _loading = true; _failed = false; });
    await previous?.dispose();
    try {
      await next.initialize().timeout(const Duration(seconds: 25));
      await next.setLooping(true);
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      await next.dispose();
      if (mounted) setState(() { _controller = null; _loading = false; _failed = true; });
    }
  }

  @override
  void didUpdateWidget(covariant PostMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      final previous = _controller;
      _controller = null;
      _failed = false;
      _loading = false;
      previous?.dispose();
      if (_isVideo) _initialize();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _retry(ColorScheme colors, {bool video = false}) => Container(
    height: 210,
    decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
    child: Center(child: Padding(padding: const EdgeInsets.all(18), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.cloud_off_rounded, size: 34, color: colors.onSurfaceVariant),
      const SizedBox(height: 10),
      const Text('No internet connection. Check your connection and try again', textAlign: TextAlign.center),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: video ? _initialize : () { if (mounted) setState(() {}); },
        icon: const Icon(Icons.refresh_rounded), label: const Text('Retry')),
    ]))),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (!_isVideo) return ClipRRect(borderRadius: BorderRadius.circular(18),
      child: AspectRatio(aspectRatio: 4 / 3, child: Image.network(widget.url, fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) => progress == null ? child :
          Container(color: colors.surfaceContainerHighest, child: const Center(child: Icon(Icons.image_outlined, size: 34))),
        errorBuilder: (_, __, ___) => _retry(colors))));
    final controller = _controller;
    if (_failed) return _retry(colors, video: true);
    if (_loading || controller == null || !controller.value.isInitialized) {
      return Container(height: 210, decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
        child: const Center(child: Icon(Icons.movie_outlined, size: 42)));
    }
    if (!widget.controls) {
      return ClipRRect(borderRadius: BorderRadius.circular(10),
        child: AspectRatio(aspectRatio: controller.value.aspectRatio, child: VideoPlayer(controller)));
    }
    return ClipRRect(borderRadius: BorderRadius.circular(18),
      child: AspectRatio(aspectRatio: controller.value.aspectRatio, child: Stack(alignment: Alignment.center, children: [
        VideoPlayer(controller),
        Positioned.fill(child: Material(color: Colors.black26, child: InkWell(
          onTap: () => setState(() { controller.value.isPlaying ? controller.pause() : controller.play(); }),
          child: Center(child: Icon(controller.value.isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
            color: Colors.white, size: 62))))),
        Positioned(right: 8, bottom: 8, child: IconButton.filledTonal(
          onPressed: () { setState(() => _muted = !_muted); controller.setVolume(_muted ? 0 : 1); },
          icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
          style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white))),
      ])));
  }
}

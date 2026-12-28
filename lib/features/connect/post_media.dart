import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class PostMedia extends StatefulWidget {
  const PostMedia({super.key, required this.url});
  final String url;

  @override
  State<PostMedia> createState() => _PostMediaState();
}

class _PostMediaState extends State<PostMedia> {
  VideoPlayerController? _controller;
  bool _videoFailed = false;

  bool get _isVideo {
    final path = Uri.tryParse(widget.url)?.path.toLowerCase() ?? widget.url.toLowerCase();
    return path.endsWith('.mp4') || path.endsWith('.mov') ||
        path.endsWith('.m4v') || path.endsWith('.webm');
  }

  @override
  void initState() {
    super.initState();
    if (_isVideo) {
      final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _controller = controller;
      controller.initialize().then((_) {
        if (mounted) setState(() {});
      }).catchError((_) {
        if (mounted) setState(() => _videoFailed = true);
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (!_isVideo) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: Image.network(
            widget.url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Center(child: CircularProgressIndicator()),
            errorBuilder: (_, __, ___) => ColoredBox(
              color: colors.surfaceContainerHighest,
              child: const Center(child: Icon(Icons.broken_image_outlined, size: 38)),
            ),
          ),
        ),
      );
    }

    final controller = _controller;
    if (_videoFailed) {
      return Container(
        height: 190,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Center(child: Text('This video could not be played.')),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        height: 190,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(controller),
            Material(
              color: Colors.black26,
              child: InkWell(
                onTap: () {
                  setState(() {
                    controller.value.isPlaying
                        ? controller.pause()
                        : controller.play();
                  });
                },
                child: Center(
                  child: Icon(
                    controller.value.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded,
                    color: Colors.white,
                    size: 62,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

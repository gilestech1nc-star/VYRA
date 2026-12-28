import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'live_media_session.dart';
import 'live_service.dart';

class LiveRoomScreen extends StatefulWidget {
  const LiveRoomScreen({super.key, required this.liveClass, required this.isHost});
  final Map<String, dynamic> liveClass;
  final bool isHost;
  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  final _service = LiveService();
  final _message = TextEditingController();
  final _chatScroll = ScrollController();
  LiveMediaSession? _media;
  bool _loading = true, _raised = false, _allowedToSpeak = false, _busy = false;
  String? _error;
  late final DateTime _joinedAt = DateTime.now();
  late final String _userId;
  String get _roomId => widget.liveClass['id'] as String;
  String get _hostId => widget.liveClass['host_id'] as String;

  @override
  void initState() {
    super.initState();
    _userId = Supabase.instance.client.auth.currentUser!.id;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    try {
      if (widget.isHost) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Camera and microphone access'),
            content: const Text('VYRA needs camera access to show your live video and microphone access so students can hear you. Your device will ask for permission next. You can turn either one off during the class.'),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Continue')),
            ],
          ),
        );
        await _service.join(_roomId, role: 'host');
      } else {
        await _service.join(_roomId, role: 'student');
      }
      final media = LiveMediaSession(
        service: _service, liveClassId: _roomId, localUserId: _userId,
        hostId: _hostId, isHost: widget.isHost,
        onChanged: () { if (mounted) setState(() {}); },
      );
      _media = media;
      await media.start();
      if (widget.isHost) await _service.markLive(_roomId);
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = 'We could not connect to this room. Check your connection and camera permissions, then retry.'; });
    }
  }

  Future<void> _retry() async {
    final old = _media;
    _media = null;
    await old?.dispose();
    if (mounted) setState(() { _loading = true; _error = null; });
    await _initialize();
  }

  Future<void> _send(String type) async {
    final text = type == 'heart' ? '❤️' : _message.text.trim();
    if (text.isEmpty) return;
    try {
      await _service.sendChat(_roomId, text, type: type);
      _message.clear();
    } catch (_) { _notice('Your message was not sent. Please try again.'); }
  }

  Future<void> _raiseHand() async {
    try {
      await _service.raiseHand(_roomId, !_raised);
      if (mounted) setState(() => _raised = !_raised);
    } catch (_) { _notice('Your hand could not be updated. Please try again.'); }
  }

  Future<void> _acceptStudent(String userId) async {
    try {
      await _service.setStudentMicPermission(_roomId, userId, true);
      await _media?.allowSpeaker(userId);
      _notice('The student can now speak.');
    } catch (_) { _notice('We could not invite this student to speak. Please retry.'); }
  }

  Future<void> _muteAll(List<Map<String, dynamic>> people) async {
    try {
      await _media?.muteAll();
      for (final p in people) {
        final id = p['user_id'] as String?;
        if (id != null && id != _userId) await _service.setStudentMicPermission(_roomId, id, false);
      }
      _notice('Students have been asked to mute.');
    } catch (_) { _notice('We could not mute the room. Please retry.'); }
  }

  Future<void> _endOrLeave() async {
    if (_busy || !mounted) return;
    final confirmed = await showDialog<bool>(context: context, barrierDismissible: false, builder: (dialogContext) => AlertDialog(
      title: Text(widget.isHost ? 'End live for everyone?' : 'Leave this live class?'),
      content: Text(widget.isHost
        ? 'You are the host. Ending the live will close the class for every student.'
        : 'You will leave the room. The host and other students can continue.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(
          style: widget.isHost ? FilledButton.styleFrom(backgroundColor: Colors.red) : null,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(widget.isHost ? 'End Live' : 'Leave'),
        ),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      if (widget.isHost) {
        await _service.endClass(_roomId);
      } else {
        await _service.leave(_roomId);
      }
      await _media?.dispose();
      _media = null;
      if (!mounted) return;
      if (widget.isHost) {
        final duration = DateTime.now().difference(_joinedAt);
        await showDialog<void>(context: context, barrierDismissible: false, builder: (dialogContext) => AlertDialog(
          title: const Text('Live ended'),
          content: Text('Your class has ended successfully.\\nDuration: ${duration.inMinutes} min ${duration.inSeconds % 60} sec\\nRecording is not available in this version.'),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Go Home')),
          ],
        ));
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      _notice('We could not close the room. Your live is still open. Please try again.');
    }
  }

  void _notice(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    _message.dispose();
    _chatScroll.dispose();
    final media = _media;
    if (media != null) unawaited(media.dispose());
    super.dispose();
  }

  Widget _videoTile(RTCVideoRenderer renderer, {bool large = false}) {
    final size = MediaQuery.sizeOf(context);
    return ClipRRect(borderRadius: BorderRadius.circular(large ? 22 : 16),
      child: Container(width: large ? size.width : 150, height: large ? size.height * .43 : 190,
        color: const Color(0xFF242432),
        child: RTCVideoView(renderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)));
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.liveClass['title'] as String? ?? 'VYRA Live';
    final code = widget.liveClass['join_code'] as String? ?? '';
    final media = _media;
    return PopScope(canPop: false, onPopInvoked: (didPop) { if (!didPop) _endOrLeave(); }, child: Scaffold(
      backgroundColor: const Color(0xFF101018),
      appBar: AppBar(backgroundColor: const Color(0xFF101018), foregroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const Text('LIVE ROOM', style: TextStyle(fontSize: 10, letterSpacing: 1.5, color: Colors.redAccent)),
        ]),
        actions: [
          IconButton(tooltip: 'Copy join code', onPressed: code.isEmpty ? null : () async {
            await Clipboard.setData(ClipboardData(text: code)); _notice('Room code copied.');
          }, icon: const Icon(Icons.copy_rounded)),
          IconButton(tooltip: 'Share live', onPressed: () => Share.share('Join my VYRA live class: $title. Room code: $code'),
            icon: const Icon(Icons.share_outlined)),
        ]),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded, color: Colors.white70, size: 42),
              const SizedBox(height: 12), Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 14),
              FilledButton.icon(onPressed: _retry, icon: const Icon(Icons.refresh), label: const Text('Retry')),
              TextButton(onPressed: _endOrLeave, child: const Text('Leave room', style: TextStyle(color: Colors.white70))),
            ])))
        : StreamBuilder<List<Map<String, dynamic>>>(stream: _service.watchParticipants(_roomId),
            builder: (context, peopleSnap) {
              final people = (peopleSnap.data ?? []).where((p) => p['status'] == 'joined').toList();
              final me = people.where((p) => p['user_id'] == _userId).toList();
              _allowedToSpeak = widget.isHost || (me.isNotEmpty && me.first['can_speak'] == true);
              return Column(children: [
                Expanded(child: SingleChildScrollView(child: Column(children: [
                  Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 8), child: Row(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.red.shade700, borderRadius: BorderRadius.circular(8)),
                      child: const Text('● LIVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11))),
                    const SizedBox(width: 9),
                    Text('${people.length} watching', style: const TextStyle(color: Colors.white70)),
                    const Spacer(),
                    Text(code, style: const TextStyle(color: Colors.white70, letterSpacing: 2, fontWeight: FontWeight.w800)),
                  ])),
                  if (media != null && widget.isHost && media.hasLocalMedia && media.cameraEnabled)
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _videoTile(media.localRenderer, large: true))
                  else if (media != null && widget.isHost && media.hasLocalMedia && !media.cameraEnabled)
                    Container(height: MediaQuery.sizeOf(context).height * .36, margin: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(color: const Color(0xFF242432), borderRadius: BorderRadius.circular(22)), child: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircleAvatar(radius: 34, child: Icon(Icons.person_rounded, size: 38)), SizedBox(height: 10), Text('Camera is off', style: TextStyle(color: Colors.white70))])))
                  else if (media != null && media.remoteVideos.isNotEmpty)
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _videoTile(media.remoteVideos.first, large: true))
                  else
                    Container(height: MediaQuery.sizeOf(context).height * .36, margin: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: const Color(0xFF242432), borderRadius: BorderRadius.circular(22)),
                      child: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.videocam_off_rounded, size: 46, color: Colors.white54),
                        SizedBox(height: 10), Text('Waiting for video connection', style: TextStyle(color: Colors.white70)),
                      ]))),
                  if (media != null && widget.isHost && media.remoteVideos.isNotEmpty)
                    SizedBox(height: 190, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(10),
                      children: media.remoteVideos.map((r) => Padding(padding: const EdgeInsets.only(right: 8), child: _videoTile(r))).toList())),
                  if (media != null && !widget.isHost && media.hasLocalMedia)
                    Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: Align(
                      alignment: Alignment.centerRight, child: SizedBox(width: 112, child: _videoTile(media.localRenderer)))),
                  if (media != null && !widget.isHost && media.remoteVideos.length > 1)
                    SizedBox(height: 190, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(10),
                      children: media.remoteVideos.skip(1).map((r) => Padding(padding: const EdgeInsets.only(right: 8), child: _videoTile(r))).toList())),
                  if (widget.isHost) ...[
                    Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 6), child: Row(children: [
                      const Expanded(child: Text('Students', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
                      TextButton.icon(onPressed: () => _muteAll(people), icon: const Icon(Icons.mic_off_rounded), label: const Text('Mute all')),
                    ])),
                    ...people.where((p) => p['user_id'] != _userId).map((p) {
                      final profile = p['profiles'] as Map<String, dynamic>?;
                      final name = profile?['display_name'] as String? ?? profile?['username'] as String? ?? 'Student';
                      return ListTile(dense: true,
                        leading: CircleAvatar(child: Text(name.isEmpty ? 'S' : name[0].toUpperCase())),
                        title: Text(name, style: const TextStyle(color: Colors.white)),
                        subtitle: Text(p['hand_raised'] == true ? 'Hand raised' : (p['can_speak'] == true ? 'Can speak' : 'Listening'),
                          style: TextStyle(color: p['hand_raised'] == true ? Colors.amber : Colors.white60)),
                        trailing: p['hand_raised'] == true
                          ? FilledButton(onPressed: () => _acceptStudent(p['user_id'] as String), child: const Text('Allow')) : null,
                      );
                    }),
                  ],
                  if (widget.isHost) Container(
                    margin: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(color: const Color(0xFF242432), borderRadius: BorderRadius.circular(15)),
                    child: const Row(children: [
                      Icon(Icons.draw_outlined, color: Colors.white70),
                      SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Class whiteboard', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        Text('Whiteboard tools are not connected yet. Use the live chat for questions.', style: TextStyle(color: Colors.white60, fontSize: 11)),
                      ])),
                    ]),
                  ),
                  Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: Row(children: [
                    const Text('Live chat & Q&A', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                    const Spacer(), IconButton(onPressed: () => _send('heart'), icon: const Icon(Icons.favorite_rounded, color: Colors.pinkAccent)),
                  ])),
                  SizedBox(height: 190, child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _service.watchChat(_roomId),
                    builder: (context, chatSnap) {
                      final messages = chatSnap.data ?? [];
                      if (messages.isEmpty) return const Center(child: Text('Say hello to the room.', style: TextStyle(color: Colors.white54)));
                      return ListView.builder(controller: _chatScroll, reverse: true, padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: messages.length, itemBuilder: (context, index) {
                          final item = messages[messages.length - 1 - index];
                          return Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(
                            item['message_type'] == 'heart' ? '❤️' : (item['body'] as String? ?? ''),
                            style: const TextStyle(color: Colors.white, fontSize: 13)));
                        });
                    },
                  )),
                ]))),
                Container(color: const Color(0xFF1B1B27), padding: const EdgeInsets.fromLTRB(12, 10, 12, 14), child: Column(children: [
                  Row(children: [
                    Expanded(child: TextField(controller: _message, style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(hintText: 'Write a comment…', hintStyle: const TextStyle(color: Colors.white54),
                        filled: true, fillColor: const Color(0xFF30303D), border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10)))),
                    IconButton(onPressed: () => _send('comment'), icon: const Icon(Icons.send_rounded, color: Colors.white)),
                    IconButton(tooltip: 'Ask a question', onPressed: () => _send('question'),
                      icon: const Icon(Icons.help_outline_rounded, color: Colors.amber)),
                  ]),
                  const SizedBox(height: 8),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    if (widget.isHost || _allowedToSpeak) ...[
                      IconButton(onPressed: () => media?.toggleMic(), color: Colors.white,
                        icon: Icon(media?.micEnabled == true ? Icons.mic_rounded : Icons.mic_off_rounded)),
                      IconButton(onPressed: () => media?.toggleCamera(), color: Colors.white,
                        icon: Icon(media?.cameraEnabled == true ? Icons.videocam_rounded : Icons.videocam_off_rounded)),
                      IconButton(onPressed: () => media?.flipCamera(), color: Colors.white, icon: const Icon(Icons.flip_camera_android_rounded)),
                    ] else
                      IconButton(onPressed: _raiseHand, color: _raised ? Colors.amber : Colors.white,
                        icon: Icon(_raised ? Icons.back_hand_rounded : Icons.front_hand_rounded)),
                  ]),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.isHost ? const Color(0xFFE53945) : const Color(0xFF3A3A4B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _busy ? null : _endOrLeave,
                    icon: Icon(widget.isHost ? Icons.stop_circle_outlined : Icons.logout_rounded),
                    label: Text(_busy ? 'Please wait…' : (widget.isHost ? 'END LIVE' : 'LEAVE LIVE'),
                      style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: .8)),
                  )),
                ])),
              ]);
            }),
    ));
  }
}

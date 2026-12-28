import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'live_room_screen.dart';
import 'live_service.dart';

class LiveLobbyWidget extends StatefulWidget {
  const LiveLobbyWidget({super.key, this.compact = false});
  final bool compact;
  @override
  State<LiveLobbyWidget> createState() => _LiveLobbyWidgetState();
}

class _LiveLobbyWidgetState extends State<LiveLobbyWidget> {
  final _service = LiveService();
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _service.listLiveClasses();
  }

  Future<void> _refresh() async {
    final next = _service.listLiveClasses();
    if (mounted) setState(() => _future = next);
    await next;
  }

  void _notice(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _create() async {
    if (Supabase.instance.client.auth.currentUser == null) {
      _notice('Sign in to start a live room.');
      return;
    }
    final title = TextEditingController();
    final description = TextEditingController();
    String category = 'School';
    String type = 'class';
    bool busy = false;
    bool scheduleLater = false;
    DateTime startsAt = DateTime.now();
    final created = await showDialog<Map<String, dynamic>>(
      context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, setDialog) => AlertDialog(
        title: const Text('Start a live room'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'Room title')),
          TextField(controller: description, maxLines: 2, decoration: const InputDecoration(labelText: 'What is this live about?')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'Category'),
            items: const ['Coding','Design','Business','School','Languages','Money','Tech','Exams/WASSCE','Music','Health']
              .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: busy ? null : (v) => setDialog(() => category = v ?? category)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'Room type'),
            items: const [
              DropdownMenuItem(value: 'public', child: Text('Public live')),
              DropdownMenuItem(value: 'class', child: Text('Live classroom')),
              DropdownMenuItem(value: 'private', child: Text('Private meeting')),
            ], onChanged: busy ? null : (v) => setDialog(() => type = v ?? type)),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Schedule for later'),
            value: scheduleLater,
            onChanged: busy ? null : (value) => setDialog(() => scheduleLater = value),
          ),
          if (scheduleLater) ...[
            OutlinedButton.icon(
              onPressed: busy ? null : () async {
                final day = await showDatePicker(
                  context: context, initialDate: startsAt.isBefore(DateTime.now()) ? DateTime.now() : startsAt,
                  firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (day == null || !context.mounted) return;
                final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(startsAt));
                if (time == null) return;
                setDialog(() => startsAt = DateTime(day.year, day.month, day.day, time.hour, time.minute));
              },
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text('Starts: ${startsAt.toLocal()}'),
            ),
          ],
          const SizedBox(height: 8),
          const Text('Live video uses a free peer-to-peer connection. Recording is not available in this first version.', style: TextStyle(fontSize: 12)),
        ])),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: busy ? null : () async {
            if (title.text.trim().length < 3) { _notice('Enter a title with at least 3 characters.'); return; }
            setDialog(() => busy = true);
            try {
              final row = await _service.createClass(title: title.text, category: category, description: description.text, roomType: type, startsAt: scheduleLater ? startsAt : DateTime.now());
              if (dialogContext.mounted) Navigator.pop(dialogContext, row);
            } catch (e) {
              setDialog(() => busy = false);
              _notice(e is LiveServiceException ? e.message : 'We could not start the room. Please retry.');
            }
          }, child: Text(busy ? 'Creating…' : 'Create room')),
        ],
      )),
    );
    title.dispose();
    description.dispose();
    if (created == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LiveRoomScreen(liveClass: created, isHost: true)));
    await _refresh();
  }

  Future<void> _joinByCode() async {
    final input = TextEditingController();
    final code = await showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Join a room'),
      content: TextField(controller: input, textCapitalization: TextCapitalization.characters, maxLength: 9,
        decoration: const InputDecoration(labelText: 'Room code (e.g. VYRA-4821)')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, input.text.trim()), child: const Text('Find room')),
      ],
    ));
    input.dispose();
    if (code == null || code.isEmpty || !mounted) return;
    try {
      final room = await _service.findByCode(code);
      if (room == null) { _notice('No live room found with that code.'); return; }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => LiveRoomScreen(liveClass: room, isHost: false)));
      await _refresh();
    } catch (e) {
      _notice(e is LiveServiceException ? e.message : 'We could not find that room. Please retry.');
    }
  }

  Future<void> _join(Map<String, dynamic> room) async {
    final isHost = room['host_id'] == Supabase.instance.client.auth.currentUser?.id;
    if (room['status'] != 'live' && !isHost) {
      _notice('This room has not started yet.');
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LiveRoomScreen(liveClass: room, isHost: isHost)));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (widget.compact) {
      return Row(children: [
        Expanded(child: FilledButton.icon(onPressed: _create, icon: const Icon(Icons.sensors_rounded), label: const Text('Go Live'))),
        const SizedBox(width: 8),
        OutlinedButton.icon(onPressed: _joinByCode, icon: const Icon(Icons.meeting_room_outlined), label: const Text('Join')),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('Live now', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
        IconButton(onPressed: _refresh, tooltip: 'Refresh live rooms', icon: const Icon(Icons.refresh_rounded)),
      ]),
      Row(children: [
        Expanded(child: FilledButton.icon(onPressed: _create, icon: const Icon(Icons.sensors_rounded), label: const Text('Go Live'))),
        const SizedBox(width: 9),
        OutlinedButton.icon(onPressed: _joinByCode, icon: const Icon(Icons.meeting_room_outlined), label: const Text('Join with code')),
      ]),
      const SizedBox(height: 12),
      FutureBuilder<List<Map<String, dynamic>>>(future: _future, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(padding: EdgeInsets.all(22), child: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Column(children: [
            const Text('Live rooms could not load. Check your connection and retry.'),
            TextButton(onPressed: _refresh, child: const Text('Retry')),
          ]);
        }
        final rooms = snapshot.data ?? [];
        if (rooms.isEmpty) {
          return Container(padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              Icon(Icons.sensors_off_rounded, size: 34, color: colors.primary),
              const SizedBox(height: 8), const Text('No one is live right now', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4), Text('Start a live room or join a class with its code.', textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant)),
            ]));
        }
        return Column(children: rooms.map((room) {
          final live = room['status'] == 'live';
          final code = room['join_code'] as String? ?? '';
          return Container(margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(17),
              border: Border.all(color: colors.outlineVariant.withValues(alpha: .45))),
            child: Row(children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: live ? Colors.red.withValues(alpha: .12) : colors.primaryContainer, borderRadius: BorderRadius.circular(13)),
                child: Icon(live ? Icons.sensors_rounded : Icons.school_outlined, color: live ? Colors.red : colors.primary)),
              const SizedBox(width: 11),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(room['title'] as String? ?? 'VYRA room', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('${room['category']} • ${room['room_type'] == 'class' ? 'Live classroom' : room['room_type'] == 'private' ? 'Private meeting' : 'Public live'}',
                  style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                if (code.isNotEmpty) Text('Code: $code', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
              ])),
              if (live) FilledButton(onPressed: () => _join(room), child: const Text('Join'))
              else if (room['host_id'] == Supabase.instance.client.auth.currentUser?.id)
                FilledButton(onPressed: () => _join(room), child: const Text('Start'))
              else const Text('Scheduled', style: TextStyle(fontSize: 11)),
            ]));
        }).toList());
      }),
    ]);
  }
}

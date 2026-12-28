import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  static final GlobalKey<InboxScreenState> navigatorKey = GlobalKey<InboxScreenState>();

  @override
  State<InboxScreen> createState() => InboxScreenState();
}

class InboxScreenState extends State<InboxScreen> {
  final _client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _inbox;

  @override
  void initState() {
    super.initState();
    _inbox = _loadInbox();
  }

  Future<List<Map<String, dynamic>>> _loadInbox() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    final rows = await _client
        .from('conversation_members')
        .select('conversation_id, conversations!inner(id, title, is_group, created_at, conversation_members(user_id, profiles(display_name, username, avatar_url)), messages(body, created_at, sender_id))')
        .eq('user_id', user.id)
        .order('joined_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> refreshInbox() => _refresh();

  Future<void> _refresh() async {
    final next = _loadInbox();
    setState(() => _inbox = next);
    await next;
  }

  Future<void> _newMessage() async {
    final username = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Start a conversation'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: username,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Their username',
              prefixText: '@',
            ),
            validator: (value) => value == null || value.trim().length < 3
                ? 'Enter a valid username.'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, username.text.trim());
              }
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    username.dispose();
    if (selected == null || !mounted) return;
    try {
      final person = await _client
          .from('profiles')
          .select('id, display_name, username')
          .ilike('username', selected)
          .maybeSingle();
      if (person == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('We could not find that username.')),
          );
        }
        return;
      }
      if (person['id'] == _client.auth.currentUser?.id) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That is your own username.')),
        );
        return;
      }
      final conversationId = await _client.rpc(
        'create_conversation',
        params: {
          'p_title': null,
          'p_is_group': false,
          'p_member_ids': [person['id']],
        },
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId as String,
            title: (person['display_name'] as String?)?.trim().isNotEmpty == true
                ? person['display_name'] as String
                : '@${person['username']}',
          ),
        ),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start the conversation.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'New message',
            onPressed: _newMessage,
            icon: const Icon(Icons.edit_square),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _inbox,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Icon(Icons.cloud_off_rounded, size: 40),
                  SizedBox(height: 12),
                  Center(child: Text('Your messages could not load. Pull to retry.')),
                ],
              );
            }
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(32),
                children: [
                  const SizedBox(height: 90),
                  Icon(Icons.forum_outlined, size: 48, color: colors.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Your conversations start here.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Send a message to a VYRA creator and keep the conversation going.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: FilledButton.icon(
                      onPressed: _newMessage,
                      icon: const Icon(Icons.edit_rounded),
                      label: const Text('New message'),
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, index) {
                final conversation =
                    rows[index]['conversations'] as Map<String, dynamic>;
                final members = List<Map<String, dynamic>>.from(
                  conversation['conversation_members'] ?? [],
                );
                final currentId = _client.auth.currentUser?.id;
                final other = members.where((m) => m['user_id'] != currentId).toList();
                final profile = other.isEmpty
                    ? null
                    : other.first['profiles'] as Map<String, dynamic>?;
                final name = (conversation['title'] as String?) ??
                    (profile?['display_name'] as String?) ??
                    'VYRA conversation';
                final messages = List<Map<String, dynamic>>.from(
                  conversation['messages'] ?? [],
                )..sort((a, b) => (b['created_at'] as String)
                    .compareTo(a['created_at'] as String));
                final preview = messages.isEmpty
                    ? 'Start the conversation'
                    : messages.first['body'] as String;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 5),
                  leading: CircleAvatar(
                    radius: 25,
                    backgroundColor: colors.primaryContainer,
                    backgroundImage: conversation['is_group'] == true || (profile?['avatar_url'] as String?)?.isEmpty != false
                        ? null : NetworkImage(profile!['avatar_url'] as String),
                    child: conversation['is_group'] == true
                        ? Icon(Icons.groups_rounded, color: colors.onPrimaryContainer)
                        : (profile?['avatar_url'] as String?)?.isEmpty != false
                            ? Icon(Icons.person_rounded, color: colors.onPrimaryContainer)
                            : null,
                  ),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          conversationId: conversation['id'] as String,
                          title: name,
                        ),
                      ),
                    );
                    if (mounted) _refresh();
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  final String conversationId;
  final String title;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _client = Supabase.instance.client;
  final _message = TextEditingController();
  late Future<List<Map<String, dynamic>>> _messages;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _messages = _loadMessages();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadMessages() async {
    final rows = await _client
        .from('messages')
        .select('id, body, sender_id, created_at')
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: true)
        .limit(300);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _refresh() async {
    final next = _loadMessages();
    setState(() => _messages = next);
    await next;
  }

  Future<void> _send() async {
    final body = _message.text.trim();
    final user = _client.auth.currentUser;
    if (body.isEmpty || user == null || _sending) return;
    setState(() => _sending = true);
    try {
      await _client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'body': body,
      });
      _message.clear();
      if (mounted) setState(() => _messages = _loadMessages());
    } on PostgrestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final myId = _client.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _messages,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 100),
                        Center(child: Text('Messages could not load. Pull to retry.')),
                      ],
                    );
                  }
                  final messages = snapshot.data ?? [];
                  if (messages.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('Say hello and start the conversation.')),
                      ],
                    );
                  }
                  return ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final mine = message['sender_id'] == myId;
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .78,
                          ),
                          margin: const EdgeInsets.only(bottom: 9),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: mine ? colors.primary : colors.surfaceContainerHigh,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(19),
                              topRight: const Radius.circular(19),
                              bottomLeft: Radius.circular(mine ? 19 : 5),
                              bottomRight: Radius.circular(mine ? 5 : 19),
                            ),
                          ),
                          child: Text(
                            message['body'] as String,
                            style: TextStyle(
                              color: mine ? colors.onPrimary : colors.onSurface,
                              height: 1.35,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _message,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 10000,
                      decoration: const InputDecoration(
                        hintText: 'Write a message…',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

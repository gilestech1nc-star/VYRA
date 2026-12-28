import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef LiveSignalHandler = void Function(Map<String, dynamic> signal);

/// Backend control-plane for VYRA Live.
///
/// UI code talks to this service rather than calling Supabase directly.
/// Video transport is deliberately separate: Supabase Realtime carries
/// signalling/events, never camera or microphone media.
class LiveService {
  LiveService({SupabaseClient? client}) : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;

  String get _userId {
    final id = _db.auth.currentUser?.id;
    if (id == null) throw const LiveServiceException('Sign in to use Live.');
    return id;
  }

  Future<Map<String, dynamic>> createClass({
    required String title,
    required String category,
    String description = '',
    String roomType = 'class',
    DateTime? startsAt,
    bool allowRecording = false,
  }) async {
    try {
      final row = await _db.from('live_classes').insert({
        'host_id': _userId,
        'title': title.trim(),
        'category': category,
        'description': description.trim(),
        'room_type': roomType,
        'join_code': _newJoinCode(),
        'status': 'scheduled',
        'starts_at': (startsAt ?? DateTime.now()).toUtc().toIso8601String(),
        'allow_recording': allowRecording,
      }).select().single();
      return Map<String, dynamic>.from(row);
    } catch (_) {
      throw const LiveServiceException('We could not create your class. Check your connection and try again.');
    }
  }


  String _newJoinCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(6, (_) => alphabet[random.nextInt(alphabet.length)]).join();
  }

  Future<Map<String, dynamic>?> findByCode(String code) async {
    try {
      final rows = await _db.rpc('find_live_room_by_code', params: {'p_join_code': code.trim().toUpperCase()});
      final row = (rows as List).isEmpty ? null : rows.first;
      return row == null ? null : Map<String, dynamic>.from(row);
    } catch (_) {
      throw const LiveServiceException('We could not find that room. Check the code and try again.');
    }
  }

  Future<List<Map<String, dynamic>>> listParticipants(String liveClassId) async {
    try {
      final rows = await _db.from('live_participants')
        .select('id,user_id,role,status,hand_raised,can_speak,joined_at,profiles!live_participants_user_id_fkey(display_name,username,avatar_url)')
        .eq('live_class_id', liveClassId).eq('status', 'joined')
        .order('joined_at');
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      throw const LiveServiceException('The participant list could not load. Please try again.');
    }
  }

  Stream<List<Map<String, dynamic>>> watchParticipants(String liveClassId) {
    return _db.from('live_participants').stream(primaryKey: ['id'])
      .eq('live_class_id', liveClassId)
      .map((rows) => List<Map<String, dynamic>>.from(rows));
  }

  Future<List<Map<String, dynamic>>> listLiveClasses({int limit = 30}) async {
    try {
      final rows = await _db.from('live_classes')
        .select('id,host_id,title,category,description,room_type,status,thumbnail_url,starts_at,allow_recording')
        .inFilter('status', ['live', 'scheduled'])
        .order('starts_at', ascending: true).limit(limit);
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      throw const LiveServiceException('Live classes could not load. Please try again.');
    }
  }

  Future<void> markLive(String liveClassId) async {
    try {
      await _db.from('live_classes').update({'status': 'live'}).eq('id', liveClassId).eq('host_id', _userId);
    } catch (_) {
      throw const LiveServiceException('We could not start this class. Please try again.');
    }
  }

  Future<void> join(String liveClassId, {String role = 'student'}) async {
    try {
      await _db.from('live_participants').upsert({
        'live_class_id': liveClassId,
        'user_id': _userId,
        'role': role,
        'status': 'joined',
        'hand_raised': false,
        'joined_at': DateTime.now().toUtc().toIso8601String(),
        'left_at': null,
      }, onConflict: 'live_class_id,user_id');
    } catch (_) {
      throw const LiveServiceException('You could not join this class. Check the class link and try again.');
    }
  }

  Future<void> leave(String liveClassId) async {
    try {
      await _db.from('live_participants').update({
        'status': 'left',
        'left_at': DateTime.now().toUtc().toIso8601String(),
        'hand_raised': false,
        'can_speak': false,
      }).eq('live_class_id', liveClassId).eq('user_id', _userId);
    } catch (_) {
      throw const LiveServiceException('We could not update your class status. Please try again.');
    }
  }

  Future<void> raiseHand(String liveClassId, bool raised) async {
    try {
      await _db.from('live_participants').update({'hand_raised': raised})
        .eq('live_class_id', liveClassId).eq('user_id', _userId);
    } catch (_) {
      throw const LiveServiceException('Your hand could not be updated. Please try again.');
    }
  }


  Future<bool> canSpeak(String liveClassId, String userId) async {
    try {
      final row = await _db.from('live_participants').select('can_speak')
        .eq('live_class_id', liveClassId).eq('user_id', userId).maybeSingle();
      return row?['can_speak'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setStudentMicPermission(String liveClassId, String userId, bool allowed) async {
    try {
      await _db.from('live_participants').update({'can_speak': allowed})
        .eq('live_class_id', liveClassId).eq('user_id', userId);
    } catch (_) {
      throw const LiveServiceException('We could not update this participant. Please try again.');
    }
  }

  Future<void> sendChat(String liveClassId, String body, {String type = 'comment'}) async {
    final value = body.trim();
    if (value.isEmpty) return;
    try {
      await _db.from('live_chat_messages').insert({
        'live_class_id': liveClassId,
        'user_id': _userId,
        'body': value,
        'message_type': type,
      });
    } catch (_) {
      throw const LiveServiceException('Your message was not sent. Please try again.');
    }
  }

  Stream<List<Map<String, dynamic>>> watchChat(String liveClassId) {
    return _db.from('live_chat_messages')
      .stream(primaryKey: ['id'])
      .eq('live_class_id', liveClassId)
      .order('created_at')
      .map((rows) => List<Map<String, dynamic>>.from(rows));
  }

  Future<void> endClass(String liveClassId) async {
    try {
      await _db.from('live_classes').update({
        'status': 'ended',
        'ended_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', liveClassId).eq('host_id', _userId);
      await _db.from('live_participants').update({
        'status': 'left',
        'left_at': DateTime.now().toUtc().toIso8601String(),
        'hand_raised': false,
        'can_speak': false,
      }).eq('live_class_id', liveClassId);
    } catch (_) {
      throw const LiveServiceException('We could not end this class. Please try again.');
    }
  }

  /// Private topic: live:<class UUID>. Only joined participants may signal.
  RealtimeChannel subscribeToSignals(String liveClassId, LiveSignalHandler onSignal) {
    final channel = _db.channel(
      'live:$liveClassId',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel.onBroadcast(event: 'signal', callback: (payload) {
      final raw = payload['payload'];
      if (raw is Map) onSignal(Map<String, dynamic>.from(raw));
    }).subscribe();
    return channel;
  }

  Future<void> sendSignal(RealtimeChannel channel, Map<String, dynamic> signal) async {
    try {
      await channel.sendBroadcastMessage(event: 'signal', payload: signal);
    } catch (_) {
      throw const LiveServiceException('The live connection is not ready. Please reconnect.');
    }
  }

  Future<void> removeSignalChannel(RealtimeChannel channel) async {
    await _db.removeChannel(channel);
  }
}

class LiveServiceException implements Exception {
  const LiveServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}

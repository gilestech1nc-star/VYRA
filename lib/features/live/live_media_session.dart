import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'live_service.dart';

/// Free peer-to-peer media transport for small VYRA rooms.
/// Supabase Realtime carries SDP/ICE signalling only; it never carries video.
class LiveMediaSession {
  LiveMediaSession({
    required this.service,
    required this.liveClassId,
    required this.localUserId,
    required this.hostId,
    required this.isHost,
    required this.onChanged,
  });

  final LiveService service;
  final String liveClassId;
  final String localUserId;
  final String hostId;
  final bool isHost;
  final void Function() onChanged;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, RTCVideoRenderer> remoteRenderers = {};
  final Map<String, List<RTCIceCandidate>> _pendingCandidates = {};
  final Set<String> _remoteReady = {};
  RealtimeChannel? _channel;
  MediaStream? _localStream;
  bool _micEnabled = true;
  bool _cameraEnabled = true;
  bool _disposed = false;

  bool get hasLocalMedia => _localStream != null;
  bool get micEnabled => _micEnabled;
  bool get cameraEnabled => _cameraEnabled;
  List<RTCVideoRenderer> get remoteVideos => remoteRenderers.values.toList();

  Future<void> start() async {
    await localRenderer.initialize();
    _channel = service.subscribeToSignals(liveClassId, _onSignal);
    if (isHost) {
      await enableLocalMedia();
    } else {
      await _send({'type': 'hello', 'from': localUserId, 'to': hostId});
    }
  }

  Future<void> enableLocalMedia() async {
    if (_localStream != null) return;
    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user', 'width': 640, 'height': 960, 'frameRate': 24},
      });
      localRenderer.srcObject = _localStream;
      _micEnabled = true;
      _cameraEnabled = true;
      for (final pc in _peers.values) {
        for (final track in _localStream!.getTracks()) {
          await pc.addTrack(track, _localStream!);
        }
      }
      onChanged();
    } catch (_) {
      throw const LiveServiceException('Camera or microphone permission is unavailable. Check your device settings and try again.');
    }
  }

  Future<RTCPeerConnection> _peer(String peerId) async {
    final existing = _peers[peerId];
    if (existing != null) return existing;
    final pc = await createPeerConnection({
      'sdpSemantics': 'unified-plan',
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ],
    });
    _peers[peerId] = pc;
    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
    }
    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      _send({
        'type': 'candidate', 'from': localUserId, 'to': peerId,
        'candidate': candidate.toMap(),
      });
    };
    pc.onTrack = (event) async {
      if (event.streams.isEmpty || _disposed) return;
      var renderer = remoteRenderers[peerId];
      if (renderer == null) {
        renderer = RTCVideoRenderer();
        await renderer.initialize();
        if (_disposed) { await renderer.dispose(); return; }
        remoteRenderers[peerId] = renderer;
      }
      renderer.srcObject = event.streams.first;
      onChanged();
    };
    pc.onConnectionState = (_) => onChanged();
    return pc;
  }

  Future<void> _makeOffer(String peerId) async {
    final pc = await _peer(peerId);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    await _send({
      'type': 'offer', 'from': localUserId, 'to': peerId,
      'sdp': offer.sdp,
    });
  }

  Future<void> _onSignal(Map<String, dynamic> signal) async {
    if (_disposed) return;
    final from = signal['from'] as String?;
    final to = signal['to'] as String?;
    if (from == null || from == localUserId || (to != null && to != localUserId)) return;
    try {
      switch (signal['type']) {
        case 'hello':
          if (isHost) await _makeOffer(from);
          break;
        case 'offer':
          if (!isHost && from != hostId) break;
          if (isHost && !await service.canSpeak(liveClassId, from)) break;
          final pc = await _peer(from);
          await pc.setRemoteDescription(RTCSessionDescription(signal['sdp'] as String?, 'offer'));
          _remoteReady.add(from);
          await _flushCandidates(from, pc);
          final answer = await pc.createAnswer();
          await pc.setLocalDescription(answer);
          await _send({'type': 'answer', 'from': localUserId, 'to': from, 'sdp': answer.sdp});
          break;
        case 'answer':
          final pc = _peers[from];
          if (pc != null) {
            await pc.setRemoteDescription(RTCSessionDescription(signal['sdp'] as String?, 'answer'));
            _remoteReady.add(from);
            await _flushCandidates(from, pc);
          }
          break;
        case 'candidate':
          final raw = signal['candidate'];
          if (raw is Map) {
            final candidate = RTCIceCandidate(
              raw['candidate'] as String?,
              raw['sdpMid'] as String?,
              raw['sdpMLineIndex'] as int?,
            );
            final pc = _peers[from];
            if (pc == null || !_remoteReady.contains(from)) {
              (_pendingCandidates[from] ??= []).add(candidate);
            } else {
              await pc.addCandidate(candidate);
            }
          }
          break;
        case 'speaker_allowed':
          if (!isHost && from == hostId) {
            await enableLocalMedia();
            final pc = _peers[from];
            if (pc != null && _localStream != null) {
              final offer = await pc.createOffer();
              await pc.setLocalDescription(offer);
              await _send({'type': 'offer', 'from': localUserId, 'to': from, 'sdp': offer.sdp});
            }
          }
          break;
        case 'mute_request':
          if (!isHost && from == hostId) {
            for (final track in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
              track.enabled = false;
            }
            _micEnabled = false;
            onChanged();
          }
          break;
      }
    } catch (_) {
      // Connection failures are reflected as a friendly reconnect state in the room UI.
    }
  }

  Future<void> allowSpeaker(String peerId) async {
    await _send({'type': 'speaker_allowed', 'from': localUserId, 'to': peerId});
  }

  Future<void> muteAll() async {
    for (final entry in _peers.entries) {
      await _send({'type': 'mute_request', 'from': localUserId, 'to': entry.key});
    }
  }

  Future<void> _flushCandidates(String peerId, RTCPeerConnection pc) async {
    final pending = _pendingCandidates.remove(peerId) ?? [];
    for (final candidate in pending) {
      await pc.addCandidate(candidate);
    }
  }

  Future<void> _send(Map<String, dynamic> signal) async {
    final channel = _channel;
    if (channel == null || _disposed) return;
    await service.sendSignal(channel, signal);
  }

  Future<void> toggleMic() async {
    if (_localStream == null) await enableLocalMedia();
    _micEnabled = !_micEnabled;
    for (final track in _localStream!.getAudioTracks()) {
      track.enabled = _micEnabled;
    }
    onChanged();
  }

  Future<void> toggleCamera() async {
    if (_localStream == null) await enableLocalMedia();
    _cameraEnabled = !_cameraEnabled;
    for (final track in _localStream!.getVideoTracks()) {
      track.enabled = _cameraEnabled;
    }
    onChanged();
  }

  Future<void> flipCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? [];
    if (tracks.isNotEmpty) await Helper.switchCamera(tracks.first);
  }

  Future<void> dispose() async {
    _disposed = true;
    for (final pc in _peers.values) {
      await pc.close();
    }
    _peers.clear();
    _pendingCandidates.clear();
    _remoteReady.clear();
    for (final renderer in remoteRenderers.values) {
      renderer.srcObject = null;
      await renderer.dispose();
    }
    remoteRenderers.clear();
    for (final track in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _localStream?.dispose();
    _localStream = null;
    localRenderer.srcObject = null;
    await localRenderer.dispose();
    final channel = _channel;
    if (channel != null) await service.removeSignalChannel(channel);
    _channel = null;
  }
}

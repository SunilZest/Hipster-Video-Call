import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

const _methodChannel = MethodChannel('com.example.metting_hipster/chime');
const _eventChannel = EventChannel('com.example.metting_hipster/chime_events');

class ChimeEvent {
  final String type;
  final Map<String, dynamic> data;

  const ChimeEvent(this.type, this.data);

  factory ChimeEvent.fromMap(Map<dynamic, dynamic> map) {
    final type = map['type'] as String? ?? '';
    final data = Map<String, dynamic>.from(map)..remove('type');
    return ChimeEvent(type, data);
  }
}

class ChimeTileState {
  final int tileId;
  final String attendeeId;
  final bool isLocalTile;
  final bool isContentShare;

  const ChimeTileState({
    required this.tileId,
    required this.attendeeId,
    required this.isLocalTile,
    required this.isContentShare,
  });
}

/// Thin Flutter ↔ native bridge for Amazon Chime SDK.

class ChimeBridge {
  ChimeBridge._();

  static final ChimeBridge instance = ChimeBridge._();
  late final Stream<ChimeEvent> _events = _eventChannel
      .receiveBroadcastStream()
      .map((raw) => ChimeEvent.fromMap(raw as Map))
      .asBroadcastStream();

  Stream<ChimeTileState> get onTileAdded => _events
      .where((e) => e.type == 'onVideoTileAdded')
      .map(
        (e) => ChimeTileState(
          tileId: (e.data['tileId'] as num).toInt(),
          attendeeId: e.data['attendeeId'] as String? ?? '',
          isLocalTile: e.data['isLocalTile'] as bool? ?? false,
          isContentShare: e.data['isContentShare'] as bool? ?? false,
        ),
      );

  Stream<int> get onTileRemoved => _events
      .where((e) => e.type == 'onVideoTileRemoved')
      .map((e) => (e.data['tileId'] as num).toInt());

  Stream<List<String>> get onAttendeesJoined => _events
      .where((e) => e.type == 'onAttendeesJoined')
      .map((e) => List<String>.from(e.data['attendeeIds'] as List? ?? []));

  Stream<List<String>> get onAttendeesLeft => _events
      .where((e) => e.type == 'onAttendeesLeft')
      .map((e) => List<String>.from(e.data['attendeeIds'] as List? ?? []));

  Stream<bool> get onAudioSessionStarted =>
      _events.where((e) => e.type == 'onAudioSessionStarted').map((_) => true);

  Stream<int> get onAudioSessionStopped => _events
      .where((e) => e.type == 'onAudioSessionStopped')
      .map((e) => (e.data['statusCode'] as num?)?.toInt() ?? 0);

  Stream<ChimeEvent> get events => _events;

  Future<void> joinMeeting({
    required String meetingId,
    required String externalMeetingId,
    required String mediaRegion,
    required String audioHostUrl,
    required String audioFallbackUrl,
    required String signalingUrl,
    required String turnControlUrl,
    required String attendeeId,
    required String externalUserId,
    required String joinToken,
    bool videoOnly = false,
  }) async {
    await _methodChannel.invokeMethod<void>('joinMeeting', {
      'meetingId': meetingId,
      'externalMeetingId': externalMeetingId,
      'mediaRegion': mediaRegion,
      'audioHostUrl': audioHostUrl,
      'audioFallbackUrl': audioFallbackUrl,
      'signalingUrl': signalingUrl,
      'turnControlUrl': turnControlUrl,
      'attendeeId': attendeeId,
      'externalUserId': externalUserId,
      'joinToken': joinToken,
      'videoOnly': videoOnly,
    });
  }

  Future<void> leaveMeeting() =>
      _methodChannel.invokeMethod<void>('leaveMeeting');

  Future<void> mute() => _methodChannel.invokeMethod<void>('mute');
  Future<void> unmute() => _methodChannel.invokeMethod<void>('unmute');

  Future<void> startLocalVideo() =>
      _methodChannel.invokeMethod<void>('startLocalVideo');

  Future<void> stopLocalVideo() =>
      _methodChannel.invokeMethod<void>('stopLocalVideo');

  Future<void> switchCamera() =>
      _methodChannel.invokeMethod<void>('switchCamera');

  Future<void> bindVideoView(int tileId) =>
      _methodChannel.invokeMethod<void>('bindVideoView', {'tileId': tileId});

  Future<void> unbindVideoView(int tileId) =>
      _methodChannel.invokeMethod<void>('unbindVideoView', {'tileId': tileId});

  Future<bool> hasAudioPermission() async =>
      (await _methodChannel.invokeMethod<bool>('hasAudioPermission')) ?? false;

  Future<bool> hasVideoPermission() async =>
      (await _methodChannel.invokeMethod<bool>('hasVideoPermission')) ?? false;
}

class ChimeVideoView extends StatefulWidget {
  final int tileId;
  final double? width;
  final double? height;

  const ChimeVideoView({
    super.key,
    required this.tileId,
    this.width,
    this.height,
  });

  @override
  State<ChimeVideoView> createState() => _ChimeVideoViewState();
}

class _ChimeVideoViewState extends State<ChimeVideoView> {
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    ChimeBridge.instance.unbindVideoView(widget.tileId).catchError((_) {});
    super.dispose();
  }

  /// Retries bindVideoView with exponential back-off.
  /// The native [DefaultVideoRenderView] is registered in the factory's
  /// [viewRegistry] synchronously inside `create()`, but the platform-view
  /// surface can occasionally not be ready by the time `onPlatformViewCreated`
  /// fires (race between Flutter compositor and native thread).
  Future<void> _bindWithRetry({int attempt = 0}) async {
    if (_disposed) return;
    try {
      await ChimeBridge.instance.bindVideoView(widget.tileId);
      debugPrint('[ChimeVideoView] bindVideoView succeeded on attempt $attempt for tileId=${widget.tileId}');
    } catch (e) {
      if (_disposed) return;
      if (attempt >= 5) {
        debugPrint('[ChimeVideoView] bindVideoView failed after $attempt retries for tileId=${widget.tileId}: $e');
        return;
      }
      final delay = Duration(milliseconds: 100 * (1 << attempt)); // 100,200,400,800,1600 ms
      debugPrint('[ChimeVideoView] bindVideoView failed (attempt $attempt), retrying in ${delay.inMilliseconds}ms…');
      await Future<void>.delayed(delay);
      await _bindWithRetry(attempt: attempt + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AndroidView(
        viewType: 'com.example.metting_hipster/chime_video_view',
        creationParams: {'tileId': widget.tileId},
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (_) {
          // Use addPostFrameCallback so the view is fully composed before binding
          WidgetsBinding.instance.addPostFrameCallback((_) => _bindWithRetry());
        },
      ),
    );
  }
}

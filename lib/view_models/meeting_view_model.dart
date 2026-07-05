import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/meeting_model.dart';
import '../repositories/meeting_repository.dart';
import '../services/chime_bridge.dart';

export '../services/chime_bridge.dart' show ChimeTileState;

enum MeetingStatus { idle, joining, connected, disconnected }

class MeetingViewModel extends ChangeNotifier {
  final MeetingRepository _repository;
  final ChimeBridge _chime;

  /// Production constructor — uses real singletons.
  MeetingViewModel()
    : _repository = MeetingRepository(),
      _chime = ChimeBridge.instance;

  /// Test constructor — inject fakes / mocks.
  @visibleForTesting
  MeetingViewModel.forTest({
    required MeetingRepository repository,
    required ChimeBridge chime,
  }) : _repository = repository,
       _chime = chime;

  MeetingStatus _status = MeetingStatus.idle;
  MeetingResponse? _currentMeetingData;
  String? _errorMessage;

  // Active video tiles keyed by tileId
  final Map<int, ChimeTileState> _tiles = {};

  bool _isMicEnabled = true;
  bool _isCameraEnabled = true;

  final List<String> _eventLogs = [];

  StreamSubscription<ChimeTileState>? _tileAddedSub;
  StreamSubscription<int>? _tileRemovedSub;

  // ── Getters ──────────────────────────────────────────────────────────────────

  MeetingStatus get status => _status;
  MeetingResponse? get currentMeetingData => _currentMeetingData;
  String? get errorMessage => _errorMessage;
  bool get isMicEnabled => _isMicEnabled;
  bool get isCameraEnabled => _isCameraEnabled;
  List<String> get eventLogs => List.unmodifiable(_eventLogs);

  /// All currently active tiles (local + remote).
  List<ChimeTileState> get tiles => List.unmodifiable(_tiles.values);

  /// The local camera tile, or null when not yet available.
  ChimeTileState? get localTile =>
      _tiles.values.where((t) => t.isLocalTile).firstOrNull;

  /// Remote (non-local, non-content) tiles.
  List<ChimeTileState> get remoteTiles =>
      _tiles.values.where((t) => !t.isLocalTile && !t.isContentShare).toList();

  // ── Logging ───────────────────────────────────────────────────────────────────

  void _addLog(String event) {
    final ts = DateTime.now().toString().split(' ').last.substring(0, 8);
    _eventLogs.insert(0, '[$ts] $event');
    notifyListeners();
  }

  void _updateStatus(MeetingStatus s) {
    _status = s;
    _addLog('Meeting Status: ${s.name.toUpperCase()}');
    notifyListeners();
  }

  // ── Public actions ────────────────────────────────────────────────────────────

  Future<void> createMeetingInstance() async {
    _updateStatus(MeetingStatus.joining);
    _errorMessage = null;
    notifyListeners();

    try {
      await _ensurePermissions();
      _currentMeetingData = await _repository.requestMeeting(type: 'agent');
      _addLog(
        '✓ Meeting created. ID: ${_currentMeetingData!.data.meeting.meetingId}',
      );
      await _initializeChimeSession();
      _updateStatus(MeetingStatus.connected);
    } catch (e) {
      _errorMessage = e.toString();
      _addLog('Failed to create meeting: $_errorMessage');
      _updateStatus(MeetingStatus.disconnected);
      notifyListeners();
    }
  }

  Future<void> joinExistingMeeting(String inputToken, String role) async {
    _updateStatus(MeetingStatus.joining);
    _errorMessage = null;
    notifyListeners();

    try {
      String meetingId = inputToken;
      Map<String, dynamic>? injectedPlacement;
      String? injectedRegion;
      String? injectedExternalMeetingId;
      
      if (inputToken.contains('|')) {
        final parts = inputToken.split('|');
        meetingId = parts[0];
        try {
          final jsonStr = utf8.decode(base64Decode(parts[1]));
          final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
          // New format: wrapper object with mediaPlacement, mediaRegion, externalMeetingId
          if (decoded.containsKey('mediaPlacement')) {
            injectedPlacement = decoded['mediaPlacement'] as Map<String, dynamic>?;
            injectedRegion = decoded['mediaRegion'] as String?;
            injectedExternalMeetingId = decoded['externalMeetingId'] as String?;
          } else {
            // Legacy format: the entire object IS the mediaPlacement
            injectedPlacement = decoded;
          }
        } catch (e) {
          _addLog('Failed to decode connection data from token: $e');
        }
      }

      await _ensurePermissions();
      _currentMeetingData = await _repository.requestMeeting(
        type: role,
        meetingId: meetingId,
        injectedPlacement: injectedPlacement,
        injectedRegion: injectedRegion,
        injectedExternalMeetingId: injectedExternalMeetingId,
      );
      _addLog('Participant joined as $role');
      await _initializeChimeSession(videoOnly: false);
      _updateStatus(MeetingStatus.connected);
    } catch (e) {
      _errorMessage = e.toString();
      _addLog('Failed to join meeting: $_errorMessage');
      _updateStatus(MeetingStatus.disconnected);
      notifyListeners();
    }
  }

  Future<void> toggleMicrophone() async {
    _isMicEnabled = !_isMicEnabled;
    notifyListeners();
    try {
      if (_isMicEnabled) {
        await _chime.unmute();
        _addLog('Microphone enabled');
      } else {
        await _chime.mute();
        _addLog('Microphone disabled');
      }
    } catch (e) {
      _addLog('Microphone toggle failed: $e');
      _isMicEnabled = !_isMicEnabled; // revert
      notifyListeners();
    }
  }

  Future<void> toggleCamera() async {
    _isCameraEnabled = !_isCameraEnabled;
    notifyListeners();
    try {
      if (_isCameraEnabled) {
        await _chime.startLocalVideo();
        _addLog('Camera enabled');
      } else {
        await _chime.stopLocalVideo();
        _addLog('Camera disabled');
      }
    } catch (e) {
      _addLog('Camera toggle failed: $e');
      _isCameraEnabled = !_isCameraEnabled; // revert
      notifyListeners();
    }
  }

  Future<void> switchCamera() async {
    try {
      await _chime.switchCamera();
      _addLog('Camera switched');
    } catch (e) {
      _addLog('Switch camera failed: $e');
    }
  }

  Future<void> leaveMeeting() async {
    _cancelTileSubscriptions();

    try {
      await _chime.leaveMeeting();
      _addLog('Left Chime meeting');
    } catch (e) {
      _addLog('Leave meeting (already stopped?): $e');
    }

    _tiles.clear();
    _currentMeetingData = null;
    _isMicEnabled = true;
    _isCameraEnabled = true;
    _addLog('Meeting ended / Participant left');
    _updateStatus(MeetingStatus.disconnected);
  }

  // ── Permission handling ───────────────────────────────────────────────────────

  /// Requests microphone + camera (used by Create Meeting — full audio+video).
  Future<void> _ensurePermissions() async {
    final required = [Permission.microphone, Permission.camera];
    _addLog('Requesting microphone & camera permissions…');
    await _requestAndValidate(required);
    _addLog('All required permissions granted');
  }

  /// Requests camera only (used by Join as Client — video-only, no mic needed).
  Future<void> _ensureCameraPermission() async {
    _addLog('Requesting camera permission…');
    await _requestAndValidate([Permission.camera]);
    _addLog('Camera permission granted');
  }

  Future<void> _requestAndValidate(List<Permission> permissions) async {
    final statuses = await permissions.request();
    final denied = <String>[];
    final permanentlyDenied = <String>[];

    for (final entry in statuses.entries) {
      final name = entry.key == Permission.microphone ? 'Microphone' : 'Camera';
      _addLog('  $name → ${entry.value.name}');
      if (entry.value.isPermanentlyDenied) {
        permanentlyDenied.add(name);
      } else if (!entry.value.isGranted) {
        denied.add(name);
      }
    }

    if (permanentlyDenied.isNotEmpty) {
      _addLog(
        '⚠️ Permanently denied: ${permanentlyDenied.join(', ')} — opening settings',
      );
      await openAppSettings();
      throw Exception(
        '${permanentlyDenied.join(' & ')} permission permanently denied. '
        'Please enable it in App Settings and try again.',
      );
    }
    if (denied.isNotEmpty) {
      throw Exception(
        '${denied.join(' & ')} permission denied. '
        'Please allow access to continue.',
      );
    }
  }

  // ── Internal session setup ────────────────────────────────────────────────────

  Future<void> _initializeChimeSession({bool videoOnly = false}) async {
    if (_currentMeetingData == null) {
      throw Exception('Cannot join Chime session without meeting data.');
    }

    final meeting = _currentMeetingData!.data.meeting;
    final attendee = _currentMeetingData!.data.attendee;
    final mp = meeting.mediaPlacement ?? {};

    _addLog('📍 MediaPlacement keys: ${mp.keys.toList()}');

    final audioHostUrl = _lookup(mp, 'AudioHostUrl') ?? '';
    final audioFallbackUrl = _lookup(mp, 'AudioFallbackUrl') ?? '';
    final signalingUrl = _lookup(mp, 'SignalingUrl') ?? '';
    final turnControlUrl = _lookup(mp, 'TurnControlUrl') ?? '';

    _addLog('AudioHostUrl: $audioHostUrl');
    _addLog('SignalingUrl: $signalingUrl');
    if (videoOnly) _addLog('Joining in video-only mode (no audio client)');

    _subscribeTileEvents();

    await _chime.joinMeeting(
      meetingId: meeting.meetingId,
      externalMeetingId: meeting.externalMeetingId ?? meeting.meetingId,
      mediaRegion: meeting.mediaRegion ?? 'us-east-1',
      audioHostUrl: audioHostUrl,
      audioFallbackUrl: audioFallbackUrl,
      signalingUrl: signalingUrl,
      turnControlUrl: turnControlUrl,
      attendeeId: attendee.attendeeId,
      externalUserId: attendee.externalUserId,
      joinToken: attendee.joinToken,
      videoOnly: videoOnly,
    );

    _addLog('✓ Joined Amazon Chime meeting');

    // Start local video after a delay to give the Chime WebRTC session
    // time to fully negotiate before the camera capture begins.
    Future.delayed(const Duration(milliseconds: 1500), () async {
      try {
        await _chime.startLocalVideo();
        _isCameraEnabled = true;
        _addLog('Local video started');
        notifyListeners();
      } catch (e) {
        _addLog('⚠️ Local video unavailable: $e');
      }
    });
  }

  void _subscribeTileEvents() {
    _tileAddedSub = _chime.onTileAdded.listen((tile) {
      _addLog(
        'Tile added – id:${tile.tileId} '
        'local:${tile.isLocalTile} attendee:${tile.attendeeId}',
      );
      _tiles[tile.tileId] = tile;
      notifyListeners();
    });

    _tileRemovedSub = _chime.onTileRemoved.listen((tileId) {
      _addLog('Tile removed – id:$tileId');
      _tiles.remove(tileId);
      notifyListeners();
    });
  }

  void _cancelTileSubscriptions() {
    _tileAddedSub?.cancel();
    _tileRemovedSub?.cancel();
    _tileAddedSub = null;
    _tileRemovedSub = null;
  }

  // ── Media placement key lookup ────────────────────────────────────────────────

  String? _lookup(Map<String, dynamic> mp, String key) {
    final normalized = <String, dynamic>{
      for (final e in mp.entries) e.key.toLowerCase(): e.value,
    };
    for (final candidate in [
      key,
      key.toLowerCase(),
      _lowerCamel(key),
      _snakeCase(key),
    ]) {
      final v = normalized[candidate.toLowerCase()];
      if (v != null) return v.toString();
    }
    return null;
  }

  String _lowerCamel(String v) {
    if (v.isEmpty) return v;
    final words = v
        .split(RegExp(r'_|(?=[A-Z])'))
        .where((w) => w.isNotEmpty)
        .toList();
    return words.first.toLowerCase() +
        words
            .skip(1)
            .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
            .join();
  }

  String _snakeCase(String v) => v
      .replaceAllMapped(
        RegExp(r'[A-Z]'),
        (m) => '_${m.group(0)!.toLowerCase()}',
      )
      .replaceFirst('_', '');

  @override
  void dispose() {
    _cancelTileSubscriptions();
    super.dispose();
  }
}

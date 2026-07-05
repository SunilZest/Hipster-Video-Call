import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../view_models/meeting_view_model.dart';
import '../services/chime_bridge.dart';

class MeetingScreen extends StatelessWidget {
  const MeetingScreen({super.key});

  static const Color _brandBlack = Color(0xFF121214);
  static const Color _brandPink = Color(0xFFE91E63);
  static const Color _brandRed = Color(0xFFD32F2F);

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MeetingViewModel>();

    return Scaffold(
      backgroundColor: _brandBlack,
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'HIPSTER VIDEO CALL',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                letterSpacing: 2.0,
                fontSize: 16,
              ),
            ),
           
            if (vm.currentMeetingData != null)
              GestureDetector(
                onTap: () {
                  final meeting = vm.currentMeetingData!.data.meeting;
                  String joinCode = meeting.meetingId;
                  if (meeting.mediaPlacement != null) {
                    try {
                      final fullMeetingData = {
                        'mediaPlacement': meeting.mediaPlacement,
                        'mediaRegion': meeting.mediaRegion,
                        'externalMeetingId': meeting.externalMeetingId,
                      };
                      final mpJson = jsonEncode(fullMeetingData);
                      final mpBase64 = base64Encode(utf8.encode(mpJson));
                      joinCode = '${meeting.meetingId}|$mpBase64';
                    } catch (e) {
                      debugPrint('Failed to encode MediaPlacement: $e');
                    }
                  }
                  
                  Clipboard.setData(ClipboardData(text: joinCode));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Room ID copied!'),
                      duration: Duration(seconds: 2),
                      backgroundColor: Color(0xFFE91E63),
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      vm.currentMeetingData!.data.meeting.meetingId,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.copy_rounded,
                      size: 11,
                      color: Colors.white54,
                    ),
                  ],
                ),
              ),
          ],
        ),
        centerTitle: true,
        elevation: 4,
        shadowColor: _brandPink.withAlpha(50),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_brandPink, _brandRed],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
          ),
          onPressed: () async {
            await vm.leaveMeeting();
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ),
      body: Column(
        children: [
          Expanded(child: _VideoGrid(vm: vm)),
          _EventLogPanel(logs: vm.eventLogs),
          _ControlBar(vm: vm),
        ],
      ),
    );
  }
}

class _VideoGrid extends StatelessWidget {
  final MeetingViewModel vm;
  const _VideoGrid({required this.vm});

  @override
  Widget build(BuildContext context) {
    final localTile = vm.localTile;
    final remoteTiles = vm.remoteTiles;

    // Neither camera is ready yet — show connecting spinner
    if (localTile == null && remoteTiles.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFE91E63)),
              strokeWidth: 3,
            ),
            SizedBox(height: 16),
            Text(
              'Connecting…',
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
          ],
        ),
      );
    }

    // 1:1 call: remote fills screen, local is PiP overlay
    if (remoteTiles.isNotEmpty) {
      return Stack(
        children: [
          // Remote video fills the entire area
          ChimeVideoView(
            tileId: remoteTiles.first.tileId,
            width: double.infinity,
            height: double.infinity,
          ),

          // Local camera as PiP in bottom-right corner
          if (localTile != null)
            Positioned(
              right: 12,
              bottom: 12,
              child: _LocalVideoTile(tileState: localTile),
            ),

          // If remote is showing but local hasn't started — small badge
          if (localTile == null)
            Positioned(
              right: 12,
              bottom: 12,
              child: Container(
                width: 100,
                height: 140,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1F),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFE91E63),
                    width: 1.5,
                  ),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.videocam_off_rounded,
                      color: Colors.white38,
                      size: 28,
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Camera\nStarting…',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    // Local camera is ready but remote hasn't joined yet
    // Show local camera full-screen with a "waiting" badge
    return Stack(
      children: [
        if (localTile != null)
          ChimeVideoView(
            tileId: localTile.tileId,
            width: double.infinity,
            height: double.infinity,
          ),

        // Waiting badge in top-center
        Positioned(
          top: 16,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color(0xFFE91E63),
                      ),
                      strokeWidth: 2,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Waiting for other participant…',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LocalVideoTile extends StatelessWidget {
  final ChimeTileState tileState;
  const _LocalVideoTile({required this.tileState});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 100,
        height: 140,
        decoration: BoxDecoration(
          border: Border.all(
            color: const Color(0xFFE91E63),
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10.5),
          child: ChimeVideoView(tileId: tileState.tileId),
        ),
      ),
    );
  }
}


// Event log

class _EventLogPanel extends StatefulWidget {
  final List<String> logs;
  const _EventLogPanel({required this.logs});

  @override
  State<_EventLogPanel> createState() => _EventLogPanelState();
}

class _EventLogPanelState extends State<_EventLogPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      height: _expanded ? 160 : 36,
      color: const Color(0xFF1A1A1F),
      child: Column(
        children: [
          // Toggle row
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.terminal_rounded,
                    color: Color(0xFFE91E63),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Event Log',
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_up,
                    color: Colors.white38,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
          // Log entries
          if (_expanded)
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                reverse: false,
                itemCount: widget.logs.length,
                itemBuilder: (_, i) => Text(
                  widget.logs[i],
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Control bar
class _ControlBar extends StatelessWidget {
  final MeetingViewModel vm;
  const _ControlBar({required this.vm});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1F),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(80),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Microphone toggle
          _CircleButton(
            icon: vm.isMicEnabled ? Icons.mic_rounded : Icons.mic_off_rounded,
            label: vm.isMicEnabled ? 'Mute' : 'Unmute',
            active: vm.isMicEnabled,
            onTap: vm.toggleMicrophone,
          ),

          // Camera toggle
          _CircleButton(
            icon: vm.isCameraEnabled
                ? Icons.videocam_rounded
                : Icons.videocam_off_rounded,
            label: vm.isCameraEnabled ? 'Cam Off' : 'Cam On',
            active: vm.isCameraEnabled,
            onTap: vm.toggleCamera,
          ),

          // Switch camera
          _CircleButton(
            icon: Icons.flip_camera_android_rounded,
            label: 'Flip',
            active: true,
            onTap: vm.switchCamera,
          ),

          // End call
          _CircleButton(
            icon: Icons.call_end_rounded,
            label: 'Leave',
            active: false,
            activeColor: Colors.red,
            inactiveColor: Colors.red,
            onTap: () async {
              await vm.leaveMeeting();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback? onTap;

  const _CircleButton({
    required this.icon,
    required this.label,
    required this.active,
    this.activeColor = const Color(0xFFE91E63),
    this.inactiveColor = const Color(0xFF333340),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = active ? activeColor : inactiveColor;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: bg.withAlpha(80),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

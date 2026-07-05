import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../view_models/meeting_view_model.dart';
import 'meeting_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _idController = TextEditingController();

  // ── Palette ────────────────────────────────────────────────────────────────
  static const Color _brandBlack = Color(0xFF121214);
  static const Color _brandPink = Color(0xFFE91E63);
  static const Color _brandRed = Color(0xFFD32F2F);
  static const Color _inputBg = Color(0xFF1E1E24);

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  // ── Navigation helper ──────────────────────────────────────────────────────
  // Reads the viewModel AFTER the async action finishes so the error/status
  // reflects the latest state, not the snapshot from widget build time.
  void _goToMeeting() {
    final vm = context.read<MeetingViewModel>();
    if (vm.errorMessage == null && vm.status == MeetingStatus.connected) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MeetingScreen()),
      );
    }
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _createMeeting() async {
    await context.read<MeetingViewModel>().createMeetingInstance();
    if (!mounted) return;

    final vm = context.read<MeetingViewModel>();
    if (vm.errorMessage != null || vm.status != MeetingStatus.connected) return;

    final meeting = vm.currentMeetingData?.data.meeting;
    String displayId = meeting?.meetingId ?? '';
    String joinCode = displayId;
    
    if (meeting?.mediaPlacement != null) {
      try {
        final fullMeetingData = {
          'mediaPlacement': meeting!.mediaPlacement,
          'mediaRegion': meeting.mediaRegion,
          'externalMeetingId': meeting.externalMeetingId,
        };
        final mpJson = jsonEncode(fullMeetingData);
        final mpBase64 = base64Encode(utf8.encode(mpJson));
        joinCode = '$displayId|$mpBase64';
      } catch (e) {
        debugPrint('Failed to encode MediaPlacement: $e');
      }
    }
    
    await _showMeetingIdDialog(displayId: displayId, fullCode: joinCode);
    if (mounted) _goToMeeting();
  }

  Future<void> _showMeetingIdDialog({required String displayId, required String fullCode}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Meeting Created!',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Share this Room ID with participants:',
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF121214),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _brandPink, width: 1.5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      displayId,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.copy_rounded,
                      color: _brandPink,
                      size: 20,
                    ),
                    tooltip: 'Copy ID',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: fullCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Room ID copied!'),
                          duration: Duration(seconds: 2),
                          backgroundColor: Color(0xFFE91E63),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Enter Meeting',
              style: TextStyle(
                color: _brandPink,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _joinMeeting() async {
    final id = _idController.text.trim();
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a Room ID first.'),
          backgroundColor: _brandRed,
        ),
      );
      return;
    }
    await context.read<MeetingViewModel>().joinExistingMeeting(id, 'client');
    if (mounted) _goToMeeting();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<MeetingViewModel>();
    final isJoining = viewModel.status == MeetingStatus.joining;

    return Scaffold(
      backgroundColor: _brandBlack,
      appBar: AppBar(
        title: const Text(
          'HIPSTER VIDEO CALL',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: 2.0,
            fontSize: 20,
          ),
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
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 20.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Error banner ───────────────────────────────────────────
                if (viewModel.errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: _brandRed.withAlpha(30),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _brandRed, width: 1.5),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.error_outline, color: _brandPink),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            viewModel.errorMessage!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // ── Create Meeting button ─────────────────────────────────
                _GradientButton(
                  label: 'Create Meeting Room',
                  icon: Icons.video_call_rounded,
                  enabled: !isJoining,
                  onTap: isJoining ? null : _createMeeting,
                ),

                // ── Divider ───────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Divider(color: Colors.grey[800], thickness: 1.5),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14.0),
                        child: Text(
                          'OR JOIN WITH ROOM ID',
                          style: TextStyle(
                            color: _brandPink,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(color: Colors.grey[800], thickness: 1.5),
                      ),
                    ],
                  ),
                ),

                // ── Room ID text field ────────────────────────────────────
                TextField(
                  controller: _idController,
                  enabled: !isJoining,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                  cursorColor: _brandPink,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => isJoining ? null : _joinMeeting(),
                  decoration: InputDecoration(
                    labelText: 'Enter Room ID',
                    labelStyle: TextStyle(
                      color: Colors.grey[400],
                      fontSize: 14,
                    ),
                    floatingLabelStyle: const TextStyle(
                      color: _brandPink,
                      fontWeight: FontWeight.bold,
                    ),
                    hintText: 'Paste meeting ID here…',
                    hintStyle: TextStyle(color: Colors.grey[600], fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.tag_rounded,
                      color: _brandPink,
                    ),
                    filled: true,
                    fillColor: _inputBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: Colors.grey[800]!,
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _brandPink, width: 2),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: Colors.grey[900]!,
                        width: 1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Join as Client button ─────────────────────────────────
                OutlinedButton(
                  onPressed: isJoining ? null : _joinMeeting,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: isJoining ? Colors.grey : _brandPink,
                      width: 2,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    backgroundColor: _brandPink.withAlpha(15),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.login_rounded, size: 22, color: _brandPink),
                      SizedBox(width: 10),
                      Text(
                        'Join as Client',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Loading indicator ─────────────────────────────────────
                if (isJoining)
                  const Padding(
                    padding: EdgeInsets.only(top: 32.0),
                    child: Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(_brandPink),
                        strokeWidth: 3.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Reusable gradient button ──────────────────────────────────────────────────

class _GradientButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;

  const _GradientButton({
    required this.label,
    required this.icon,
    required this.enabled,
    this.onTap,
  });

  static const Color _brandPink = Color(0xFFE91E63);
  static const Color _brandRed = Color(0xFFD32F2F);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: enabled
              ? [_brandPink, _brandRed]
              : [Colors.grey[800]!, Colors.grey[700]!],
        ),
        boxShadow: [
          if (enabled)
            BoxShadow(
              color: _brandPink.withAlpha(80),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: Colors.white),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

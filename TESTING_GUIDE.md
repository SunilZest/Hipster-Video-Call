# Testing Guide - Amazon Chime Video Call App

## 🚀 Quick Test Instructions

### Prerequisites
- 2 Android devices (or 1 device + 1 emulator)
- Both devices on the same network (or internet access)
- Camera permission ready to grant

---

## 📱 Test Scenario 1: Create and Join Meeting

### Device A (Host) Steps:
1. Launch the app
2. Tap **"Create Meeting Room"**
3. ✅ Permission dialog appears → Grant **Microphone** + **Camera**
4. ✅ Meeting created → Dialog shows Room ID (e.g., `abc-123-def-456`)
5. 📋 **Copy the Room ID** (or write it down)
6. Tap **"Enter Meeting"**
7. ✅ Your video appears in **bottom-right corner** (small PiP tile)
8. ✅ Event log shows: "Meeting Status: CONNECTED"

### Device B (Client) Steps:
1. Launch the app
2. Paste the Room ID from Device A into the text field
3. Tap **"Join as Client"**
4. ✅ Permission dialog appears → Grant **Camera** ONLY (no microphone)
5. ✅ Joined as video-only client
6. ✅ You see Device A's video (full screen)
7. ✅ Device A sees your video (in grid or full screen)

### Expected Results:
- ✅ Device A sees 2 tiles: Local (PiP) + Remote (Device B)
- ✅ Device B sees 2 tiles: Local (PiP) + Remote (Device A)
- ✅ No "Audio fail to start" errors
- ✅ Client joined without microphone permission

---

## 🎥 Test Scenario 2: Video Controls

### On Both Devices:

#### Toggle Camera
1. Tap the **Camera icon** (videocam)
2. ✅ Icon changes to `videocam_off`
3. ✅ Video stops (tile shows black or stays visible but frozen)
4. ✅ Remote participant sees your video stop
5. Tap again → Video resumes

#### Flip Camera (Front ↔ Back)
1. Tap the **Flip icon** (flip_camera_android)
2. ✅ Camera switches instantly
3. ✅ Remote participant sees the new view

#### Microphone (Host Only)
1. On Device A (Host), tap **Mic icon**
2. ✅ Icon changes to `mic_off`
3. ✅ Event log: "Microphone disabled"
4. Tap again → Unmute
5. **Note**: Device B (Client) cannot control microphone (video-only mode)

---

## 🛑 Test Scenario 3: Leave Meeting

### On Any Device:
1. Tap the **Leave** button (red phone icon)
2. ✅ Video stops
3. ✅ Returns to home screen
4. ✅ Event log: "Meeting ended / Participant left"
5. ✅ Remote participant sees your tile disappear

### Rejoin (No Errors)
1. From home screen, tap "Create Meeting Room" again (or rejoin existing)
2. ✅ No "Audio fail to start" error
3. ✅ Session starts cleanly

---

## 📋 Verification Checklist

### Build & Installation
- [ ] `flutter build apk --debug` → Success (no errors)
- [ ] APK installed on Device A
- [ ] APK installed on Device B

### Create Meeting (Device A)
- [ ] "Create Meeting Room" button works
- [ ] Permission dialogs appear (Microphone + Camera)
- [ ] Meeting ID displayed in dialog
- [ ] Copy button works (Room ID copied to clipboard)
- [ ] "Enter Meeting" navigates to meeting screen
- [ ] Local video appears in bottom-right corner (PiP)
- [ ] Control bar shows 4 buttons: Mute, Cam, Flip, Leave

### Join as Client (Device B)
- [ ] Room ID text field accepts input
- [ ] "Join as Client" button works
- [ ] Permission dialog appears (Camera ONLY, no microphone)
- [ ] Client joins successfully
- [ ] No "Audio fail to start" error
- [ ] Local video appears (PiP)
- [ ] Remote video (Device A) appears on screen

### Video Tiles
- [ ] Local tile: 100x140px, bottom-right, rounded corners
- [ ] Remote tile (1 participant): Full screen
- [ ] Remote tiles (2+ participants): 2-column grid
- [ ] Tiles update when camera toggled
- [ ] Tiles disappear when participant leaves

### Controls (Both Devices)
- [ ] Camera toggle works (on → off → on)
- [ ] Flip camera works (front ↔ back)
- [ ] Microphone toggle works (Host only)
- [ ] Leave button works (stops session, returns to home)

### Event Log
- [ ] Event log panel is collapsible (tap to expand/collapse)
- [ ] Events appear: "Meeting Status: CONNECTED"
- [ ] Events appear: "Tile added"
- [ ] Events appear: "Camera enabled/disabled"
- [ ] Timestamps are correct (HH:MM:SS format)

### Error Handling
- [ ] Empty Room ID → SnackBar: "Please enter a Room ID first."
- [ ] Invalid Room ID → Error banner: "Meeting request failed"
- [ ] Permission denied → Error message with "Open Settings" guidance
- [ ] Network error → Error banner with server error code

---

## 🐛 Common Issues & Solutions

### Issue 1: "Audio fail to start" on Client Join
**Symptom**: PlatformException(JOIN_ERROR, Audio fail to start, null, null)

**Cause**: Client join is trying to start audio client without microphone permission.

**Solution**: ✅ Already fixed in code! Client joins with `videoOnly: true`.

**Verify**: Check `meeting_view_model.dart` → `joinExistingMeeting()`:
```dart
await _chime.joinMeeting(..., videoOnly: true);
```

---

### Issue 2: No Video Appears
**Symptom**: Black screen or no tiles visible

**Possible Causes**:
1. Camera permission denied
2. Native view not binding
3. Network issue (cannot reach Chime servers)

**Debug Steps**:
1. Check event log for "Tile added" messages
2. Check logcat for `ChimeMethodChannel` errors:
   ```bash
   adb logcat | grep -i chime
   ```
3. Verify camera permission granted in Settings → Apps → metting_hipster → Permissions

---

### Issue 3: APK Build Fails
**Symptom**: `Execution failed for task ':app:checkDebugAarMetadata'`

**Cause**: Incorrect SDK version or Maven coordinates

**Verify**: Check `android/app/build.gradle.kts`:
```kotlin
implementation("software.aws.chimesdk:amazon-chime-sdk-media:0.25.3")
implementation("software.aws.chimesdk:amazon-chime-sdk:0.25.4")
```

**Solution**: Run `flutter clean` then `flutter build apk --debug`

---

### Issue 4: "MediaPlacement missing" Error
**Symptom**: Logs show "MediaPlacement keys: []"

**Cause**: Client join response doesn't include MediaPlacement

**Solution**: ✅ Already fixed! Repository auto-fetches full details:
```dart
if (type == 'client' && mediaPlacement == null) {
  final fullDetails = await _fetchFullMeetingDetails(meetingId);
  // Merge placement + attendee token
}
```

---

## 📊 Logcat Debugging

### View Chime SDK Logs
```bash
adb logcat | grep -E "ChimeMethodChannel|DefaultAudioClientController|DefaultVideoClientController"
```

### Expected Logs (Successful Join)
```
D/ChimeMethodChannel: onMethodCall: joinMeeting
I/ChimeMethodChannel: videoOnly=true — skipping audio init
I/ChimeMethodChannel: Joined video-only (no audio client): abc-123
D/ChimeMethodChannel: videoTileAdded tileId=1 local=true
D/ChimeMethodChannel: videoTileAdded tileId=2 local=false
```

### Error Logs to Watch For
```
E/ChimeMethodChannel: handleJoin failed: ...
E/DefaultAudioClientController: Current audio client state INITIALIZED is invalid to stop audio
```

---

## 🎬 Video Recording (Optional)

For bug reports or demos, record the test session:

### Android Screen Recording
```bash
adb shell screenrecord /sdcard/chime_test.mp4
# Perform test actions (max 3 minutes)
# Stop with Ctrl+C
adb pull /sdcard/chime_test.mp4
```

---

## ✅ Success Criteria

### Minimum Working Test
- [x] Device A creates meeting
- [x] Device B joins with Room ID
- [x] Both devices see each other's video
- [x] No "Audio fail to start" error
- [x] Leave meeting works on both devices

### Full Feature Test
- [x] All controls work (mute, camera, flip, leave)
- [x] Event log shows all events
- [x] Permissions handled gracefully
- [x] Rejoining works without errors
- [x] Multiple clients can join (3+ devices)

---

## 🔄 Regression Testing

After any code changes, verify:

1. **Compilation**: `flutter analyze` → 0 issues
2. **Build**: `flutter build apk --debug` → Success
3. **Basic Flow**: Create → Join → Leave
4. **Permissions**: Grant → Deny → Reopen app
5. **Network**: WiFi → Mobile Data → Airplane mode (expect graceful error)

---

## 📞 Support

### Logs to Collect for Bug Reports
1. Flutter logs: `flutter logs > flutter_output.txt`
2. Android logs: `adb logcat > android_logcat.txt`
3. Screenshots of error dialogs
4. Steps to reproduce

### Files to Check
- `lib/services/chime_bridge.dart` → MethodChannel calls
- `android/app/src/main/kotlin/.../ChimeMethodChannel.kt` → Native implementation
- `lib/view_models/meeting_view_model.dart` → Business logic
- `lib/repositories/meeting_repository.dart` → API calls

---

## 🎉 Test Complete!

If all checks pass:
- ✅ Implementation is working correctly
- ✅ Ready for production deployment
- ✅ No flutter_amazon_chime plugin needed

**Next Steps**: 
1. Test on different Android versions (7.0, 10, 12, 14)
2. Test edge cases (network drop, permission revoke mid-call)
3. Performance testing (4+ participants, long duration calls)
4. iOS implementation (separate native bridge)

---

**Happy Testing!** 🚀

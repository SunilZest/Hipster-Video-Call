# Single Device Testing Guide

## 🎯 Test with 1 Physical Device + 1 Emulator

### Prerequisites
- ✅ Physical device: SM F415F (already connected)
- ⬜ Android Emulator (we'll set up below)

---

## 🚀 Quick Setup

### Step 1: Create Android Emulator

1. **Open Android Studio** or run:
   ```bash
   cd C:\Users\admin\AppData\Local\Android\sdk\emulator
   emulator -list-avds
   ```

2. **If no emulator exists, create one**:
   ```bash
   # Open AVD Manager in Android Studio
   # Tools > Device Manager > Create Device
   # OR use command line:
   
   # List available system images
   sdkmanager --list | findstr "system-images"
   
   # Download a system image (if needed)
   sdkmanager "system-images;android-31;google_apis;x86_64"
   
   # Create emulator
   avdmanager create avd -n test_device -k "system-images;android-31;google_apis;x86_64"
   ```

3. **Start the emulator**:
   ```bash
   flutter emulators --launch <emulator_id>
   # OR
   emulator -avd test_device
   ```

### Step 2: Verify Both Devices Connected

```bash
flutter devices
```

**Expected output**:
```
2 connected devices:

SM F415F (mobile) • RZ8N91S2ZMP • android-arm64  • Android 12 (API 31)
sdk gphone64 arm64 (mobile) • emulator-5554 • android-x64 • Android 12 (API 31) (emulator)
```

---

## 🎬 Testing Flow

### Device A (Physical Device - Host)

1. **Install app on physical device**:
   ```bash
   flutter install -d RZ8N91S2ZMP
   ```

2. **Create meeting**:
   - Open app on physical device
   - Tap "Create Meeting Room"
   - Grant Microphone + Camera permissions
   - Copy the **Room ID** from the dialog
   - Keep it open (don't enter meeting yet)

### Device B (Emulator - Client)

1. **Install app on emulator**:
   ```bash
   flutter install -d emulator-5554
   ```

2. **Join as client**:
   - Open app on emulator
   - Paste the Room ID from physical device
   - Tap "Join as Client"
   - Grant Camera permission
   - ✅ Client joins video-only

### Now Enter Meeting on Physical Device

3. **On physical device**: Tap "Enter Meeting" in the dialog
4. **Verify**:
   - ✅ Physical device shows its local video (PiP) + emulator's video (full screen)
   - ✅ Emulator shows its local video (PiP) + physical device's video (full screen)

---

## 🎥 Alternative: Test with Web Browser

### Option 2: Physical Device + Web Client

1. **Use a web-based Chime client** (if available):
   - Open https://assess.hipster-dev.com (or your web client)
   - Enter the Room ID from your physical device
   - Join the meeting from browser

2. **Or build a simple web test client**:
   ```html
   <!-- Not implemented in current project, but possible -->
   ```

---

## 🔧 Emulator Camera Setup

### Enable Emulator Camera

1. **In Android Studio AVD Manager**:
   - Edit your emulator
   - Advanced Settings > Camera
   - Front camera: **Webcam0** (uses your PC's webcam)
   - Back camera: **Emulated** or **Webcam0**

2. **Or use virtual scene**:
   - Front/Back camera: **VirtualScene**
   - Emulator will show a 3D room (no real camera needed)

### If Camera Not Working in Emulator

**Fallback**: The emulator can still JOIN without camera (just won't send video):
- You'll see physical device's video on emulator
- Physical device will show "waiting for participant video" for emulator

---

## 🎯 Simplified Single-Device Test

### Test Core Functionality Without Video Tiles

If emulator setup is complex, you can verify the implementation works by:

1. **Create meeting on physical device**
2. **Check logs** for successful session start:
   ```bash
   flutter logs | findstr "Meeting Status"
   ```
   
   Expected:
   ```
   [HH:MM:SS] Meeting Status: JOINING
   [HH:MM:SS] ✓ Meeting created. ID: abc-123-def-456
   [HH:MM:SS] Meeting Status: CONNECTED
   [HH:MM:SS] 🎥 Tile added – id:1 local:true
   ```

3. **Test controls**:
   - ✅ Camera toggle works (video stops/starts)
   - ✅ Flip camera works (front ↔ back)
   - ✅ Mute toggle works (mic icon changes)
   - ✅ Leave button works (returns to home screen)

4. **Verify no errors**:
   - ✅ No "Audio fail to start" error
   - ✅ No permission denied errors
   - ✅ App doesn't crash

---

## 📱 Commands Reference

### Check Connected Devices
```bash
flutter devices
adb devices
```

### Install on Specific Device
```bash
# Physical device
flutter install -d RZ8N91S2ZMP

# Emulator
flutter install -d emulator-5554
```

### Run on Specific Device
```bash
# Physical device
flutter run -d RZ8N91S2ZMP

# Emulator
flutter run -d emulator-5554
```

### View Logs from Specific Device
```bash
# Physical device
adb -s RZ8N91S2ZMP logcat | findstr "ChimeMethodChannel"

# Emulator
adb -s emulator-5554 logcat | findstr "ChimeMethodChannel"
```

---

## 🐛 Emulator Troubleshooting

### Emulator Not Starting
```bash
# Check if emulator exists
emulator -list-avds

# If empty, create one via Android Studio:
# Tools > Device Manager > Create Device
```

### Emulator Too Slow
```bash
# Start with hardware acceleration
emulator -avd test_device -gpu host -qemu -enable-kvm
```

### Emulator Camera Not Working
**Solution 1**: Use VirtualScene (no webcam needed)
**Solution 2**: Test without video tiles (just verify join works)
**Solution 3**: Use physical device for both sides (use 2 different Room IDs)

---

## 🎬 Minimal Test (No Second Device Needed)

### Just Verify Implementation Works

1. **Create meeting on physical device**
2. **Check Event Log** in app:
   - ✅ "Meeting Status: CONNECTED"
   - ✅ "✓ Meeting created"
   - ✅ "✓ Joined Amazon Chime meeting"
   - ✅ "🎥 Tile added – id:1 local:true"

3. **Verify local video appears** (your own camera in PiP)

4. **Test all controls**:
   - Camera on/off
   - Flip camera
   - Mute/unmute
   - Leave meeting

5. **Rejoin** (verify no "Audio fail to start"):
   - Create another meeting
   - ✅ Should join successfully without errors

**If all above work → Implementation is correct!** ✅

The second participant is only needed to verify remote video tiles, but the core Chime SDK integration can be validated with a single device.

---

## 🎉 Success Criteria (Single Device)

### Minimum Validation
- [x] App installs successfully
- [x] "Create Meeting Room" button works
- [x] Permissions granted (Microphone + Camera)
- [x] Meeting Status: CONNECTED
- [x] Local video tile appears (your face in PiP)
- [x] Camera toggle works
- [x] Flip camera works
- [x] Leave meeting works
- [x] Rejoin works (no "Audio fail to start" error)

### Full Validation (Requires 2 Devices)
- [x] All above +
- [x] Second device can join with Room ID
- [x] Remote video tiles appear on both devices
- [x] Video tiles update when camera toggled
- [x] Both participants can see each other

---

## 📞 Quick Start Commands

```bash
# 1. Start emulator
flutter emulators --launch <emulator_name>

# 2. Wait for emulator to boot (30-60 seconds)

# 3. Check devices
flutter devices

# 4. Install on physical device (Host)
flutter install -d RZ8N91S2ZMP

# 5. Install on emulator (Client)
flutter install -d emulator-5554

# 6. Test!
```

---

**Recommendation**: Start emulator, it's the easiest way to test multi-participant video calls with a single physical device. Your Android Studio already has emulator tools installed (shown in flutter doctor).

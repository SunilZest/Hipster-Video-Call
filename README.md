# Hipster Video Call

A Flutter-based real-time 1:1 video calling application powered by **Amazon Chime SDK** for Android. Features a modern dark UI with a pink/red gradient theme, two-way audio and video, and a clever workaround for backend `MediaPlacement` API issues using encoded Room IDs.

---

## Table of Contents

- [Prerequisites](#-prerequisites)
- [Project Structure](#-project-structure)
- [How to Run](#-how-to-run)
- [App Flow (User Journey)](#-app-flow-user-journey)
- [Architecture Overview](#-architecture-overview)
- [Key Implementation Details](#-key-implementation-details)
- [The Room ID Injection Workaround](#-the-room-id-injection-workaround)
- [Video Call UI States](#-video-call-ui-states)
- [Native Android Bridge](#-native-android-bridge)
- [Troubleshooting](#-troubleshooting)
- [Dependencies](#-dependencies)

---

## Prerequisites

Before running this project, make sure you have:

| Tool | Version |
|------|---------|
| Flutter SDK | `^3.11.3` |
| Dart SDK | `^3.11.3` |
| Android Studio / VS Code | Latest |
| Android Device or Emulator | API 21+ (Android 5.0+) |
| Java JDK | 11 or higher |

> **Note:** This app currently **only supports Android**.

---

## Project Structure

```
metting_hipster/
├── lib/
│   ├── main.dart                         # App entry point
│   ├── models/
│   │   └── meeting_model.dart            # Data models (MeetingResponse, MeetingDetails, etc.)
│   ├── repositories/
│   │   └── meeting_repository.dart       # API calls to backend, MediaPlacement injection
│   ├── services/
│   │   └── chime_bridge.dart             # Flutter ↔ Native Kotlin bridge (MethodChannel + EventChannel)
│   ├── view_models/
│   │   └── meeting_view_model.dart       # State management (Provider pattern), session logic
│   └── views/
│       ├── home_screen.dart              # Landing page: Create / Join meeting
│       └── meeting_screen.dart           # Active call UI: video grid, controls, event log
│
└── android/
    └── app/src/main/kotlin/com/example/metting_hipster/
        ├── MainActivity.kt               # Flutter activity, registers channels & platform views
        ├── ChimeMethodChannel.kt         # All Chime SDK operations (join, leave, video, audio)
        └── ChimeVideoViewFactory.kt      # PlatformView factory for rendering video tiles
```

---

## How to Run

### 1. Clone / Open the project

```bash
cd d:\projects\assigmment_test\metting_hipster
```

### 2. Get dependencies

```bash
flutter pub get
```

### 3. Connect an Android device

Enable **USB Debugging** on your Android phone:  
`Settings → Developer Options → USB Debugging → ON`

Verify your device is detected:

```bash
flutter devices
```

### 4. Run the app

```bash
# Run on a specific device by ID
flutter run -d <device-id>

# Example:
flutter run -d RZ8N91S2ZMP

# Or run on all connected devices simultaneously (for testing 1:1 call)
flutter run -d all
```

### 5. For a 1:1 call test (two phones)

Open **two separate terminals** and run the app on each device:

```bash
# Terminal 1 – Host phone
flutter run -d <device-id-1>

# Terminal 2 – Client phone
flutter run -d <device-id-2>
```

---

## App Flow (User Journey)

### Host creates a meeting room:

```
HomeScreen
  └── Tap "Create Meeting Room"
        ├── Requests microphone + camera permissions
        ├── Calls backend API: POST /api/meetings?type=agent
        ├── Receives MeetingId + AttendeeId + JoinToken + MediaPlacement
        ├── Joins the Chime session natively (audio + video)
        ├── Encodes MediaPlacement into a Base64 Room ID
        └── Shows popup dialog with the Room ID
              └── Host taps the COPY ICON (must use icon, not text selection)
                    └── Full encoded Room ID is copied to clipboard
                          └── Tap "Enter Meeting" → MeetingScreen (live call)
```

### Client joins using Room ID:

```
HomeScreen
  └── Paste Room ID into text field → Tap "Join as Client"
        ├── Parses Room ID: splits on "|" separator
        │     ├── Part 1: MeetingId (UUID)
        │     └── Part 2: Base64-decoded wrapper JSON with:
        │           ├── mediaPlacement (AudioHostUrl, SignalingUrl, TurnControlUrl, etc.)
        │           ├── mediaRegion (e.g., "ap-southeast-1")
        │           └── externalMeetingId
        ├── Calls backend API: POST /api/meetings?type=client&meeting_id=<id>
        ├── Backend returns AttendeeId + JoinToken
        ├── Injects the decoded MediaPlacement (bypassing missing backend data)
        ├── Joins the Chime session natively (audio + video)
        └── Navigates to MeetingScreen (live call)
```

---

## Architecture Overview

The app follows **MVVM (Model-View-ViewModel)** with the **Provider** package for state management.

```
┌──────────────┐     watches      ┌─────────────────────┐
│  HomeScreen  │ ←──────────────  │   MeetingViewModel  │
│ MeetingScreen│  notifyListeners │  (ChangeNotifier)   │
└──────┬───────┘                  └──────────┬──────────┘
       │                                     │ calls
       │ user actions                        ▼
       │                          ┌─────────────────────┐
       └────────────────────────► │  MeetingRepository  │
                                  │  (HTTP API layer)   │
                                  └──────────┬──────────┘
                                             │ calls
                                             ▼
                                  ┌─────────────────────┐
                                  │    ChimeBridge       │
                                  │  (MethodChannel)    │
                                  └──────────┬──────────┘
                                             │ invokes
                                             ▼
                                  ┌─────────────────────┐
                                  │ ChimeMethodChannel   │
                                  │    (Kotlin/Native)  │
                                  │  Amazon Chime SDK   │
                                  └─────────────────────┘
```

### Layer Responsibilities

| Layer | File | Responsibility |
|-------|------|----------------|
| **View** | `home_screen.dart`, `meeting_screen.dart` | UI rendering, user input, navigation |
| **ViewModel** | `meeting_view_model.dart` | State, business logic, permission handling, Room ID parsing |
| **Repository** | `meeting_repository.dart` | HTTP API calls, MediaPlacement injection |
| **Service** | `chime_bridge.dart` | Flutter ↔ Native Kotlin bridge abstraction |
| **Native** | `ChimeMethodChannel.kt` | Actual Amazon Chime SDK calls (join, audio, video) |
| **PlatformView** | `ChimeVideoViewFactory.kt` | Renders native `DefaultVideoRenderView` inside Flutter widget tree |

---

## Key Implementation Details

### 1. `main.dart` – App Entry Point

```dart
runApp(
  ChangeNotifierProvider(
    create: (_) => MeetingViewModel(),
    child: const MaterialApp(home: HomeScreen()),
  ),
);
```

- Wraps the entire app in a single `ChangeNotifierProvider` so both `HomeScreen` and `MeetingScreen` share the same `MeetingViewModel` state.

---

### 2. `meeting_model.dart` – Data Models

Defines the response structure from the backend API:

```
MeetingResponse
 └── MeetingData
       ├── MeetingDetails
       │     ├── meetingId          (UUID from Chime)
       │     ├── externalMeetingId  (custom string)
       │     ├── mediaRegion        (e.g., "ap-southeast-1")
       │     └── mediaPlacement     (Map: AudioHostUrl, SignalingUrl, etc.)
       └── AttendeeDetails
             ├── attendeeId
             ├── externalUserId
             └── joinToken
```

The `fromJson()` factory handles **both PascalCase and camelCase** keys since the backend returns inconsistent naming (e.g., `MeetingId` vs `meetingId`).

---

### 3. `meeting_repository.dart` – API Layer

Makes `POST` requests to:
```
https://assess.hipster-dev.com/api/meetings?type=<agent|client>&meeting_id=<id>
```

**Special logic for `type=client`:**
1. Calls the API to get the attendee token.
2. Checks if the API response includes `MediaPlacement` URLs.
3. If missing (backend bug), uses the **injected** placement from the decoded Room ID.
4. Applies `injectedRegion` and `injectedExternalMeetingId` from the decoded Room ID to ensure correct AWS routing.

---

### 4. `meeting_view_model.dart` – State & Session Logic

**Key states:**
```dart
enum MeetingStatus { idle, joining, connected, disconnected }
```

**Key getters:**
```dart
ChimeTileState? get localTile     // Your own camera tile
List<ChimeTileState> get remoteTiles  // Other participants' tiles
```

**Session initialization flow (`_initializeChimeSession`):**
1. Extracts `audioHostUrl`, `signalingUrl`, `turnControlUrl` from `mediaPlacement` using case-insensitive key lookup.
2. Calls `ChimeBridge.joinMeeting(...)` with all session parameters.
3. After 500ms delay, calls `startLocalVideo()` to turn on the camera (delay ensures native session is fully ready).
4. Subscribes to tile events (`onTileAdded`, `onTileRemoved`) to update the video grid reactively.

---

### 5. `chime_bridge.dart` – Flutter ↔ Native Bridge

Communicates over two channels:

| Channel | Type | Direction | Purpose |
|---------|------|-----------|---------|
| `com.example.metting_hipster/chime` | `MethodChannel` | Flutter → Native | Commands: join, leave, mute, start/stop video |
| `com.example.metting_hipster/chime_events` | `EventChannel` | Native → Flutter | Events: tile added/removed, session started/stopped |

**Key methods exposed:**
```dart
ChimeBridge.instance.joinMeeting(...)   // Start a session
ChimeBridge.instance.startLocalVideo() // Turn on camera
ChimeBridge.instance.mute()            // Mute mic
ChimeBridge.instance.switchCamera()    // Flip front/back
ChimeBridge.instance.leaveMeeting()    // End session
```

**`ChimeVideoView` widget:** A Flutter widget backed by a native `AndroidView`. Each video tile (local or remote) is rendered by an instance of this widget. The `tileId` maps it to a specific Chime video stream.

---

## The Room ID Injection Workaround

> This is the most critical piece of the architecture.

### Problem
The backend API (`/api/meetings?type=client`) returns a valid `AttendeeId` and `JoinToken`, but **does not return `MediaPlacement` (the AWS server URLs)** for client participants. Without `MediaPlacement`, the Chime SDK cannot connect to any media server, causing `PlatformException(join_error, Audio fail to start)`.

### Solution: Encoded Room ID

**On the HOST side** (when the meeting is created, `HomeScreen._createMeeting`):

```dart
// The host's API response DOES include MediaPlacement
final fullMeetingData = {
  'mediaPlacement': meeting.mediaPlacement,  // Map with server URLs
  'mediaRegion': meeting.mediaRegion,        // e.g., "ap-southeast-1"
  'externalMeetingId': meeting.externalMeetingId,
};

// Encode it all as Base64
final mpJson = jsonEncode(fullMeetingData);
final mpBase64 = base64Encode(utf8.encode(mpJson));

// Produce the full Room ID: "<UUID>|<Base64Data>"
final joinCode = '$meetingId|$mpBase64';
```

**The dialog shows only the short UUID visually**, but the **copy button copies the full encoded string**.

---

**On the CLIENT side** (when joining, `MeetingViewModel.joinExistingMeeting`):

```dart
// Split the Room ID on "|"
final parts = inputToken.split('|');
final meetingId = parts[0];  // Pure UUID

// Decode the Base64 blob
final jsonStr = utf8.decode(base64Decode(parts[1]));
final decoded = jsonDecode(jsonStr);

// Extract all three fields
injectedPlacement = decoded['mediaPlacement'];
injectedRegion = decoded['mediaRegion'];
injectedExternalMeetingId = decoded['externalMeetingId'];
```

These are then passed to `MeetingRepository.requestMeeting()`, which patches the API response with the correct placement data before handing off to the Chime SDK.

> **IMPORTANT:** Clients must always paste the **full encoded Room ID** (copied using the pink copy button). The short UUID alone is not enough.

---

## Video Call UI States

The `MeetingScreen` uses `_VideoGrid` which has three distinct states:

### State 1 – Connecting (no tiles yet)
```
┌─────────────────────┐
│                     │
│     ◌ Connecting…   │  ← Spinner + text
│                     │
└─────────────────────┘
```

### State 2 – Local camera ready, waiting for remote
```
┌─────────────────────┐
│  ○ Waiting for      │  ← Badge at top
│    other participant│
│                     │
│   [Your camera      │  ← Your own camera fills full screen
│    full screen]     │
└─────────────────────┘
```

### State 3 – Both participants connected ✅
```
┌─────────────────────┐
│                     │
│  [Remote camera     │  ← Other person fills full screen
│   full screen]      │
│              ┌────┐ │
│              │You │ │  ← Your camera as PiP (pink border)
│              └────┘ │
└─────────────────────┘
```

---

## Native Android Bridge

### `ChimeMethodChannel.kt`

The core Kotlin class that interfaces with the Amazon Chime SDK.

**`handleJoin()`:**
1. Validates `RECORD_AUDIO` permission.
2. Tears down any existing session.
3. Builds a `MeetingSessionConfiguration` using the provided URLs and credentials.
4. Creates a `DefaultMeetingSession`.
5. Registers `VideoTileObserver`, `AudioVideoObserver`, and `RealtimeObserver`.
6. Calls `audioVideo.start()` to begin the full audio+video session.
7. Calls `audioVideo.startRemoteVideo()` to receive remote streams.

**Events sent to Flutter via `EventChannel`:**
| Event | Trigger |
|-------|---------|
| `onVideoTileAdded` | A new video stream is available (local or remote) |
| `onVideoTileRemoved` | A video stream ended |
| `onAudioSessionStarted` | Audio connection established |
| `onAudioSessionStopped` | Session ended |
| `onAttendeesJoined` | A participant joined the room |
| `onAttendeesLeft` | A participant left the room |





## Dependencies

### Flutter (Dart)

| Package | Version | Purpose |
|---------|---------|---------|
| `provider` | `^6.1.2` | State management (MVVM) |
| `http` | `^1.2.1` | HTTP API calls to backend |
| `permission_handler` | `^11.3.1` | Runtime camera & microphone permissions |
| `cupertino_icons` | `^1.0.8` | Icon assets |

### Android (Kotlin / Gradle)

| Library | Purpose |
|---------|---------|
| `amazon-chime-sdk-media` | Core Chime audio/video SDK |
| `amazon-chime-sdk` | Chime session management |

### Dev Dependencies

| Package | Purpose |
|---------|---------|
| `mockito` | Unit testing with mocks |
| `build_runner` | Code generation for mockito |
| `flutter_lints` | Code quality / lint rules |

---

## API Reference

**Base URL:** `https://assess.hipster-dev.com/api`  
**Auth Header:** `x-api-key: qxsm2peuW5ZiMz5Nq7DS`

### Create Meeting (Host)
```http
POST /api/meetings?type=agent
Content-Type: application/json
x-api-key: <key>

Body: {}
```

**Response:**
```json
{
  "status": "success",
  "data": {
    "meeting": {
      "MeetingId": "...",
      "MediaRegion": "ap-southeast-1",
      "MediaPlacement": {
        "AudioHostUrl": "...",
        "AudioFallbackUrl": "...",
        "SignalingUrl": "...",
        "TurnControlUrl": "..."
      }
    },
    "attendee": {
      "AttendeeId": "...",
      "JoinToken": "...",
      "ExternalUserId": "agent"
    }
  }
}
```

### Join Meeting (Client)
```http
POST /api/meetings?type=client&meeting_id=<uuid>
Content-Type: application/json
x-api-key: <key>

Body: {}
```

**Response:**
```json
{
  "status": "success",
  "data": {
    "meeting": { "MeetingId": "..." },
    "attendee": {
      "AttendeeId": "...",
      "JoinToken": "...",
      "ExternalUserId": "client"
    }
  }
}
```

> The client API response intentionally **omits** `MediaPlacement`. This is handled by the Room ID injection workaround described above.

---

## 📝 License

This project is private and intended for internal use / assignment purposes only.

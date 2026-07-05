package com.example.metting_hipster

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import com.amazonaws.services.chime.sdk.meetings.audiovideo.AttendeeInfo
import com.amazonaws.services.chime.sdk.meetings.audiovideo.AudioVideoFacade
import com.amazonaws.services.chime.sdk.meetings.audiovideo.AudioVideoObserver
import com.amazonaws.services.chime.sdk.meetings.audiovideo.SignalUpdate
import com.amazonaws.services.chime.sdk.meetings.audiovideo.VolumeUpdate
import com.amazonaws.services.chime.sdk.meetings.audiovideo.video.RemoteVideoSource
import com.amazonaws.services.chime.sdk.meetings.audiovideo.video.VideoTileObserver
import com.amazonaws.services.chime.sdk.meetings.audiovideo.video.VideoTileState
import com.amazonaws.services.chime.sdk.meetings.realtime.RealtimeObserver
import com.amazonaws.services.chime.sdk.meetings.session.Attendee
import com.amazonaws.services.chime.sdk.meetings.session.CreateAttendeeResponse
import com.amazonaws.services.chime.sdk.meetings.session.CreateMeetingResponse
import com.amazonaws.services.chime.sdk.meetings.session.DefaultMeetingSession
import com.amazonaws.services.chime.sdk.meetings.session.MediaPlacement
import com.amazonaws.services.chime.sdk.meetings.session.Meeting
import com.amazonaws.services.chime.sdk.meetings.session.MeetingSessionConfiguration
import com.amazonaws.services.chime.sdk.meetings.session.MeetingSessionStatus
import com.amazonaws.services.chime.sdk.meetings.utils.logger.ConsoleLogger
import com.amazonaws.services.chime.sdk.meetings.utils.logger.LogLevel
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

private const val TAG = "ChimeMethodChannel"
private const val METHOD_CHANNEL = "com.example.metting_hipster/chime"
private const val EVENT_CHANNEL  = "com.example.metting_hipster/chime_events"

class ChimeMethodChannel(
    private val activity: Activity,
    flutterEngine: FlutterEngine,
) : MethodChannel.MethodCallHandler {

    private val methodChannel = MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL
    )
    private val eventChannel = EventChannel(
        flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL
    )

    private var eventSink: EventChannel.EventSink? = null
    private val logger = ConsoleLogger(LogLevel.DEBUG)
    private val mainHandler = Handler(Looper.getMainLooper())

    // Single-thread executor: join/leave run off the main thread so the
    // audio device has time to release between sessions.
    private val executor = Executors.newSingleThreadExecutor()

    private var meetingSession: DefaultMeetingSession? = null
    private var sessionStarted = false

    // Audio focus request handle (API 26+)
    private var audioFocusRequest: AudioFocusRequest? = null

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                eventSink = sink
            }
            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
    }

    // ── MethodCallHandler ────────────────────────────────────────────────────

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        Log.d(TAG, "onMethodCall: ${call.method}")
        when (call.method) {
            "joinMeeting"        -> handleJoin(call, result)
            "leaveMeeting"       -> handleLeave(result)
            "mute"               -> handleMute(true, result)
            "unmute"             -> handleMute(false, result)
            "startLocalVideo"    -> handleLocalVideo(true, result)
            "stopLocalVideo"     -> handleLocalVideo(false, result)
            "bindVideoView"      -> handleBindVideoView(call, result)
            "unbindVideoView"    -> handleUnbindVideoView(call, result)
            "switchCamera"       -> handleSwitchCamera(result)
            "hasAudioPermission" -> result.success(hasPermission(Manifest.permission.RECORD_AUDIO))
            "hasVideoPermission" -> result.success(hasPermission(Manifest.permission.CAMERA))
            else                 -> result.notImplemented()
        }
    }

    // ── Join ─────────────────────────────────────────────────────────────────

    private fun handleJoin(call: MethodCall, result: MethodChannel.Result) {
        val args          = call.arguments as Map<*, *>
        val videoOnly     = args["videoOnly"] as? Boolean ?: false

        // Only enforce RECORD_AUDIO when the caller wants audio
        if (!videoOnly && !hasPermission(Manifest.permission.RECORD_AUDIO)) {
            result.error("JOIN_ERROR",
                "RECORD_AUDIO permission not granted — allow microphone and retry.", null)
            return
        }

        val meetingId         = args["meetingId"] as String
        val externalMeetingId = args["externalMeetingId"] as? String ?: meetingId
        val mediaRegion       = args["mediaRegion"] as? String ?: "us-east-1"
        val audioHostUrl      = args["audioHostUrl"] as String
        val audioFallbackUrl  = args["audioFallbackUrl"] as? String ?: ""
        val signalingUrl      = args["signalingUrl"] as String
        val turnControlUrl    = args["turnControlUrl"] as String
        val attendeeId        = args["attendeeId"] as String
        val externalUserId    = args["externalUserId"] as String
        val joinToken         = args["joinToken"] as String

        executor.execute {
            try {
                teardownSessionInternal()

                if (!videoOnly) {
                    // Let Chime SDK handle audio focus and mode internally
                } else {
                    Log.i(TAG, "videoOnly=true — skipping audio init")
                }

                val config = MeetingSessionConfiguration(
                    CreateMeetingResponse(
                        Meeting(
                            externalMeetingId,
                            MediaPlacement(
                                audioHostUrl, audioFallbackUrl,
                                signalingUrl, turnControlUrl
                            ),
                            mediaRegion,
                            meetingId
                        )
                    ),
                    CreateAttendeeResponse(
                        Attendee(attendeeId, externalUserId, joinToken)
                    )
                )

                val session = DefaultMeetingSession(config, logger, activity)
                meetingSession = session
                val av = session.audioVideo

                av.addVideoTileObserver(videoTileObserver)

                if (!videoOnly) {
                    // Full mode: audio + video observers, start audio client
                    av.addAudioVideoObserver(audioVideoObserver)
                    av.addRealtimeObserver(realtimeObserver)
                }

                // av.start() is ALWAYS required — it initialises the Chime
                // WebRTC session and is the prerequisite for video tiles to fire.
                // In video-only mode we skip audio observers but still need start().
                av.start()
                sessionStarted = true

                if (!videoOnly) {
                    Log.i(TAG, "av.start() succeeded (audio+video): $meetingId")
                } else {
                    Log.i(TAG, "av.start() succeeded (video-only, no audio client): $meetingId")
                }

                av.startRemoteVideo()
                mainHandler.post { result.success(null) }

            } catch (e: Exception) {
                Log.e(TAG, "handleJoin failed: ${e.message}", e)
                meetingSession = null
                sessionStarted = false
                if (!videoOnly) {
                    // Let Chime SDK handle audio focus release
                }
                mainHandler.post { result.error("JOIN_ERROR", e.message, null) }
            }
        }
    }

    // ── Leave ────────────────────────────────────────────────────────────────

    private fun handleLeave(result: MethodChannel.Result) {
        executor.execute {
            teardownSessionInternal()
            mainHandler.post { result.success(null) }
        }
    }

    // ── Teardown (always called on executor thread) ───────────────────────────

    private fun teardownSessionInternal() {
        val session = meetingSession ?: return
        if (sessionStarted) {
            try {
                session.audioVideo.stop()
                Log.i(TAG, "Session stopped cleanly")
                // Give the native audio client time to wind down its threads
                Thread.sleep(500)
            } catch (e: Exception) {
                Log.w(TAG, "stop() threw (ignoring): ${e.message}")
            }
        } else {
            Log.i(TAG, "Session discarded without stop() (never started)")
        }
        meetingSession = null
        sessionStarted = false
    }

    // ── Audio focus helpers ───────────────────────────────────────────────────

    private fun requestAudioFocus() {
        val am = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setAcceptsDelayedFocusGain(false)
                .setOnAudioFocusChangeListener { /* handled by Chime SDK */ }
                .build()
            audioFocusRequest = req
            val res = am.requestAudioFocus(req)
            Log.d(TAG, "requestAudioFocus result=$res")
        } else {
            @Suppress("DEPRECATION")
            am.requestAudioFocus(null,
                AudioManager.STREAM_VOICE_CALL,
                AudioManager.AUDIOFOCUS_GAIN)
        }
    }

    private fun abandonAudioFocus() {
        val am = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
            audioFocusRequest = null
        } else {
            @Suppress("DEPRECATION")
            am.abandonAudioFocus(null)
        }
    }

    private fun setAudioModeInternal(mode: Int) {
        try {
            val am = activity.getSystemService(Activity.AUDIO_SERVICE) as AudioManager
            am.mode = mode
        } catch (e: Exception) {
            Log.w(TAG, "setAudioMode($mode) failed: ${e.message}")
        }
    }

    // ── Audio ────────────────────────────────────────────────────────────────

    private fun handleMute(mute: Boolean, result: MethodChannel.Result) {
        try {
            val av = requireAV()
            if (mute) av.realtimeLocalMute() else av.realtimeLocalUnmute()
            result.success(null)
        } catch (e: Exception) {
            result.error("AUDIO_ERROR", e.message, null)
        }
    }

    // ── Video ────────────────────────────────────────────────────────────────

    private fun handleLocalVideo(start: Boolean, result: MethodChannel.Result) {
        try {
            val av = requireAV()
            if (start) av.startLocalVideo() else av.stopLocalVideo()
            result.success(null)
        } catch (e: Exception) {
            result.error("VIDEO_ERROR", e.message, null)
        }
    }

    private fun handleSwitchCamera(result: MethodChannel.Result) {
        try {
            requireAV().switchCamera()
            result.success(null)
        } catch (e: Exception) {
            result.error("CAMERA_ERROR", e.message, null)
        }
    }

    private fun handleBindVideoView(call: MethodCall, result: MethodChannel.Result) {
        try {
            val args   = call.arguments as Map<*, *>
            val tileId = (args["tileId"] as Number).toInt()
            val view   = ChimeVideoViewFactory.getView(tileId)
            if (view != null) {
                requireAV().bindVideoView(view, tileId)
                result.success(null)
            } else {
                result.error("BIND_ERROR", "No view registered for tileId=$tileId", null)
            }
        } catch (e: Exception) {
            result.error("BIND_ERROR", e.message, null)
        }
    }

    private fun handleUnbindVideoView(call: MethodCall, result: MethodChannel.Result) {
        try {
            val args   = call.arguments as Map<*, *>
            val tileId = (args["tileId"] as Number).toInt()
            requireAV().unbindVideoView(tileId)
            result.success(null)
        } catch (e: Exception) {
            result.error("UNBIND_ERROR", e.message, null)
        }
    }

    // ── Observers ────────────────────────────────────────────────────────────

    private val audioVideoObserver = object : AudioVideoObserver {
        override fun onAudioSessionStartedConnecting(reconnecting: Boolean) =
            sendEvent("onAudioSessionStartedConnecting", mapOf("reconnecting" to reconnecting))

        override fun onAudioSessionStarted(reconnecting: Boolean) =
            sendEvent("onAudioSessionStarted", mapOf("reconnecting" to reconnecting))

        override fun onAudioSessionDropped() =
            sendEvent("onAudioSessionDropped", emptyMap())

        override fun onAudioSessionStopped(sessionStatus: MeetingSessionStatus) =
            sendEvent("onAudioSessionStopped",
                mapOf("statusCode" to (sessionStatus.statusCode?.value ?: 0)))

        override fun onAudioSessionCancelledReconnect() =
            sendEvent("onAudioSessionCancelledReconnect", emptyMap())

        override fun onConnectionRecovered() =
            sendEvent("onConnectionRecovered", emptyMap())

        override fun onConnectionBecamePoor() =
            sendEvent("onConnectionBecamePoor", emptyMap())

        override fun onVideoSessionStartedConnecting() =
            sendEvent("onVideoSessionStartedConnecting", emptyMap())

        override fun onVideoSessionStarted(sessionStatus: MeetingSessionStatus) =
            sendEvent("onVideoSessionStarted",
                mapOf("statusCode" to (sessionStatus.statusCode?.value ?: 0)))

        override fun onVideoSessionStopped(sessionStatus: MeetingSessionStatus) =
            sendEvent("onVideoSessionStopped",
                mapOf("statusCode" to (sessionStatus.statusCode?.value ?: 0)))

        override fun onRemoteVideoSourceAvailable(sources: List<RemoteVideoSource>) =
            sendEvent("onRemoteVideoSourcesAvailable",
                mapOf("attendeeIds" to sources.map { it.attendeeId }))

        override fun onRemoteVideoSourceUnavailable(sources: List<RemoteVideoSource>) =
            sendEvent("onRemoteVideoSourcesUnavailable",
                mapOf("attendeeIds" to sources.map { it.attendeeId }))

        override fun onCameraSendAvailabilityUpdated(available: Boolean) =
            sendEvent("onCameraSendAvailabilityUpdated", mapOf("available" to available))
    }

    private val realtimeObserver = object : RealtimeObserver {
        override fun onVolumeChanged(volumeUpdates: Array<VolumeUpdate>) {}
        override fun onSignalStrengthChanged(signalUpdates: Array<SignalUpdate>) {}

        override fun onAttendeesJoined(attendeeInfo: Array<AttendeeInfo>) =
            sendEvent("onAttendeesJoined",
                mapOf("attendeeIds" to attendeeInfo.map { it.attendeeId }))

        override fun onAttendeesLeft(attendeeInfo: Array<AttendeeInfo>) =
            sendEvent("onAttendeesLeft",
                mapOf("attendeeIds" to attendeeInfo.map { it.attendeeId }))

        override fun onAttendeesDropped(attendeeInfo: Array<AttendeeInfo>) =
            sendEvent("onAttendeesDropped",
                mapOf("attendeeIds" to attendeeInfo.map { it.attendeeId }))

        override fun onAttendeesMuted(attendeeInfo: Array<AttendeeInfo>) =
            sendEvent("onAttendeesMuted",
                mapOf("attendeeIds" to attendeeInfo.map { it.attendeeId }))

        override fun onAttendeesUnmuted(attendeeInfo: Array<AttendeeInfo>) =
            sendEvent("onAttendeesUnmuted",
                mapOf("attendeeIds" to attendeeInfo.map { it.attendeeId }))
    }

    private val videoTileObserver = object : VideoTileObserver {
        override fun onVideoTileAdded(tileState: VideoTileState) {
            Log.d(TAG, "videoTileAdded tileId=${tileState.tileId} local=${tileState.isLocalTile}")
            sendEvent("onVideoTileAdded", mapOf(
                "tileId"         to tileState.tileId,
                "attendeeId"     to tileState.attendeeId,
                "isLocalTile"    to tileState.isLocalTile,
                "isContentShare" to tileState.isContent,
            ))
        }

        override fun onVideoTileRemoved(tileState: VideoTileState) {
            Log.d(TAG, "videoTileRemoved tileId=${tileState.tileId}")
            sendEvent("onVideoTileRemoved", mapOf(
                "tileId"     to tileState.tileId,
                "attendeeId" to tileState.attendeeId,
            ))
        }

        override fun onVideoTilePaused(tileState: VideoTileState) =
            sendEvent("onVideoTilePaused", mapOf("tileId" to tileState.tileId))

        override fun onVideoTileResumed(tileState: VideoTileState) =
            sendEvent("onVideoTileResumed", mapOf("tileId" to tileState.tileId))

        override fun onVideoTileSizeChanged(tileState: VideoTileState) {}
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private fun requireAV(): AudioVideoFacade =
        meetingSession?.audioVideo
            ?: throw IllegalStateException("No active meeting session")

    private fun hasPermission(permission: String): Boolean =
        ContextCompat.checkSelfPermission(activity, permission) ==
                PackageManager.PERMISSION_GRANTED

    private fun sendEvent(type: String, data: Map<String, Any?>) {
        val payload = mutableMapOf<String, Any?>("type" to type)
        payload.putAll(data)
        mainHandler.post { eventSink?.success(payload) }
    }

    fun dispose() {
        methodChannel.setMethodCallHandler(null)
        executor.execute {
            teardownSessionInternal()
        }
        executor.shutdown()
    }
}

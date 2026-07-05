package com.example.metting_hipster

import android.content.Context
import android.util.Log
import com.amazonaws.services.chime.sdk.meetings.audiovideo.video.DefaultVideoRenderView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

private const val TAG = "ChimeVideoViewFactory"

/**
 * Registers a Flutter PlatformView backed by Chime's DefaultVideoRenderView.
 *
 * Flutter side creates it with:
 *   AndroidView(viewType: 'com.example.metting_hipster/chime_video_view',
 *               creationParams: {'tileId': tileId}, ...)
 *
 * After creation Flutter calls the MethodChannel 'bindVideoView' with the same
 * tileId so the native AudioVideoFacade can start rendering into the surface.
 */
class ChimeVideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    companion object {
        // Registry: tileId → view (populated when the platform view is created)
        private val viewRegistry = mutableMapOf<Int, DefaultVideoRenderView>()

        fun getView(tileId: Int): DefaultVideoRenderView? = viewRegistry[tileId]
        fun removeView(tileId: Int) { viewRegistry.remove(tileId) }
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val tileId = (params?.get("tileId") as? Number)?.toInt() ?: viewId
        Log.d(TAG, "Creating video view for tileId=$tileId")

        val renderView = DefaultVideoRenderView(context)
        viewRegistry[tileId] = renderView

        return object : PlatformView {
            override fun getView() = renderView
            override fun dispose() {
                Log.d(TAG, "Disposing video view for tileId=$tileId")
                viewRegistry.remove(tileId)
            }
        }
    }
}

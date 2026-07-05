package com.example.metting_hipster

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    private var chimeChannel: ChimeMethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register the MethodChannel + EventChannel bridge
        chimeChannel = ChimeMethodChannel(this, flutterEngine)

        // Register the native video view factory
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.example.metting_hipster/chime_video_view",
            ChimeVideoViewFactory()
        )
    }

    override fun onDestroy() {
        chimeChannel?.dispose()
        chimeChannel = null
        super.onDestroy()
    }
}

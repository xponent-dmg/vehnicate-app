package com.vehnway.app

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.EventChannel

/**
 * Keeps one Flutter engine for the whole app process instead of one per
 * screen. Closing the app window (swiping it away, or closing the floating
 * window) then leaves a running trip recording, as long as the "Trip is
 * recording" notification's service keeps the process alive.
 */
object EngineHolder {
    private var engine: FlutterEngine? = null

    fun get(context: Context): FlutterEngine {
        engine?.let { return it }
        val app = context.applicationContext
        // Registers the plugins too.
        val e = FlutterEngine(app)
        // Once per engine: the sensors must not hang on to a closed screen.
        EventChannel(
            e.dartExecutor.binaryMessenger,
            SensorEventChannel.CHANNEL_NAME
        ).setStreamHandler(SensorEventChannel(app))
        e.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault()
        )
        engine = e
        return e
    }
}

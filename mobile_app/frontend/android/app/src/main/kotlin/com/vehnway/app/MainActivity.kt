package com.vehnway.app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    
    private var sensorEventChannel: SensorEventChannel? = null
    private var widgetChannel: MethodChannel? = null

    // Set when the home screen widget opened the app; Dart consumes it once.
    private var startDrivePending = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Reopening from Recents replays the old intent; that isn't a tap.
        val fromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) notePending(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (notePending(intent)) widgetChannel?.invokeMethod("startDrive", null)
    }

    private fun notePending(intent: Intent?): Boolean {
        if (intent?.action != StartDriveWidget.ACTION_START_DRIVE) return false
        startDrivePending = true
        return true
    }
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Setup sensor event channel
        sensorEventChannel = SensorEventChannel(this)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SensorEventChannel.CHANNEL_NAME
        ).setStreamHandler(sensorEventChannel)

        widgetChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "vehnway/widget"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeStartDrive" -> {
                        result.success(startDrivePending)
                        startDrivePending = false
                    }
                    "requestPin" ->
                        result.success(StartDriveWidget.requestPin(this@MainActivity))
                    else -> result.notImplemented()
                }
            }
        }
    }
    
    override fun onDestroy() {
        super.onDestroy()
        sensorEventChannel = null
        widgetChannel = null
    }
}

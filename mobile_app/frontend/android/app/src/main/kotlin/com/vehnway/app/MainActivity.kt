package com.vehnway.app

import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {

    private var widgetChannel: MethodChannel? = null
    private var pipChannel: MethodChannel? = null

    // Set when the home screen widget opened the app; Dart consumes it once.
    private var startDrivePending = false

    companion object {
        private const val ACTION_END_TRIP = "com.vehnway.app.END_TRIP"

        /** A trip without camera is recording, so leaving shrinks the app. */
        private var tripActive = false
    }

    private val endTripReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            pipChannel?.invokeMethod("endTrip", null)
        }
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine =
        EngineHolder.get(context)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Reopening from Recents replays the old intent; that isn't a tap.
        val fromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) notePending(intent)
        super.onCreate(savedInstanceState)
        val filter = IntentFilter(ACTION_END_TRIP)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(endTripReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(endTripReceiver, filter)
        }
        applyPipParams()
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
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        widgetChannel = MethodChannel(messenger, "vehnway/widget").apply {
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

        pipChannel = MethodChannel(messenger, "vehnway/pip").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "setTripActive" -> {
                        tripActive = call.arguments as? Boolean ?: false
                        applyPipParams()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // A new window over a running engine starts full size.
        pipChannel?.invokeMethod("pipChanged", false)
    }

    private fun pipParams(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val end = PendingIntent.getBroadcast(
            this,
            0,
            Intent(ACTION_END_TRIP).setPackage(packageName),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val action = RemoteAction(
            stopIcon(),
            "End trip",
            "End and save the trip",
            end
        )
        val b = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(3, 2))
            .setActions(listOf(action))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            b.setAutoEnterEnabled(tripActive)
            b.setSeamlessResizeEnabled(false)
        }
        return b.build()
    }

    /** A white rounded square (stop), drawn here so every phone shows it. */
    private fun stopIcon(): Icon {
        val size = (48 * resources.displayMetrics.density).toInt()
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
        val inset = size * 0.28f
        val r = size * 0.08f
        Canvas(bmp).drawRoundRect(
            RectF(inset, inset, size - inset, size - inset), r, r, paint
        )
        return Icon.createWithBitmap(bmp)
    }

    private fun applyPipParams() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            pipParams()?.let { setPictureInPictureParams(it) }
        } catch (_: Exception) {}
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12+ shrinks by itself (auto-enter); older ones need asking.
        if (tripActive &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S
        ) {
            try {
                pipParams()?.let { enterPictureInPictureMode(it) }
            } catch (_: Exception) {}
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("pipChanged", isInPictureInPictureMode)
    }

    override fun onDestroy() {
        try { unregisterReceiver(endTripReceiver) } catch (_: Exception) {}
        // Closing the floating window: the app goes back to full size inside.
        pipChannel?.invokeMethod("pipChanged", false)
        super.onDestroy()
        widgetChannel = null
        pipChannel = null
    }
}

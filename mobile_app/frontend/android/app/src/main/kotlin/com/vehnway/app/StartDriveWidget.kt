package com.vehnway.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews

/** Home screen widget: one tap opens the app straight into "Start drive". */
class StartDriveWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        newOptions: Bundle
    ) = render(context, manager, id)

    private fun render(context: Context, manager: AppWidgetManager, id: Int) {
        val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The launcher picks the largest one that fits.
            RemoteViews(
                mapOf(
                    SizeF(40f, 40f) to layout(context, R.layout.widget_start_drive_small),
                    SizeF(150f, 60f) to layout(context, R.layout.widget_start_drive),
                    SizeF(250f, 60f) to layout(context, R.layout.widget_start_drive_wide),
                    SizeF(150f, 140f) to layout(context, R.layout.widget_start_drive_square)
                )
            )
        } else {
            val options = manager.getAppWidgetOptions(id)
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
            layout(
                context,
                when {
                    width in 1 until 150 -> R.layout.widget_start_drive_small
                    height >= 140 -> R.layout.widget_start_drive_square
                    width >= 250 -> R.layout.widget_start_drive_wide
                    else -> R.layout.widget_start_drive
                }
            )
        }
        manager.updateAppWidget(id, views)
    }

    private fun layout(context: Context, id: Int) =
        RemoteViews(context.packageName, id).apply {
            setOnClickPendingIntent(android.R.id.background, startDriveIntent(context))
        }

    private fun startDriveIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(ACTION_START_DRIVE)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    companion object {
        const val ACTION_START_DRIVE = "com.vehnway.app.START_DRIVE"

        /** Opens the system "add to home screen" prompt. False if unsupported. */
        fun requestPin(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            val manager = AppWidgetManager.getInstance(context)
            if (!manager.isRequestPinAppWidgetSupported) return false
            return manager.requestPinAppWidget(
                ComponentName(context, StartDriveWidget::class.java), null, null
            )
        }
    }
}

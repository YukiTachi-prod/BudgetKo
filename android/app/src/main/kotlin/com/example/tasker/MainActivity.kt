package com.example.tasker

import android.content.Intent
import android.os.Process
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val RESTART_CHANNEL = "com.example.tasker/app_restart"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RESTART_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "restartApp") {
                    result.success(true)
                    val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                    if (launchIntent != null) {
                        val restartIntent = Intent.makeRestartActivityTask(launchIntent.component)
                        startActivity(restartIntent)
                    }
                    Process.killProcess(Process.myPid())
                } else {
                    result.notImplemented()
                }
            }
    }
}

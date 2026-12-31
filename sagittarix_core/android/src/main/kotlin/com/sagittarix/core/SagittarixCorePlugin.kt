package com.sagittarix.core

import android.app.Activity
import android.app.Application
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Dart side: `android_shared_bridge.dart`. File and IPC work stays off the UI thread.
 *
 * Also keeps every Sagittarix app's content out of the recent-apps overview:
 * Android 13+ simply takes no recents snapshot (screenshots keep working);
 * older versions set FLAG_SECURE only while the app is in the background,
 * which is when the snapshot is taken.
 */
class SagittarixCorePlugin :
    FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private lateinit var executor: ExecutorService
    private val main = Handler(Looper.getMainLooper())
    private var activity: Activity? = null
    private var lifecycle: Application.ActivityLifecycleCallbacks? = null
    private var mediaRequest: MethodChannel.Result? = null

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        hideFromRecents(binding.activity)
        binding.addRequestPermissionsResultListener { code, _, _ ->
            if (code != MEDIA_REQUEST) return@addRequestPermissionsResultListener false
            answerMediaRequest()
            true
        }
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    private val mediaPermissions =
        if (Build.VERSION.SDK_INT >= 33) {
            arrayOf(
                "android.permission.READ_MEDIA_IMAGES",
                "android.permission.READ_MEDIA_VIDEO",
            )
        } else {
            arrayOf("android.permission.READ_EXTERNAL_STORAGE")
        }

    private fun mediaAllowed() = mediaPermissions.all {
        context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestMediaAccess(result: MethodChannel.Result) {
        val target = activity
        if (mediaAllowed() || target == null || mediaRequest != null) {
            result.success(mediaAllowed())
            return
        }
        mediaRequest = result
        target.requestPermissions(mediaPermissions, MEDIA_REQUEST)
    }

    private fun answerMediaRequest() {
        mediaRequest?.success(mediaAllowed())
        mediaRequest = null
    }

    override fun onDetachedFromActivityForConfigChanges() = release()

    override fun onDetachedFromActivity() = release()

    private fun hideFromRecents(target: Activity) {
        release()
        activity = target
        if (Build.VERSION.SDK_INT >= 33) {
            target.setRecentsScreenshotEnabled(false)
            return
        }
        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityPaused(a: Activity) {
                if (a === target) a.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }

            override fun onActivityResumed(a: Activity) {
                if (a === target) a.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }

            override fun onActivityCreated(a: Activity, state: Bundle?) {}
            override fun onActivityStarted(a: Activity) {}
            override fun onActivityStopped(a: Activity) {}
            override fun onActivitySaveInstanceState(a: Activity, state: Bundle) {}
            override fun onActivityDestroyed(a: Activity) {}
        }
        target.application.registerActivityLifecycleCallbacks(callbacks)
        lifecycle = callbacks
    }

    private fun release() {
        val current = activity
        val callbacks = lifecycle
        if (current != null && callbacks != null) {
            current.application.unregisterActivityLifecycleCallbacks(callbacks)
        }
        activity = null
        lifecycle = null
        answerMediaRequest()
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        executor = Executors.newSingleThreadExecutor()
        channel = MethodChannel(binding.binaryMessenger, "sagittarix_core/shared")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "keepScreenOn") {
            val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            activity?.window?.let {
                if (call.arguments == true) it.addFlags(flag) else it.clearFlags(flag)
            }
            result.success(null)
            return
        }
        if (call.method == "requestMediaAccess") {
            requestMediaAccess(result)
            return
        }
        val work: () -> Any? = when (call.method) {
            "publish" -> {
                {
                    SharedSnapshots.write(
                        context,
                        SharedSnapshots.COLLECTIONS,
                        call.argument<String>("owner")!!,
                        call.argument<String>("id")!!,
                        call.argument<String>("json")!!,
                    )
                    null
                }
            }
            "unpublish" -> {
                {
                    SharedSnapshots.delete(
                        context,
                        SharedSnapshots.COLLECTIONS,
                        call.argument<String>("owner")!!,
                        call.argument<String>("id")!!,
                    )
                    null
                }
            }
            "publishDocument" -> {
                {
                    SharedSnapshots.write(
                        context,
                        SharedSnapshots.DOCUMENTS,
                        call.argument<String>("owner")!!,
                        "current",
                        call.argument<String>("json")!!,
                    )
                    null
                }
            }
            "readOthers" -> {
                { readOthers(SharedSnapshots.COLLECTIONS) }
            }
            "readOtherDocuments" -> {
                { readOthers(SharedSnapshots.DOCUMENTS) }
            }
            "keepAlive" -> {
                {
                    if (call.argument<Boolean>("on") == true) {
                        HubKeepAliveService.start(
                            context,
                            call.argument<String>("title") ?: "Background connection",
                            call.argument<String>("text") ?: "Keeps your devices connected.",
                        )
                    } else {
                        HubKeepAliveService.stop(context)
                    }
                    null
                }
            }
            "setNeutralLauncher" -> {
                {
                    // Turn the new entry on before the old one goes off, so
                    // the app never has no launcher entry at all.
                    val neutral = call.argument<Boolean>("neutral") == true
                    setLauncherEntry(NEUTRAL_LAUNCHER, neutral)
                    setLauncherEntry(DEFAULT_LAUNCHER, !neutral)
                    null
                }
            }
            "isNeutralLauncher" -> {
                {
                    context.packageManager.getComponentEnabledSetting(
                        ComponentName(context.packageName, NEUTRAL_LAUNCHER),
                    ) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                }
            }
            else -> {
                result.notImplemented()
                return
            }
        }
        executor.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("sagittarix_shared", e.message, null) }
            }
        }
    }

    /** Files of [kind] from every other installed app signed with our key. */
    private fun readOthers(kind: String): List<String> {
        val pm = context.packageManager
        val own = context.packageName
        val out = mutableListOf<String>()
        for (info in pm.queryIntentContentProviders(Intent(SharedSnapshots.ACTION), 0)) {
            val provider = info.providerInfo ?: continue
            if (provider.packageName == own) continue
            if (pm.checkSignatures(provider.packageName, own) != PackageManager.SIGNATURE_MATCH) {
                continue
            }
            val authority = provider.authority?.substringBefore(';') ?: continue
            try {
                out += readProvider(authority, kind)
            } catch (_: Exception) {
                // One unavailable app must not hide the others.
            }
        }
        return out
    }

    private fun readProvider(authority: String, kind: String): List<String> {
        val base = Uri.parse("content://$authority/$kind")
        val resolver = context.contentResolver
        val names = mutableListOf<String>()
        resolver.query(base, arrayOf(SharedSnapshots.COLUMN_NAME), null, null, null)?.use {
            while (it.moveToNext()) names += it.getString(0)
        }
        return names.mapNotNull { name ->
            try {
                resolver.openInputStream(base.buildUpon().appendPath(name).build())
                    ?.bufferedReader(Charsets.UTF_8)
                    ?.use { reader -> reader.readText() }
            } catch (_: Exception) {
                null // withdrawn between listing and reading
            }
        }
    }

    /** Switches one of the app's launcher aliases (see the app manifest). */
    private fun setLauncherEntry(name: String, on: Boolean) {
        context.packageManager.setComponentEnabledSetting(
            ComponentName(context.packageName, name),
            if (on) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            },
            PackageManager.DONT_KILL_APP,
        )
    }

    private companion object {
        const val MEDIA_REQUEST = 47133
        const val DEFAULT_LAUNCHER = "com.sagittarix.core.DefaultLauncher"
        const val NEUTRAL_LAUNCHER = "com.sagittarix.core.NeutralLauncher"
    }
}

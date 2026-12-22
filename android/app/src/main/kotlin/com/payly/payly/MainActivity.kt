package com.payly.payly

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var pending: MethodChannel.Result? = null
    private val requestCode = 7731

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Launches a upi://pay intent and waits for the UPI app's result (if the app returns one).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "payly/upi").setMethodCallHandler { call, result ->
            if (call.method != "pay") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (pending != null) {
                result.success(mapOf("status" to "BUSY"))
                return@setMethodCallHandler
            }
            val uri = call.argument<String>("uri") ?: ""
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri))
            pending = result
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(Intent.createChooser(intent, "Pay with"), requestCode)
            } catch (e: ActivityNotFoundException) {
                pending = null
                result.success(mapOf("status" to "NOAPP"))
            } catch (e: Exception) {
                pending = null
                result.success(mapOf("status" to "NOAPP"))
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == this.requestCode) {
            val r = pending
            pending = null
            val response = data?.getStringExtra("response") ?: data?.getStringExtra("Status") ?: ""
            r?.success(mapOf("status" to "DONE", "resultCode" to resultCode, "response" to response))
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }
}

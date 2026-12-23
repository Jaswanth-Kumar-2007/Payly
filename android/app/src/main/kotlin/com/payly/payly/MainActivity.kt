package com.payly.payly

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.util.Base64
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterFragmentActivity() {
    private var pending: MethodChannel.Result? = null
    private val requestCode = 7731

    // Popular apps first, so PhonePe / Paytm / Navi / GPay are at the top of the picker.
    private val preferred = listOf(
        "com.phonepe.app", "net.one97.paytm", "com.google.android.apps.nbu.paisa.user", "com.naviapp",
        "in.org.npci.upiapp", "com.dreamplug.androidapp", "in.amazon.mShop.android.shopping", "com.whatsapp",
    )

    private fun iconPng(d: Drawable): String {
        val size = 96
        val bmp = if (d is BitmapDrawable && d.bitmap != null) Bitmap.createScaledBitmap(d.bitmap, size, size, true)
        else Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also { val c = Canvas(it); d.setBounds(0, 0, size, size); d.draw(c) }
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 90, out)
        return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "payly/upi").setMethodCallHandler { call, result ->
            when (call.method) {
                "apps" -> {
                    val probe = Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay?pa=test@upi&pn=Test&cu=INR"))
                    val list = packageManager.queryIntentActivities(probe, 0)
                        .filter { it.activityInfo.packageName != packageName }
                        .distinctBy { it.activityInfo.packageName }
                        .sortedBy { val i = preferred.indexOf(it.activityInfo.packageName); if (i < 0) 99 else i }
                        .map {
                            mapOf(
                                "package" to it.activityInfo.packageName,
                                "label" to it.loadLabel(packageManager).toString(),
                                "icon" to try { iconPng(it.loadIcon(packageManager)) } catch (e: Exception) { "" },
                            )
                        }
                    result.success(list)
                }
                "pay" -> {
                    if (pending != null) { result.success(mapOf("status" to "BUSY")); return@setMethodCallHandler }
                    val uri = call.argument<String>("uri") ?: ""
                    val pkg = call.argument<String>("package")
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri))
                    // Straight to the chosen app: with a system chooser the result often never comes back.
                    if (!pkg.isNullOrEmpty()) intent.setPackage(pkg)
                    pending = result
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(if (pkg.isNullOrEmpty()) Intent.createChooser(intent, "Pay with") else intent, requestCode)
                    } catch (e: ActivityNotFoundException) {
                        pending = null; result.success(mapOf("status" to "NOAPP"))
                    } catch (e: Exception) {
                        pending = null; result.success(mapOf("status" to "NOAPP"))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** UPI apps answer in different ways: one "response" string, or separate extras (Status, txnId, txnRef ...). Join them all. */
    private fun responseOf(data: Intent?): String {
        val extras = data?.extras ?: return ""
        extras.getString("response")?.takeIf { it.isNotBlank() }?.let { return it }
        return extras.keySet().mapNotNull { k ->
            @Suppress("DEPRECATION") val v = extras.get(k)
            if (v is String || v is Number || v is Boolean) "$k=$v" else null
        }.joinToString("&")
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == this.requestCode) {
            val r = pending
            pending = null
            val response = responseOf(data)
            r?.success(mapOf("status" to "DONE", "resultCode" to resultCode, "response" to response, "cancelled" to (resultCode == Activity.RESULT_CANCELED && response.isEmpty())))
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }
}

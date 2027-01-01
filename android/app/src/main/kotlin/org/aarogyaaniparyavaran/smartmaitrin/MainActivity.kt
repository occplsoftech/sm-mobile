package org.aarogyaaniparyavaran.smartmaitrin

import android.location.Geocoder
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smartmaitrin/address").setMethodCallHandler { call, result ->
            val lat = call.argument<Double>("lat")
            val lng = call.argument<Double>("lng")
            if (call.method != "at" || lat == null || lng == null) result.notImplemented()
            else thread {
                val line = address(lat, lng)
                runOnUiThread { result.success(line) }
            }
        }
    }

    /** The place in words by the phone's own geocoder, or null: it needs the network and is missing on some phones. In English, as the portal shows it. */
    @Suppress("DEPRECATION") // the newer call needs Android 13
    private fun address(lat: Double, lng: Double): String? = try {
        if (!Geocoder.isPresent()) null
        else Geocoder(applicationContext, Locale("en", "IN")).getFromLocation(lat, lng, 1)?.firstOrNull()?.getAddressLine(0)
    } catch (e: Exception) {
        null
    }
}

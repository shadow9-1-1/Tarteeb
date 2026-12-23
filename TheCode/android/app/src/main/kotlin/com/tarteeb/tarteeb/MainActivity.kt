package com.tarteeb.tarteeb

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tarteeb/client-config")
            .setMethodCallHandler { call, result ->
                if (call.method == "productionOptions" && BuildConfig.FLAVOR == "production") {
                    result.success(BuildConfig.CLIENT_CONFIG)
                } else {
                    result.notImplemented()
                }
            }
    }
}

package com.example.netflixdrive

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Register our custom plugin for WebView injection
        flutterEngine.plugins.add(WebViewInjectionPlugin())
    }
}

package com.example.netflixdrive

import android.util.Log
import androidx.webkit.ScriptHandler
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

/**
 * Injects a small document-start stylesheet into Drive-hosted WebViews.
 *
 * Only the Drive viewer chrome (open/copy/settings toolbars) is hidden so the
 * video content can run edge-to-edge. Player controls are intentionally left
 * untouched — they are the only way to control playback.
 */
class WebViewInjectionPlugin : FlutterPlugin, MethodCallHandler {
    private val TAG = "NotflixDrive-Injection"
    private val CHANNEL = "com.example.netflixdrive/webview_injection"
    
    private lateinit var channel: MethodChannel
    private lateinit var binding: FlutterPlugin.FlutterPluginBinding
    
    // Keep track of registered script handlers to prevent duplicates
    private val scriptHandlers = mutableMapOf<Long, ScriptHandler>()

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        Log.d(TAG, "✓ WebViewInjectionPlugin attached to engine")
        binding = flutterPluginBinding
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        Log.d(TAG, "WebViewInjectionPlugin detached from engine")
        channel.setMethodCallHandler(null)
        
        // Clean up all script handlers
        scriptHandlers.clear()
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "injectDocumentStartScript" -> {
                handleInjection(call, result)
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    private fun handleInjection(call: MethodCall, result: Result) {
        try {
            val identifierArgument = call.arguments.let { arguments ->
                (arguments as? Map<*, *>)?.get("webViewIdentifier")
            }
            val webViewIdentifier = (identifierArgument as? Number)?.toLong()
            if (webViewIdentifier == null) {
                Log.e(TAG, "webViewIdentifier is null")
                result.error("INVALID_ARGS", "webViewIdentifier is required", null)
                return
            }

            if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                Log.e(TAG, "DOCUMENT_START_SCRIPT not supported on this device")
                result.error("FEATURE_NOT_SUPPORTED", "DocumentStartJavaScript not supported", null)
                return
            }
            
            val webView = WebViewFlutterAndroidExternalApi.getWebView(binding, webViewIdentifier)
            if (webView == null) {
                Log.e(TAG, "Could not retrieve WebView for identifier $webViewIdentifier")
                result.error("WEBVIEW_NOT_FOUND", "WebView not found", null)
                return
            }

            // Belt and braces: never let page scripts open new windows/apps.
            webView.settings.javaScriptCanOpenWindowsAutomatically = false
            webView.settings.setSupportMultipleWindows(false)

            val script = buildValidationScript()
            val allowedOriginRules = setOf(
                "https://gdplayer.to",
                "https://*.gdplayer.to",
                "https://drive.google.com",
                "https://*.drive.google.com",
                "https://docs.google.com",
                "https://*.docs.google.com",
                "https://www.youtube.com",
                "https://*.youtube.com",
                "https://googlevideo.com",
                "https://*.googlevideo.com"
            )

            android.os.Handler(android.os.Looper.getMainLooper()).post {
                try {
                    scriptHandlers[webViewIdentifier]?.let { it.remove() }

                    val handler = WebViewCompat.addDocumentStartJavaScript(
                        webView,
                        script,
                        allowedOriginRules
                    )
                    
                    if (handler == null) {
                        Log.e(TAG, "addDocumentStartJavaScript returned null")
                        result.error("INJECTION_FAILED", "Injection returned null", null)
                        return@post
                    }
                    
                    scriptHandlers[webViewIdentifier] = handler
                    Log.d(TAG, "Player injection installed (ad/popup blocking active)")
                    result.success(true)
                    
                } catch (e: Exception) {
                    Log.e(TAG, "Injection failed: ${e.message}")
                    result.error("INJECTION_FAILED", e.message, null)
                }
            }

        } catch (e: Exception) {
            Log.e(TAG, "Unexpected error: ${e.message}")
            result.error("UNEXPECTED_ERROR", e.message, null)
        }
    }

    private fun buildValidationScript(): String {
        return """
(function() {
    'use strict';

    // ---- Ad / popup blocking -------------------------------------------
    // gdplayer embeds inject an Adsterra-style popunder tag
    // (al5sm.com/tag.min.js, zone 5232255). Run before any page script so
    // window.open and ad <script src> assignments are harmless.
    (function() {
        var adHosts = [
            'al5sm.com', '255md.com', 'dtscdn.com', 'histats.com',
            's10.histats.com', 'sstatic1.histats.com', 'mrktmtrcs.net',
            'crwdcntrl.net', 'popads.net', 'adsterra.com', 'monetag.com'
        ];
        function isAd(raw) {
            try {
                var host = new URL(String(raw), location.href).hostname;
                for (var i = 0; i < adHosts.length; i++) {
                    if (host === adHosts[i] || host.endsWith('.' + adHosts[i])) return true;
                }
            } catch (e) {}
            return false;
        }

        // No popups / popunders, ever.
        window.open = function() { return null; };
        try { window.openDialog = window.open; } catch (e) {}

        // Ignore <script src> and <iframe src> pointing at ad hosts.
        try {
            [[HTMLScriptElement.prototype, 'src'], [HTMLIFrameElement.prototype, 'src']]
                .forEach(function(pair) {
                    var proto = pair[0], name = pair[1];
                    var d = Object.getOwnPropertyDescriptor(proto, name);
                    if (!d || !d.set) return;
                    Object.defineProperty(proto, name, {
                        configurable: true,
                        enumerable: d.enumerable,
                        get: d.get,
                        set: function(v) { if (!isAd(v)) d.set.call(this, v); }
                    });
                });
        } catch (e) {}

        // Strip any ad markup that still made it into the DOM.
        function stripAds() {
            try {
                var nodes = document.querySelectorAll(
                    'textarea#txtAdsScript, script[data-zone], iframe[data-zone],' +
                    'script[src*="al5sm"], script[src*="255md"], script[src*="dtscdn"]'
                );
                for (var i = 0; i < nodes.length; i++) nodes[i].remove();
            } catch (e) {}
        }
        document.addEventListener('DOMContentLoaded', stripAds);
        window.addEventListener('load', function() {
            setTimeout(stripAds, 300);
            setTimeout(stripAds, 1500);
        });
    })();

    const TAG = '[NotflixDrive-JS]';
    
    // Mark injection as active
    window.NOTFLIXDRIVE_INJECTION_ACTIVE = true;
    
    const frameInfo = {
        origin: window.location.origin || 'unknown',
        hostname: window.location.hostname || 'unknown',
        pathname: window.location.pathname || 'unknown',
        isMainFrame: window === window.top
    };
    
    console.log(TAG, 'Script executing in frame:', frameInfo.origin, '| Main:', frameInfo.isMainFrame);
    
    // Hide controls function
    function hideControls() {
        try {
            if (document.getElementById('notflixdrive-hide-controls')) {
                return;
            }
            
            const style = document.createElement('style');
            style.id = 'notflixdrive-hide-controls';
            style.textContent = `
                /* Google Drive viewer toolbars — keep the video and its controls */
                .drive-viewer-toolstrip,
                .drive-viewer-v2-toolstrip,
                .drive-viewer-header,
                .drive-viewer-v2-header,
                .drive-viewer-popout-button,
                .drive-viewer-button {
                    display: none !important;
                }
            `;
            
            const target = document.head || document.documentElement;
            if (target) {
                target.appendChild(style);
                console.log(TAG, 'Controls hidden via CSS');
            }
        } catch (e) {
            console.error(TAG, 'Failed to hide controls:', e);
        }
    }
    
    // Run immediately
    hideControls();
    
    // Run on DOMContentLoaded
    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', hideControls);
    }
    
    // Run on window load
    window.addEventListener('load', function() {
        setTimeout(hideControls, 100);
        setTimeout(hideControls, 500);
    });
    
    console.log(TAG, 'Setup complete for', frameInfo.origin);
})();
        """.trimIndent()
    }
}

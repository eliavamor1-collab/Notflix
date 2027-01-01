import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../models/video_item.dart';
import '../services/link_service.dart';
import '../services/gdplayer_service.dart';
import '../services/library_controller.dart';
import '../services/subtitle_service.dart';
import '../theme/app_theme.dart';

/// Plays a Google Drive / gdplayer share link using a WebView.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    this.previewUrl,
    this.driveUrl,
    this.title = '',
    this.videoId = '',
    this.versions = const <VideoVersion>[],
  }) : assert(
         previewUrl != null || driveUrl != null,
         'Provide a direct previewUrl or a Drive link to resolve.',
       );

  /// A ready-to-play URL (gdplayer embed or Drive preview).
  final String? previewUrl;

  /// A Google Drive share link; a playback link is generated on demand.
  final String? driveUrl;

  final String title;

  /// Catalog id, used to remember the chosen subtitle track and offset.
  final String videoId;

  /// Alternative cuts/audio versions of the same film. Shown as switchable
  /// video sources in the subtitle/source sheet.
  final List<VideoVersion> versions;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const String _fallbackChromeMajorVersion = '156';
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.example.notflixdrive/webview_injection',
  );

  /// Only these hosts may navigate the player's main frame. gdplayer's ad tag
  /// tries to redirect to unrelated domains; those requests are dropped.
  static const Set<String> _allowedNavigationHosts = <String>{
    'gdplayer.to',
    'drive.google.com',
    'docs.google.com',
    'drive.usercontent.google.com',
    'google.com',
    'accounts.google.com',
    'googlevideo.com',
    'youtube.com',
    'youtube.googleapis.com',
    'gstatic.com',
    'googleusercontent.com',
  };

  late final WebViewController _controller;
  final GdPlayerService _resolver = GdPlayerService.shared;

  bool _isLoading = true;
  bool _isPreparing = false;
  bool _hasError = false;
  bool _isFullscreen = false;
  bool _fromGdPlayer = false;
  bool _landscape = false;
  bool _probeScheduled = false;
  int _loadToken = 0;
  int _loadProgress = 0;
  String? _errorMessage;
  String? _errorDetail;
  String? _activeUrl;

  List<SubtitleTrack> _subtitleTracks = const <SubtitleTrack>[];
  SubtitleTrack? _activeSubtitle;
  List<SubtitleCue> _subtitleCues = const <SubtitleCue>[];
  double _subtitleOffset = 0;
  bool _subtitlesRestored = false;

  /// Current playback source; differs from [PlayerScreen.driveUrl] while an
  /// alternate subtitled copy is playing.
  String? _playbackSourceUrl;

  /// Position to restore after switching to another copy of the movie.
  double? _pendingSeekSeconds;

  /// In landscape the top bar fades away after a few idle seconds.
  Timer? _controlsTimer;
  bool _controlsVisible = true;

  @override
  void initState() {
    super.initState();
    unawaited(_enterImmersiveMode());
    _initializeWebView();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_subtitlesRestored) return;
    _subtitlesRestored = true;

    final library = LibraryScope.of(context);
    final key = _subtitleKey;
    _subtitleOffset = library.subtitleOffset(key);
    final language = library.subtitleLanguage(key);
    unawaited(_prepareSubtitles(language));
  }

  /// Preferences key: the catalog id, or the Drive file id as a fallback.
  String get _subtitleKey {
    if (widget.videoId.isNotEmpty) return widget.videoId;
    final source = widget.driveUrl;
    if (source == null) return '';
    return LinkService.parseDriveLink(source)?.fileId ?? '';
  }

  Future<void> _enterImmersiveMode() async {
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.immersiveSticky,
      overlays: const <SystemUiOverlay>[],
    );
  }

  void _initializeWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..enableZoom(true)
      ..addJavaScriptChannel(
        'FullscreenHandler',
        onMessageReceived: (JavaScriptMessage message) {
          _handleFullscreenChange(message.message);
        },
      )
      ..addJavaScriptChannel(
        'PlayerActions',
        onMessageReceived: (JavaScriptMessage message) {
          if (message.message == 'fullscreen-request') {
            _toggleLandscape();
          } else if (message.message == 'subtitles') {
            unawaited(_openSubtitleSheet());
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _handleNavigation,
          onPageStarted: (url) {
            debugPrint('Notflix: page started (${_safeHost(url)})');
            if (!mounted) return;
            setState(() {
              _isLoading = true;
              _hasError = false;
              _errorMessage = null;
              _errorDetail = null;
              _loadProgress = 0;
            });
          },
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _loadProgress = progress);
          },
          onPageFinished: (url) {
            debugPrint('Notflix: page finished (${_safeHost(url)})');
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _loadProgress = 100;
              // Errors are cleared only when _loadUrl starts a new navigation.
              // A late onPageFinished must not wipe a probe/resolver error.
            });
            unawaited(_injectFullscreenDetector());
            unawaited(_injectSubtitleOverlay());
            if (_pendingSeekSeconds != null) {
              unawaited(_applyPendingSeek());
            }
            unawaited(_captureDuration());
            _scheduleVideoProbe();
            if (_fromGdPlayer) {
              unawaited(_autoPlayGdPlayer());
              unawaited(_selectHighestQuality());
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true) {
              debugPrint(
                'Notflix: ignored subresource error ${error.errorCode}',
              );
              return;
            }

            debugPrint(
              'Notflix: main-frame error ${error.errorCode}: '
              '${error.description}',
            );
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _hasError = true;
              _errorMessage = _friendlyError(error);
              _errorDetail = '${error.errorCode} · ${error.description}';
            });
          },
        ),
      );

    final platformController = _controller.platform;
    if (platformController is AndroidWebViewController) {
      platformController.setOnConsoleMessage((message) {
        debugPrint('WebView-Console: ${message.message}');
      });
    }

    unawaited(_startPlayback());
  }

  NavigationDecision _handleNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;

    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      final host = uri.host.toLowerCase();
      final allowed = _allowedNavigationHosts.any(
        (allowedHost) => host == allowedHost || host.endsWith('.$allowedHost'),
      );
      if (allowed) return NavigationDecision.navigate;

      debugPrint('Notflix: blocked navigation to $host');
      return NavigationDecision.prevent;
    }

    // Ad scripts also try intent:// and market:// links to open other apps.
    // Nothing from the player page is allowed to launch an external app.
    debugPrint('Notflix: blocked external scheme $scheme');
    return NavigationDecision.prevent;
  }

  /// Keeps the video inside the app shell.
  ///
  /// The old code treated any wide <video> as "fullscreen", which hid our top
  /// bar and rotated the whole app as soon as a settings item was selected.
  /// Only real Fullscreen API events are reported now, and the page is not
  /// allowed to request fullscreen at all.
  Future<void> _injectFullscreenDetector() async {
    try {
      const String jsCode = '''
        (function() {
          if (window.__ndPlayerControlsReady) return;
          window.__ndPlayerControlsReady = true;

          function report() {
            var isFs = Boolean(
              document.fullscreenElement || document.webkitFullscreenElement
            );
            if (window.FullscreenHandler) {
              window.FullscreenHandler.postMessage(isFs ? 'enter' : 'exit');
            }
          }
          document.addEventListener('fullscreenchange', report, false);
          document.addEventListener('webkitfullscreenchange', report, false);

          // Never let JWPlayer cover the whole screen through the browser API.
          try {
            ['requestFullscreen', 'webkitRequestFullscreen', 'mozRequestFullScreen']
              .forEach(function(name) {
                if (Element.prototype[name]) {
                  Element.prototype[name] = function() {
                    return Promise.resolve(false);
                  };
                }
              });
          } catch (e) {}

          // The fullscreen button still works: it rotates the app instead of
          // hijacking the screen, so none of the player buttons are lost.
          document.addEventListener('click', function(event) {
            var target = event.target && event.target.closest
              ? event.target.closest('.jw-icon-fullscreen') : null;
            if (!target) return;
            event.preventDefault();
            event.stopPropagation();
            if (window.PlayerActions) {
              window.PlayerActions.postMessage('fullscreen-request');
            }
          }, true);

          // A CC button next to JWPlayer's settings gear, so subtitles live
          // with the rest of the player controls instead of our top bar.
          function addCcButton() {
            var settings = document.querySelector('.jw-icon-settings');
            if (!settings || document.getElementById('__nd_cc')) return false;
            var btn = document.createElement('div');
            btn.id = '__nd_cc';
            btn.className = 'jw-icon jw-icon-inline jw-button-color jw-reset';
            btn.setAttribute('role', 'button');
            btn.setAttribute('aria-label', 'כתוביות');
            btn.style.cssText = 'display:flex;align-items:center;justify-content:center;cursor:pointer;';
            btn.innerHTML = '<span style="font:800 15px/1 sans-serif;color:#fff;padding:0 7px;letter-spacing:.5px">CC</span>';
            btn.addEventListener('click', function(event) {
              event.preventDefault();
              event.stopPropagation();
              if (window.PlayerActions) {
                window.PlayerActions.postMessage('subtitles');
              }
            }, true);
            settings.parentNode.insertBefore(btn, settings);
            return true;
          }
          if (!addCcButton()) {
            var ccTries = 0;
            var ccTimer = setInterval(function() {
              ccTries++;
              if (addCcButton() || ccTries > 60) clearInterval(ccTimer);
            }, 500);
          }
          window.__ndSetCcActive = function(active) {
            var span = document.querySelector('#__nd_cc span');
            if (span) span.style.color = active ? '#E50914' : '#fff';
          };

          // Used by the hardware back button: dismiss JWPlayer's settings
          // panel instead of leaving the movie.
          window.__ndDismissOverlay = function() {
            try {
              if (document.querySelectorAll('.jw-settings-open').length) {
                var close = document.querySelector('.jw-settings-close');
                if (close) close.click();
                return document.querySelectorAll('.jw-settings-open').length === 0;
              }
              var menu = document.querySelector(
                '.jw-settings-menu[style*="display: block"], .jw-submenu[style*="display: block"]'
              );
              if (menu) {
                var back = document.querySelector('.jw-settings-back, .jw-settings-close');
                if (back) { back.click(); return true; }
              }
            } catch (e) {}
            return false;
          };
        })();
      ''';

      await _controller.runJavaScript(jsCode);
    } catch (error) {
      debugPrint('Notflix: failed to inject player controls: $error');
    }
  }

  void _toggleLandscape() {
    if (!mounted) return;
    setState(() => _landscape = !_landscape);
    unawaited(
      _landscape
          ? _forceOrientationToLandscape()
          : _forceOrientationToPortrait(),
    );
    if (_landscape) {
      _showControlsTemporarily();
    } else {
      _controlsTimer?.cancel();
      if (!_controlsVisible) setState(() => _controlsVisible = true);
    }
  }

  /// Shows the top bar and, in landscape, hides it again after 4 idle
  /// seconds so the movie fills the screen.
  void _showControlsTemporarily() {
    _controlsTimer?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    if (!_landscape && !_isFullscreen) return;
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      if (_landscape || _isFullscreen) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  /// Shared by the hardware back button and the on-screen arrow.
  Future<void> _onBack() async {
    if (!mounted) return;

    if (_isFullscreen || _landscape) {
      unawaited(_forceOrientationToPortrait());
      unawaited(
        _controller.runJavaScript(
          "(function(){var d=document;"
          "if(d.exitFullscreen)d.exitFullscreen();"
          "else if(d.webkitExitFullscreen)d.webkitExitFullscreen();})()",
        ),
      );
      setState(() {
        _isFullscreen = false;
        _landscape = false;
      });
      return;
    }

    try {
      final closed = await _controller.runJavaScriptReturningResult(
        'window.__ndDismissOverlay ? window.__ndDismissOverlay() : false',
      );
      if (closed == true || '$closed' == 'true') return;
    } catch (error) {
      debugPrint('Notflix: overlay dismiss failed: $error');
    }

    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  void _handleFullscreenChange(String message) {
    if (message == 'enter' && !_isFullscreen) {
      unawaited(_forceOrientationToLandscape());
      if (mounted) setState(() => _isFullscreen = true);
      _showControlsTemporarily();
    } else if (message == 'exit' && _isFullscreen) {
      unawaited(_forceOrientationToPortrait());
      if (mounted) setState(() => _isFullscreen = false);
      _controlsTimer?.cancel();
      if (!_controlsVisible) setState(() => _controlsVisible = true);
    }
  }

  Future<void> _forceOrientationToLandscape() {
    return SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _forceOrientationToPortrait() {
    return SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  /// Resolves the Drive link into a fresh gdplayer playback URL, then loads it.
  /// If the resolver fails, a detailed error is shown; no Drive fallback.
  Future<void> _startPlayback({bool forceRefresh = false}) async {
    final driveUrl = _playbackSourceUrl ?? widget.driveUrl;
    if (driveUrl == null) {
      await _loadUrl(widget.previewUrl!);
      return;
    }

    if (mounted) {
      setState(() {
        _isPreparing = true;
        _isLoading = true;
        _hasError = false;
        _errorMessage = null;
        _errorDetail = null;
        _loadProgress = 0;
      });
    }

    final parsed = LinkService.parseDriveLink(driveUrl);

    try {
      final embedUrl = await _resolver.resolveEmbedUrl(
        driveUrl,
        cacheKey: parsed?.fileId ?? '',
        forceRefresh: forceRefresh,
      );
      debugPrint('Notflix: playback link ready (${embedUrl.host})');
      if (!mounted) return;
      _fromGdPlayer = true;
      setState(() => _isPreparing = false);
      await _loadUrl(embedUrl.toString());
    } on GdPlayerException catch (error) {
      debugPrint('Notflix: resolve failed: $error');
      if (!mounted) return;
      _fromGdPlayer = false;
      setState(() {
        _isPreparing = false;
        _isLoading = false;
        _hasError = true;
        _errorMessage = error.userMessage;
        _errorDetail = error.detail;
      });
    } catch (error) {
      debugPrint('Notflix: resolve failed unexpectedly: $error');
      if (!mounted) return;
      _fromGdPlayer = false;
      setState(() {
        _isPreparing = false;
        _isLoading = false;
        _hasError = true;
        _errorMessage = 'יצירת קישור הצפייה נכשלה מסיבה לא צפויה.';
        _errorDetail = error.toString();
      });
    }
  }

  /// Some gdplayer embeds load a page but never produce a `<video>` element
  /// (for example legacy Drive files that the service cannot transcode).
  /// Report that as a clear error — the app must never silently play the file
  /// straight from Drive instead.
  Timer? _probeTimer;

  void _scheduleVideoProbe() {
    if (!_fromGdPlayer || _probeScheduled) return;

    _probeScheduled = true;
    final token = _loadToken;
    final expectedUrl = _activeUrl;

    _probeTimer?.cancel();
    _probeTimer = Timer(const Duration(seconds: 5), () async {
      _probeScheduled = false;
      if (!mounted || token != _loadToken || !_fromGdPlayer) return;
      if (expectedUrl != null && expectedUrl != _activeUrl) return;

      int videoCount = 0;
      try {
        final result = await _controller.runJavaScriptReturningResult(
          "document.querySelectorAll('video').length",
        );
        videoCount = int.tryParse('$result') ?? 0;
      } catch (error) {
        debugPrint('Notflix: video probe failed: $error');
        return;
      }

      if (videoCount > 0 || !mounted || !_fromGdPlayer) return;
      if (token != _loadToken || expectedUrl != _activeUrl) return;

      final host = Uri.tryParse(_activeUrl ?? '')?.host ?? 'gdplayer.to';
      debugPrint('Notflix: embed has no video ($host) -> showing error');
      _fromGdPlayer = false;
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
        _errorMessage = 'gdplayer לא הצליח להפיק וידאו עבור הקובץ הזה.';
        _errorDetail =
            'הדף נטען מ־$host אבל לא נמצא בו רכיב וידאו. '
            'ייתכן שהקובץ אינו נתמך על ידי השירות.';
      });
    });
  }

  /// Starts playback as soon as JWPlayer is ready.
  ///
  /// gdplayer's own big play button waits for its (now blocked) ad script,
  /// which used to leave the movie paused after the first tap. Calling the
  /// player API directly avoids that extra tap.
  Future<void> _autoPlayGdPlayer() async {
    const String js = '''
      (() => {
        try {
          if (!window.jwplayer) return 'no-jwplayer';
          var player = window.jwplayer();
          if (!player || !player.getState) return 'no-player';
          var state = player.getState();
          if (state === 'playing' || state === 'buffering') return 'playing';
          player.play();
          return 'started-from-' + state;
        } catch (error) { return 'error-' + error; }
      })()
    ''';

    for (var attempt = 0; attempt < 5; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted || !_fromGdPlayer) return;

      try {
        final result = await _controller.runJavaScriptReturningResult(js);
        // runJavaScriptReturningResult returns JSON strings with quotes.
        final text = '$result'.replaceAll('"', '');
        debugPrint('Notflix: gdplayer auto-play: $text');
        if (text == 'playing' || text.startsWith('started-from-')) return;
      } catch (error) {
        debugPrint('Notflix: auto-play attempt failed: $error');
      }
    }
  }

  /// Selects the highest-bitrate JWPlayer rendition once levels are known.
  ///
  /// Index 0 is always "Auto"; real renditions start at 1. HLS levels arrive
  /// shortly after playback starts, so we listen to `levels` and also poll a
  /// few times to cover players that only populate the list later.
  Future<void> _selectHighestQuality() async {
    const String js = '''
      (function() {
        if (window.__ndQualityReady) return;
        window.__ndQualityReady = true;
        function pick() {
          try {
            var player = window.jwplayer && window.jwplayer();
            if (!player || typeof player.getQualityLevels !== 'function') return;
            var levels = player.getQualityLevels() || [];
            if (levels.length < 2) return;
            var best = 1;
            for (var i = 1; i < levels.length; i++) {
              var a = levels[i].bitrate || 0;
              var b = levels[best].bitrate || 0;
              if (a > b) best = i;
            }
            if (typeof player.getCurrentQuality !== 'function' ||
                player.getCurrentQuality() !== best) {
              player.setCurrentQuality(best);
            }
          } catch (e) {}
        }
        try { window.jwplayer().on('levels', pick); } catch (e) {}
        var tries = 0;
        var timer = setInterval(function() {
          pick();
          if (++tries >= 12) clearInterval(timer);
        }, 800);
      })();
    ''';

    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted || !_fromGdPlayer) return;
    try {
      await _controller.runJavaScript(js);
    } catch (error) {
      debugPrint('Notflix: quality setup failed: $error');
    }
  }

  Future<void> _loadUrl(String url) async {
    _activeUrl = url;
    _loadToken++;
    _probeScheduled = false;
    try {
      if (mounted) {
        setState(() {
          _isPreparing = false;
          _isLoading = true;
          _hasError = false;
          _errorMessage = null;
          _errorDetail = null;
          _loadProgress = 0;
        });
      }

      await _controller.setUserAgent(await _buildDesktopUserAgent());

      final platformController = _controller.platform;
      if (platformController is AndroidWebViewController) {
        await platformController.setUseWideViewPort(true);
        await platformController.setTextZoom(110);
        await platformController.setMediaPlaybackRequiresUserGesture(false);
        await _injectDocumentStartScript(platformController);
      }

      await _controller.enableZoom(true);
      await _controller.loadRequest(Uri.parse(url));
    } catch (error) {
      debugPrint('Notflix: failed to load preview: $error');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
        _errorMessage =
            'לא הצלחנו לפתוח את קישור הסרטון. בדוק את הקישור ונסה שוב.';
      });
    }
  }

  Future<void> _retry() async {
    if (widget.driveUrl != null) {
      await _startPlayback(forceRefresh: true);
    } else {
      await _loadUrl(widget.previewUrl!);
    }
  }

  Future<void> _injectDocumentStartScript(
    AndroidWebViewController platformController,
  ) async {
    try {
      final webViewIdentifier = platformController.webViewIdentifier;
      await _nativeChannel.invokeMethod<bool>(
        'injectDocumentStartScript',
        <String, Object?>{'webViewIdentifier': webViewIdentifier},
      );
    } catch (error) {
      debugPrint('Notflix: control-hiding injection failed: $error');
    }
  }

  /// Loads the track list and re-enables the last used language, if any.
  Future<void> _prepareSubtitles(String? language) async {
    final driveUrl = widget.driveUrl;
    if (driveUrl == null) return;

    final manifestTracks = await SubtitleService.tracksFor(
      driveUrl,
      videoId: widget.videoId,
    );

    // Catalog-declared alternative versions (dubbed/subtitled copies) become
    // switchable video sources in the same sheet.
    final versionTracks = widget.versions
        .where((v) => v.driveLink.trim().isNotEmpty)
        .map(
          (v) => SubtitleTrack(
            language: 'he',
            label: 'גרסה: ${v.label}',
            url: v.driveLink.trim(),
            kind: 'video',
            subtitleUrl: v.subtitleUrl.trim(),
          ),
        );

    final seenUrls = <String>{};
    final merged = <SubtitleTrack>[
      ...manifestTracks,
      ...versionTracks,
    ].where((t) => seenUrls.add(t.url)).toList(growable: false);

    // Alternative video sources (versions) on top, subtitle files below.
    final tracks = <SubtitleTrack>[
      ...merged.where((t) => t.isVideoSource),
      ...merged.where((t) => !t.isVideoSource),
    ];

    if (!mounted) return;
    setState(() => _subtitleTracks = tracks);

    if (language == null) return;
    SubtitleTrack? saved;
    for (final track in tracks) {
      if (track.language == language) {
        saved = track;
        break;
      }
    }
    // Alternate video copies are never restored automatically: they are a
    // deliberate action from the subtitle sheet.
    if (saved != null && !saved.isVideoSource) {
      await _selectSubtitle(saved, persist: false);
    }
  }

  Future<void> _injectSubtitleOverlay() async {
    try {
      await _controller.runJavaScript(SubtitleService.overlayScript);
      await _applySubtitleCues();
    } catch (error) {
      debugPrint('Notflix: subtitle overlay injection failed: $error');
    }
  }

  Future<void> _applySubtitleCues() async {
    final active = _activeSubtitle != null;
    final payload = active ? SubtitleService.cuesToJson(_subtitleCues) : '[]';
    try {
      await _controller.runJavaScript(
        'if (window.__ndSubs) { '
        'window.__ndSubs.setCues($payload, $_subtitleOffset, $active); }'
        'if (window.__ndSetCcActive) window.__ndSetCcActive($active);',
      );
    } catch (error) {
      debugPrint('Notflix: subtitle update failed: $error');
    }
  }

  /// Returns an error message for the sheet, or null on success.
  Future<String?> _selectSubtitle(
    SubtitleTrack? track, {
    bool persist = true,
  }) async {
    if (track == null) {
      // Leaving a subtitled alternate copy goes back to the original movie.
      if (_activeSubtitle?.isVideoSource == true) {
        return _switchSubtitleSource(null);
      }
      setState(() {
        _activeSubtitle = null;
        _subtitleCues = const <SubtitleCue>[];
      });
      await _applySubtitleCues();
      if (persist && mounted) {
        LibraryScope.of(
          context,
        ).setSubtitlePreferences(_subtitleKey, language: null);
      }
      return null;
    }

    if (track.isVideoSource) {
      return _switchSubtitleSource(track);
    }

    try {
      final cues = await SubtitleService.loadCues(track);
      if (!mounted) return null;
      setState(() {
        _activeSubtitle = track;
        _subtitleCues = cues;
      });
      await _applySubtitleCues();
      if (persist && mounted) {
        LibraryScope.of(context).setSubtitlePreferences(
          _subtitleKey,
          language: track.language,
          offset: _subtitleOffset,
        );
      }
      return null;
    } catch (error) {
      debugPrint('Notflix: subtitle download failed: $error');
      return 'הורדת הכתוביות נכשלה. בדוק את החיבור ונסה שוב.';
    }
  }

  /// Plays another copy of the movie (one with burned-in subtitles), starting
  /// at the current position. Passing a null [track] returns to the original.
  Future<String?> _switchSubtitleSource(SubtitleTrack? track) async {
    final targetUrl = track?.url ?? widget.driveUrl;
    if (targetUrl == null) return 'אין קישור סרטון להחליף אליו.';
    final parsed = LinkService.parseDriveLink(targetUrl);
    if (parsed == null) return 'קישור הסרטון של הכתוביות אינו תקין.';

    double position = 0;
    try {
      final result = await _controller.runJavaScriptReturningResult(
        "(function(){var v=document.querySelector('video');"
        'return v?v.currentTime:0;})()',
      );
      position = double.tryParse('$result') ?? 0;
    } catch (error) {
      debugPrint('Notflix: could not read playback position: $error');
    }

    List<SubtitleCue> cues = const <SubtitleCue>[];
    if (track != null && track.subtitleUrl.isNotEmpty) {
      try {
        cues = await SubtitleService.loadCues(
          SubtitleTrack(
            language: track.language,
            label: track.label,
            url: track.subtitleUrl,
          ),
        );
      } catch (error) {
        debugPrint('Notflix: subtitle source file failed: $error');
      }
    }

    if (!mounted) return null;
    setState(() {
      _activeSubtitle = track;
      _subtitleCues = cues;
      _pendingSeekSeconds = position > 2 ? position : null;
      _playbackSourceUrl = LinkService.buildDriveViewUrl(parsed);
    });
    await _startPlayback();
    return null;
  }

  /// Reads the real duration from the player and stores it, so cards can show
  /// it even when the catalog has no duration for this title.
  Future<void> _captureDuration() async {
    if (widget.videoId.isEmpty) return;

    for (var attempt = 0; attempt < 12; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      try {
        final result = await _controller.runJavaScriptReturningResult(
          '(function(){var v=document.querySelector("video");'
          'return v && isFinite(v.duration) ? v.duration : 0;})()',
        );
        final seconds = double.tryParse('$result') ?? 0;
        if (seconds > 1) {
          if (!mounted) return;
          LibraryScope.of(
            context,
          ).setDuration(widget.videoId, _formatDuration(seconds));
          return;
        }
      } catch (error) {
        debugPrint('Notflix: duration probe failed: $error');
      }
    }
  }

  static String _formatDuration(double seconds) {
    final total = seconds.round();
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final secs = total % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$minutes:$ss';
  }

  /// Waits for the new player to be ready, then seeks to the saved position.
  Future<void> _applyPendingSeek() async {
    final target = _pendingSeekSeconds;
    if (target == null) return;

    for (var attempt = 0; attempt < 12; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (!mounted || _pendingSeekSeconds != target) return;
      try {
        final result = await _controller.runJavaScriptReturningResult(
          '(function(){var v=document.querySelector("video");'
          'if(!v||v.readyState<1)return -1;'
          'v.currentTime=$target;return v.currentTime;})()',
        );
        final value = double.tryParse('$result') ?? -1;
        if (value >= 0) {
          _pendingSeekSeconds = null;
          debugPrint('Notflix: resumed at ${value.toStringAsFixed(1)}s');
          return;
        }
      } catch (error) {
        debugPrint('Notflix: seek attempt failed: $error');
      }
    }
  }

  void _changeSubtitleOffset(double delta) {
    if (_activeSubtitle?.isVideoSource == true) return;
    final next = (_subtitleOffset + delta).clamp(-30.0, 30.0);
    setState(() => _subtitleOffset = next);
    unawaited(
      _controller.runJavaScript(
        'if (window.__ndSubs) window.__ndSubs.setOffset($next);',
      ),
    );
    LibraryScope.of(context).setSubtitlePreferences(
      _subtitleKey,
      language: _activeSubtitle?.language,
      offset: next,
    );
  }

  Future<void> _openSubtitleSheet() async {
    if (_subtitleTracks.isEmpty && widget.driveUrl != null) {
      final tracks = await SubtitleService.tracksFor(
        widget.driveUrl!,
        videoId: widget.videoId,
      );
      if (!mounted) return;
      setState(() => _subtitleTracks = tracks);
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
      ),
      builder: (sheetContext) => _SubtitleSheet(
        tracks: _subtitleTracks,
        activeLanguage: _activeSubtitle?.language,
        activeUrl: _activeSubtitle?.url,
        activeIsText: _activeSubtitle?.isVideoSource != true,
        offset: _subtitleOffset,
        onSelect: _selectSubtitle,
        onOffset: _changeSubtitleOffset,
      ),
    );
  }

  String _friendlyError(WebResourceError error) {
    final description = error.description.toLowerCase();

    if (description.contains('connection') ||
        description.contains('internet') ||
        description.contains('network') ||
        description.contains('name_not_resolved') ||
        description.contains('timed out') ||
        error.errorCode == -2 ||
        error.errorCode == -6 ||
        error.errorCode == -7 ||
        error.errorCode == -105) {
      return 'נראה שיש בעיית חיבור לאינטרנט. בדוק את החיבור ונסה לטעון מחדש.';
    }

    if (description.contains('403') ||
        description.contains('forbidden') ||
        description.contains('access denied')) {
      return 'לחשבון Google הנוכחי אין הרשאה לצפות בסרטון. בדוק שהסרטון שותף עם החשבון הנכון.';
    }

    if (description.contains('404') || description.contains('not found')) {
      return 'הסרטון לא נמצא. ייתכן שהקישור שגוי או שהקובץ נמחק.';
    }

    if (description.contains('ssl') || description.contains('certificate')) {
      return 'נכשלה בדיקת האבטחה של החיבור. נסה שוב ברשת אחרת.';
    }

    return 'המקור לא הצליח לטעון את הסרטון. אפשר לנסות שוב.';
  }

  String _safeHost(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    return uri?.host ?? 'unknown';
  }

  Future<String> _buildDesktopUserAgent() async {
    final currentUserAgent = await _controller.getUserAgent() ?? '';
    final chromeMajor =
        RegExp(r'Chrome/(\d+)').firstMatch(currentUserAgent)?.group(1) ??
        _fallbackChromeMajorVersion;

    return 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
        'AppleWebKit/537.36 (KHTML, like Gecko) '
        'Chrome/$chromeMajor.0.0.0 Safari/537.36';
  }

  @override
  void dispose() {
    _probeTimer?.cancel();
    _controlsTimer?.cancel();
    // The resolver is app-wide; do not close its shared HTTP client here.
    unawaited(_forceOrientationToPortrait());
    // Immersive mode is owned by the app shell (main.dart + lifecycle
    // observer); forcing it here could fight a route that is opening now.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_onBack());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Listener(
          // Any touch brings the landscape controls back.
          onPointerDown: (_) => _showControlsTemporarily(),
          behavior: HitTestBehavior.translucent,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ColoredBox(
                color: Colors.black,
                child: WebViewWidget(controller: _controller),
              ),
              if (_isLoading && !_hasError)
                Positioned.fill(child: _buildLoadingState()),
              if (_hasError) Positioned.fill(child: _buildErrorState()),
              if (!_isFullscreen && _controlsVisible)
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  child: _buildTopBar(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xCC000000), Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: 'חזרה',
                onPressed: () => unawaited(_onBack()),
                icon: const Icon(Icons.arrow_forward_rounded),
                color: Colors.white,
              ),
              Expanded(
                child: Text(
                  widget.title.isEmpty ? 'מתנגן עכשיו' : widget.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'טען מחדש',
                onPressed: () => unawaited(_retry()),
                icon: const Icon(Icons.refresh_rounded),
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'N',
              style: TextStyle(
                color: AppColors.red,
                fontSize: 48,
                fontWeight: FontWeight.w900,
                height: 1,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 54,
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: !_isPreparing && _loadProgress > 0
                          ? _loadProgress / 100
                          : null,
                      strokeWidth: 2.5,
                      color: AppColors.red,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                  if (!_isPreparing && _loadProgress > 0)
                    Text(
                      '$_loadProgress%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _isPreparing ? 'מכין קישור צפייה…' : 'טוען את הסרטון…',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _isPreparing
                  ? 'יוצר קישור צפייה עדכני עבור הסרטון'
                  : 'מתחבר למקור הווידאו',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.all(26),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.red.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.red,
                  size: 34,
                ),
              ),
              const SizedBox(height: 19),
              const Text(
                'לא הצלחנו לטעון את הסרטון',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _errorMessage ?? 'המקור לא הצליח לפתוח את הקישור.',
                textAlign: TextAlign.center,
                style: AppTypography.body.copyWith(fontSize: 13),
              ),
              if (_errorDetail != null && _errorDetail!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SelectableText(
                    _errorDetail!,
                    textAlign: TextAlign.start,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      fontFamily: 'monospace',
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => unawaited(_retry()),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('נסה שוב'),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              TextButton.icon(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: const Text('חזרה לקטלוג'),
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet for picking a subtitle language and nudging its sync.
class _SubtitleSheet extends StatefulWidget {
  const _SubtitleSheet({
    required this.tracks,
    required this.activeLanguage,
    required this.activeUrl,
    required this.activeIsText,
    required this.offset,
    required this.onSelect,
    required this.onOffset,
  });

  final List<SubtitleTrack> tracks;
  final String? activeLanguage;
  final String? activeUrl;
  final bool activeIsText;
  final double offset;
  final Future<String?> Function(SubtitleTrack? track) onSelect;
  final ValueChanged<double> onOffset;

  @override
  State<_SubtitleSheet> createState() => _SubtitleSheetState();
}

class _SubtitleSheetState extends State<_SubtitleSheet> {
  bool _busy = false;
  String? _error;
  late String? _activeLanguage = widget.activeLanguage;
  late String? _activeUrl = widget.activeUrl;
  late bool _activeIsText = widget.activeIsText;
  late double _offset = widget.offset;

  Future<void> _pick(SubtitleTrack? track) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onSelect(track);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) {
        _activeLanguage = track?.language;
        _activeUrl = track?.url;
        _activeIsText = track?.isVideoSource != true;
      }
    });
  }

  void _nudge(double delta) {
    setState(() => _offset = (_offset + delta).clamp(-30.0, 30.0));
    widget.onOffset(delta);
  }

  @override
  Widget build(BuildContext context) {
    final hasActive = _activeLanguage != null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                'כתוביות וגרסאות',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.closed_caption_off_rounded,
                color: hasActive ? AppColors.muted : AppColors.red,
              ),
              title: const Text('כבוי'),
              trailing: hasActive
                  ? null
                  : const Icon(Icons.check_rounded, color: AppColors.red),
              onTap: _busy ? null : () => _pick(null),
            ),
            if (widget.tracks.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  'אין כתוביות זמינות לסרט הזה עדיין.',
                  style: AppTypography.body,
                ),
              ),
            for (final track in widget.tracks)
              ListTile(
                leading: Icon(
                  track.isVideoSource
                      ? Icons.movie_filter_rounded
                      : Icons.subtitles_rounded,
                ),
                title: Text(track.label),
                subtitle: Text(
                  track.isVideoSource
                      ? 'מקור וידאו חלופי · ממשיך מאותה נקודה'
                      : track.language.toUpperCase(),
                  style: AppTypography.meta,
                ),
                trailing: _activeUrl == track.url
                    ? const Icon(Icons.check_rounded, color: AppColors.red)
                    : Icon(
                        track.isVideoSource
                            ? Icons.play_circle_outline_rounded
                            : Icons.download_rounded,
                        color: AppColors.muted,
                      ),
                onTap: _busy ? null : () => _pick(track),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.red,
                  backgroundColor: Colors.white12,
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 12.5,
                  ),
                ),
              ),
            if (hasActive && _activeIsText) ...<Widget>[
              const Divider(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'סנכרון כתוביות',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'הקדם חצי שנייה',
                      onPressed: () => _nudge(-0.5),
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text(
                      '${_offset >= 0 ? '+' : ''}${_offset.toStringAsFixed(1)}s',
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 13,
                      ),
                    ),
                    IconButton(
                      tooltip: 'אחר חצי שנייה',
                      onPressed: () => _nudge(0.5),
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Text(
                  'אם הכתוביות מופיעות מוקדם מדי, לחץ + כדי לאחר אותן.',
                  style: AppTypography.meta,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

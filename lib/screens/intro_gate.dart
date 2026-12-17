import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../services/google_auth_service.dart';
import '../services/library_controller.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/google_auth_button.dart';
import '../widgets/notflix_logo.dart';
import '../widgets/outlined_text.dart';
import '../widgets/sign_in_form.dart';
import '../widgets/update_dialog.dart';

/// The launch sequence: the Notflix ident once, then the looping sign-in
/// backdrop with the Google button. [child] is the app itself.
///
/// Both clips are bundled assets. If the platform cannot play them (widget
/// tests, an unsupported codec) the sequence degrades to the next stage
/// instead of trapping the user on a black screen.
class IntroGate extends StatefulWidget {
  const IntroGate({
    super.key,
    required this.child,
    this.introAsset = 'assets/intro/Notflix_Intro.mp4',
    this.signInAsset = 'assets/intro/Loop_BG_Google_Sign-In.mp4',
  });

  final Widget child;
  final String introAsset;
  final String signInAsset;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

enum _Stage { intro, signIn, app }

class _IntroGateState extends State<IntroGate> {
  _Stage _stage = _Stage.intro;
  VideoPlayerController? _intro;
  VideoPlayerController? _loop;
  bool _googleBusy = false;
  String? _googleError;

  @override
  void initState() {
    super.initState();
    unawaited(_playIntro());
  }

  @override
  void dispose() {
    _intro?.removeListener(_watchIntro);
    unawaited(_intro?.dispose());
    unawaited(_loop?.dispose());
    super.dispose();
  }

  Future<void> _playIntro() async {
    final controller = VideoPlayerController.asset(widget.introAsset);
    try {
      await controller.initialize().timeout(const Duration(seconds: 12));
      await controller.setVolume(1);
      await controller.play();
      if (!mounted) {
        unawaited(_safelyDispose(controller));
        return;
      }
      controller.addListener(_watchIntro);
      setState(() => _intro = controller);
    } catch (_) {
      unawaited(_safelyDispose(controller));
      if (mounted) await _finishIntro();
    }
  }

  /// Disposing can itself hang when the platform side never came up, so it is
  /// never awaited.
  static Future<void> _safelyDispose(VideoPlayerController controller) async {
    try {
      await controller.dispose();
    } catch (_) {
      // Nothing to clean up on this platform.
    }
  }

  /// Advances when the ident ends (or fails mid-way), so a broken clip never
  /// leaves a frozen frame on screen.
  void _watchIntro() {
    final controller = _intro;
    if (controller == null || _stage != _Stage.intro) return;
    final value = controller.value;
    if (value.hasError) {
      unawaited(_finishIntro());
      return;
    }
    if (!value.isInitialized || value.duration <= Duration.zero) return;
    if (value.position >= value.duration - const Duration(milliseconds: 120)) {
      unawaited(_finishIntro());
    }
  }

  /// After the ident: straight to the app for a known account, otherwise the
  /// sign-in screen. The update check runs either way.
  Future<void> _finishIntro() async {
    if (_stage != _Stage.intro || !mounted) return;
    final old = _intro;
    old?.removeListener(_watchIntro);
    _syncAccountFromFirebase();
    final signedIn = LibraryScope.of(context).accountName.isNotEmpty;
    setState(() {
      _stage = signedIn ? _Stage.app : _Stage.signIn;
      _intro = null;
    });
    unawaited(old?.dispose());
    if (!signedIn) unawaited(_playLoop());
    unawaited(_checkForUpdate());
  }

  /// Keeps the saved account and avatar in step with the Firebase session,
  /// which survives restarts on its own.
  void _syncAccountFromFirebase() {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final library = LibraryScope.of(context);
      final email = user.email;
      if (email != null && email.isNotEmpty && library.accountName != email) {
        library.setAccountName(email);
      }
      final photo = user.photoURL ?? '';
      if (photo.isNotEmpty && library.accountPhoto != photo) {
        library.setAccountPhoto(photo);
      }
    } catch (_) {
      // Firebase unavailable (tests, offline build): keep what is saved.
    }
  }

  /// Blocks the app behind a forced-update dialog when a newer GitHub
  /// release exists. Offline (or no releases) simply means no dialog.
  Future<void> _checkForUpdate() async {
    unawaited(UpdateService.clearDownloadedApk());
    final update = await UpdateService.check();
    if (!mounted || update == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (dialogContext) => UpdateDialog(
        update: update,
        onUpdate: () => _openUpdate(dialogContext, update),
      ),
    );
  }

  Future<void> _openUpdate(
    BuildContext dialogContext,
    UpdateInfo update,
  ) async {
    final uri = Uri.tryParse(update.downloadUrl);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return;
    }
    // Installing the APK restarts the app; if it is somehow already the new
    // version, let the user through without a restart.
    final installed = await UpdateService.installedVersion();
    if (!dialogContext.mounted) return;
    if (UpdateService.compareVersions(installed, update.latestVersion) >= 0) {
      Navigator.of(dialogContext).pop();
    }
  }

  Future<void> _playLoop() async {
    final controller = VideoPlayerController.asset(widget.signInAsset);
    try {
      await controller.initialize().timeout(const Duration(seconds: 12));
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
      if (!mounted) {
        unawaited(_safelyDispose(controller));
        return;
      }
      setState(() => _loop = controller);
    } catch (_) {
      unawaited(_safelyDispose(controller));
    }
  }

  void _enterApp(String identifier, {String photoUrl = ''}) {
    if (_stage == _Stage.app) return;
    final library = LibraryScope.of(context);
    library.setAccountName(identifier);
    library.setAccountPhoto(photoUrl);
    final loop = _loop;
    setState(() {
      _stage = _Stage.app;
      _loop = null;
    });
    unawaited(loop?.dispose());
  }

  /// Real Google sign-in through Firebase Auth. A cancelled picker stays on
  /// this screen; a failure is shown under the button.
  Future<void> _googleSignIn() async {
    setState(() {
      _googleBusy = true;
      _googleError = null;
    });
    try {
      final account = await GoogleAuthService.instance.signIn();
      if (!mounted) return;
      if (account != null) {
        _enterApp(account.email, photoUrl: account.photoUrl);
        return;
      }
    } on GoogleAuthException catch (error) {
      if (mounted) setState(() => _googleError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _googleError = 'ההתחברות לגוגל נכשלה. נסה שוב.');
      }
    } finally {
      if (mounted && _stage != _Stage.app) {
        setState(() => _googleBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 520),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: switch (_stage) {
          _Stage.intro => _IntroStage(
            key: const ValueKey<String>('intro'),
            controller: _intro,
            onSkip: () => unawaited(_finishIntro()),
          ),
          _Stage.signIn => _SignInStage(
            key: const ValueKey<String>('signIn'),
            controller: _loop,
            onContinue: _enterApp,
            onGoogle: _googleSignIn,
            googleBusy: _googleBusy,
            googleError: _googleError,
          ),
          _Stage.app => KeyedSubtree(
            key: const ValueKey<String>('app'),
            child: widget.child,
          ),
        },
      ),
    );
  }
}

class _IntroStage extends StatelessWidget {
  const _IntroStage({
    super.key,
    required this.controller,
    required this.onSkip,
  });

  final VideoPlayerController? controller;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'דלג על הפתיח',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSkip,
        child: ColoredBox(
          color: Colors.black,
          child: Center(
            child: controller == null
                ? const SizedBox.shrink()
                : AspectRatio(
                    aspectRatio: controller!.value.aspectRatio,
                    child: VideoPlayer(controller!),
                  ),
          ),
        ),
      ),
    );
  }
}

class _SignInStage extends StatelessWidget {
  const _SignInStage({
    super.key,
    required this.controller,
    required this.onContinue,
    required this.onGoogle,
    required this.googleBusy,
    this.googleError,
  });

  final VideoPlayerController? controller;
  final ValueChanged<String> onContinue;
  final VoidCallback onGoogle;
  final bool googleBusy;
  final String? googleError;

  @override
  Widget build(BuildContext context) {
    final ready = controller != null && controller!.value.isInitialized;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (ready)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller!.value.size.width,
              height: controller!.value.size.height,
              child: VideoPlayer(controller!),
            ),
          )
        else
          const IntroBackdropFallback(),
        const IntroScrim(),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(28, 24, 28, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const NotflixMark(height: 54),
                    const SizedBox(height: 12),
                    OutlinedText(
                      'צפו בסדרות וסרטים בכל זמן, מכל מקום.',
                      textAlign: TextAlign.center,
                      strokeWidth: 1.1,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 34),
                    SignInForm(onSubmit: onContinue),
                    const SizedBox(height: 20),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Divider(
                            color: Colors.white.withValues(alpha: 0.16),
                            height: 1,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 12,
                          ),
                          child: Text(
                            'או',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: Colors.white.withValues(alpha: 0.16),
                            height: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    GoogleAuthButton(onPressed: onGoogle, busy: googleBusy),
                    if (googleError != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        googleError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFE87C03),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared dark scrim so text stays readable over the loop video.
class IntroScrim extends StatelessWidget {
  const IntroScrim({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: <double>[0, 0.45, 1],
          colors: <Color>[
            Color(0x66000000),
            Color(0x22000000),
            Color(0xCC000000),
          ],
        ),
      ),
    );
  }
}

/// A soft placeholder shown when the video cannot be played.
class IntroBackdropFallback extends StatelessWidget {
  const IntroBackdropFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.2,
          colors: <Color>[Color(0xFF2A0A0C), AppColors.background],
        ),
      ),
    );
  }
}

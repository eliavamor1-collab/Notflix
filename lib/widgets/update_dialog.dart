import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/update_service.dart';
import '../theme/app_theme.dart';

/// Blocking "a new version is out" dialog, in the app's red-on-black style.
///
/// It cannot be dismissed: the only way forward is installing the update,
/// which restarts the app on the new version. "עדכן עכשיו" downloads the APK
/// quietly, hands it to the system installer and deletes it afterwards.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.update});

  final UpdateInfo update;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

/// Shows the blocking update dialog when GitHub has a newer release.
///
/// Called after the intro and whenever the home page is refreshed, so a
/// published version is picked up without restarting the app.
Future<void> showUpdateIfAvailable(BuildContext context) async {
  final update = await UpdateService.check();
  if (!context.mounted || update == null) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.85),
    builder: (dialogContext) => UpdateDialog(update: update),
  );
}

class _UpdateDialogState extends State<UpdateDialog>
    with WidgetsBindingObserver {
  bool _busy = false;
  double _progress = 0;
  String? _error;
  File? _downloaded;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the installer: the APK has served its purpose.
    if (state == AppLifecycleState.resumed) {
      final file = _downloaded;
      _downloaded = null;
      if (file != null) {
        file.delete().ignore();
      }
    }
  }

  Future<void> _startUpdate() async {
    if (_busy) return;
    if (!UpdateService.hasApk(widget.update)) {
      // A page-only release: open it in the browser instead.
      final uri = Uri.tryParse(widget.update.downloadUrl);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    try {
      final file = await UpdateService.downloadApk(
        widget.update,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      _downloaded = file;
      if (!mounted) return;
      await UpdateService.installApk(file);
    } on UpdateException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      // Keep the technical cause on screen: it is the only trace a user can
      // send back when the install fails on their phone.
      final text = error.toString();
      if (mounted) {
        setState(
          () => _error =
              'העדכון נכשל: '
              '${text.length > 90 ? text.substring(0, 90) : text}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 26),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AppColors.red.withValues(alpha: 0.4),
              width: 1,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.7),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: const BoxDecoration(
                  color: AppColors.red,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(9)),
                ),
                child: const Column(
                  children: <Widget>[
                    Icon(
                      Icons.system_update_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                    SizedBox(height: 6),
                    Text(
                      'יצא עדכון חדש',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'גרסה ${update.latestVersion} מוכנה להתקנה',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'מותקן אצלך: ${update.installedVersion}',
                      textAlign: TextAlign.center,
                      style: AppTypography.meta.copyWith(
                        color: AppColors.muted,
                        fontSize: 11.5,
                      ),
                    ),
                    if (update.notes.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          9,
                          12,
                          9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceRaised,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          update.notes,
                          textAlign: TextAlign.center,
                          style: AppTypography.meta.copyWith(
                            color: AppColors.text,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (_busy) ...<Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: _progress == 0 ? null : _progress,
                          minHeight: 8,
                          backgroundColor: AppColors.surfaceRaised,
                          color: AppColors.red,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _progress == 0
                            ? 'מוריד את העדכון...'
                            : 'מוריד את העדכון... ${(_progress * 100).round()}%',
                        textAlign: TextAlign.center,
                        style: AppTypography.meta.copyWith(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ] else
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: _startUpdate,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.red,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(5),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          child: const Text('עדכן עכשיו'),
                        ),
                      ),
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 9),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFE87C03),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 9),
                    Text(
                      'אי אפשר להמשיך לאפליקציה בלי לעדכן',
                      textAlign: TextAlign.center,
                      style: AppTypography.meta.copyWith(
                        color: AppColors.mutedDeep,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

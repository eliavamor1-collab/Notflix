import 'package:flutter/material.dart';

import '../services/update_service.dart';
import '../theme/app_theme.dart';

/// Blocking "a new version is out" dialog, in the app's red-on-black style.
///
/// It cannot be dismissed: the only way forward is installing the update,
/// which restarts the app on the new version.
class UpdateDialog extends StatelessWidget {
  const UpdateDialog({super.key, required this.update, required this.onUpdate});

  final UpdateInfo update;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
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
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: onUpdate,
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

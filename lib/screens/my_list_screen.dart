import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../services/library_controller.dart';
import '../services/video_catalog.dart';
import '../theme/app_theme.dart';
import '../widgets/video_grid.dart';

/// The persisted "My List" tab.
class MyListScreen extends StatelessWidget {
  const MyListScreen({
    super.key,
    required this.onVideoTap,
    required this.onBrowse,
  });

  final ValueChanged<VideoItem> onVideoTap;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final library = LibraryScope.of(context);
    final videos = library.favoriteIds
        .map(VideoCatalog.findById)
        .whereType<VideoItem>()
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.screenPadding,
            10,
            AppSpacing.screenPadding,
            6,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              const Expanded(
                child: Text(
                  'הרשימה שלי',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              if (videos.isNotEmpty)
                Text(
                  videos.length == 1 ? 'כותר 1' : '${videos.length} כותרים',
                  style: AppTypography.meta.copyWith(
                    color: AppColors.mutedDeep,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: videos.isEmpty
              ? _EmptyList(onBrowse: onBrowse)
              : VideoGrid(
                  videos: videos,
                  onVideoTap: onVideoTap,
                  onRemove: (video) {
                    library.toggleFavorite(video.id);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('${video.title} הוסר מהרשימה שלי'),
                          action: SnackBarAction(
                            label: 'בטל',
                            onPressed: () => library.toggleFavorite(video.id),
                          ),
                        ),
                      );
                  },
                ),
        ),
      ],
    );
  }
}

class _EmptyList extends StatelessWidget {
  const _EmptyList({required this.onBrowse});

  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(
                Icons.bookmark_border_rounded,
                size: 34,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'הרשימה שלך ריקה',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'הוסף סרטים כדי למצוא אותם כאן בקלות, גם אחרי סגירת האפליקציה.',
              textAlign: TextAlign.center,
              style: AppTypography.body,
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onBrowse,
              icon: const Icon(Icons.explore_outlined, size: 19),
              label: const Text('עיין בקטלוג'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.text,
                side: const BorderSide(color: AppColors.mutedDeep),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.button),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

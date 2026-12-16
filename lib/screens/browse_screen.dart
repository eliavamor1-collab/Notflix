import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../theme/app_theme.dart';
import '../widgets/video_grid.dart';

/// Grid browser for a category or the user's list.
class BrowseScreen extends StatelessWidget {
  const BrowseScreen({
    super.key,
    required this.title,
    required this.videos,
    required this.onVideoTap,
    this.onRemove,
    this.emptyMessage = 'אין כאן עדיין סרטונים',
  });

  final String title;
  final List<VideoItem> videos;
  final ValueChanged<VideoItem> onVideoTap;
  final ValueChanged<VideoItem>? onRemove;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    // A screen that is entirely episodes is a series screen: every card would
    // otherwise repeat the show name that is already in the header.
    final isSeries =
        videos.length > 1 && videos.every((v) => v.episodeLabel != null);
    final countLabel = isSeries
        ? (videos.length == 1 ? 'פרק 1' : '${videos.length} פרקים')
        : (videos.length == 1 ? 'כותר 1' : '${videos.length} כותרים');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              title,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            if (videos.isNotEmpty)
              Text(
                countLabel,
                style: AppTypography.meta.copyWith(
                  color: AppColors.mutedDeep,
                  fontSize: 11,
                ),
              ),
          ],
        ),
      ),
      body: videos.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.movie_outlined,
                      size: 46,
                      color: AppColors.mutedDeep,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      emptyMessage,
                      textAlign: TextAlign.center,
                      style: AppTypography.body,
                    ),
                  ],
                ),
              ),
            )
          : VideoGrid(
              videos: videos,
              onVideoTap: onVideoTap,
              onRemove: onRemove,
              compactEpisodeTitles: isSeries,
            ),
    );
  }
}

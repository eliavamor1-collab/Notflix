import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../theme/app_theme.dart';
import 'video_card.dart';

/// Row heading with an optional "see all" action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.screenPadding,
        0,
        AppSpacing.screenPadding,
        AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              style: AppTypography.sectionTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onAction != null && actionLabel != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      actionLabel!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_left_rounded,
                      size: 17,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontal, Notflix-style row of landscape cards.
class VideoRow extends StatelessWidget {
  const VideoRow({
    super.key,
    required this.title,
    required this.videos,
    required this.onVideoTap,
    this.onSeeAll,
    this.showTitles = false,
    this.badgeBuilder,
    this.onLongPressVideo,
  });

  final String title;
  final List<VideoItem> videos;
  final ValueChanged<VideoItem> onVideoTap;
  final VoidCallback? onSeeAll;
  final bool showTitles;
  final String? Function(VideoItem video)? badgeBuilder;
  final ValueChanged<VideoItem>? onLongPressVideo;

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const SizedBox.shrink();

    const double cardWidth = 178;
    final double rowHeight = showTitles
        ? cardWidth * 9 / 16 + 64
        : cardWidth * 9 / 16 + 4;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: title,
            actionLabel: onSeeAll == null ? null : 'הצג הכל',
            onAction: onSeeAll,
          ),
          SizedBox(
            height: rowHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              physics: const BouncingScrollPhysics(),
              itemCount: videos.length,
              separatorBuilder: (context, index) => const SizedBox(width: 9),
              itemBuilder: (context, index) {
                final video = videos[index];
                return VideoThumbnailCard(
                  video: video,
                  width: cardWidth,
                  showTitle: showTitles,
                  badge: badgeBuilder?.call(video),
                  onTap: () => onVideoTap(video),
                  onLongPress: onLongPressVideo == null
                      ? null
                      : () => onLongPressVideo!(video),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal row of portrait posters, optionally with Top 10 ranks.
class PosterRow extends StatelessWidget {
  const PosterRow({
    super.key,
    required this.title,
    required this.videos,
    required this.onVideoTap,
    this.ranked = false,
    this.onSeeAll,
    this.badgeBuilder,
  });

  final String title;
  final List<VideoItem> videos;
  final ValueChanged<VideoItem> onVideoTap;
  final bool ranked;
  final VoidCallback? onSeeAll;
  final String? Function(VideoItem video)? badgeBuilder;

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const SizedBox.shrink();

    const double posterWidth = 116;
    const double rowHeight = posterWidth * 1.5 + 68;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: title,
            actionLabel: onSeeAll == null ? null : 'הצג הכל',
            onAction: onSeeAll,
          ),
          SizedBox(
            height: rowHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
              ),
              physics: const BouncingScrollPhysics(),
              itemCount: videos.length,
              separatorBuilder: (context, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final video = videos[index];
                return VideoPosterCard(
                  video: video,
                  width: posterWidth,
                  rank: ranked ? index + 1 : null,
                  badge: badgeBuilder?.call(video),
                  onTap: () => onVideoTap(video),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

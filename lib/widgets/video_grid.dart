import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../theme/app_theme.dart';
import 'video_card.dart';

/// Responsive poster grid shared by search, categories and My List.
class VideoGrid extends StatelessWidget {
  const VideoGrid({
    super.key,
    required this.videos,
    required this.onVideoTap,
    this.onRemove,
    this.padding = const EdgeInsets.all(AppSpacing.screenPadding),
    this.physics = const BouncingScrollPhysics(),
    this.controller,
    this.compactEpisodeTitles = false,
  });

  final List<VideoItem> videos;
  final ValueChanged<VideoItem> onVideoTap;
  final ValueChanged<VideoItem>? onRemove;
  final EdgeInsets padding;
  final ScrollPhysics physics;
  final ScrollController? controller;
  final bool compactEpisodeTitles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600
            ? 5
            : constraints.maxWidth >= 420
            ? 4
            : 3;
        const spacing = 10.0;
        final width =
            (constraints.maxWidth -
                padding.horizontal -
                spacing * (columns - 1)) /
            columns;
        final cellHeight = width * 1.5 + 56;

        return GridView.builder(
          controller: controller,
          // Extra bottom space so the last row can scroll clear of the
          // floating navigation pill without a permanent black band.
          padding: padding.copyWith(bottom: padding.bottom + 88),
          physics: physics,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: 8,
            childAspectRatio: width / cellHeight,
          ),
          itemCount: videos.length,
          itemBuilder: (context, index) {
            final video = videos[index];
            return VideoPosterCard(
              video: video,
              width: width,
              showTitle: true,
              compactEpisodeTitle: compactEpisodeTitles,
              onTap: () => onVideoTap(video),
              onRemove: onRemove == null ? null : () => onRemove!(video),
            );
          },
        );
      },
    );
  }
}

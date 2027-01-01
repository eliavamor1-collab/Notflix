import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../services/duration_store.dart';
import '../theme/app_theme.dart';
import 'catalog_artwork.dart';
import 'episode_badge.dart';

/// Full-bleed billboard at the top of the home screen.
class HeroBillboard extends StatelessWidget {
  const HeroBillboard({
    super.key,
    required this.video,
    required this.onPlay,
    required this.onMoreInfo,
    required this.isInList,
    required this.onToggleList,
  });

  final VideoItem video;
  final VoidCallback onPlay;
  final VoidCallback onMoreInfo;
  final bool isInList;
  final VoidCallback onToggleList;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = (media.size.height * 0.62).clamp(430.0, 590.0);

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // The billboard frame is tall (≈3:4), so the portrait poster fits
          // it far better than the 16:9 backdrop, which used to be cropped
          // into an awkward zoom. Top alignment keeps faces/titles in frame.
          CatalogArtwork(
            video: video,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            cacheWidth: 1000,
            fallback: const ColoredBox(color: AppColors.surface),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: <double>[0, 0.28, 0.55, 0.78, 1],
                colors: <Color>[
                  Color(0x99000000),
                  Color(0x22000000),
                  Color(0x88000000),
                  Color(0xF20A0A0A),
                  AppColors.background,
                ],
              ),
            ),
          ),
          if (video.episodeLabel != null)
            PositionedDirectional(
              top: 82,
              start: AppSpacing.screenPadding,
              child: EpisodeBadge(label: video.episodeLabel!, fontSize: 12),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.screenPadding,
                0,
                AppSpacing.screenPadding,
                22,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text(
                        'N',
                        style: TextStyle(
                          color: AppColors.red,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        video.episodeLabel == null ? 'סרט' : 'סדרה',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.4,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    video.displayTitle,
                    style: AppTypography.billboardTitle.copyWith(
                      shadows: <Shadow>[
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.55),
                          blurRadius: 18,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (video.episodeLabel != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      <String?>[
                        video.seasonLabel,
                        video.episodeLabel,
                      ].whereType<String>().join(' • '),
                      style: AppTypography.meta.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _HeroMeta(video: video),
                  if (video.description.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      video.description,
                      style: AppTypography.body.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onPlay,
                          icon: const Icon(Icons.play_arrow_rounded, size: 25),
                          label: const Text('נגן'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onMoreInfo,
                          icon: const Icon(
                            Icons.info_outline_rounded,
                            size: 20,
                          ),
                          label: const Text('מידע נוסף'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.16,
                            ),
                            side: BorderSide.none,
                            textStyle: AppTypography.button.copyWith(
                              fontSize: 13.5,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.button,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _CircleAction(
                        icon: isInList
                            ? Icons.check_rounded
                            : Icons.add_rounded,
                        tooltip: isInList
                            ? 'הסר מהרשימה שלי'
                            : 'הוסף לרשימה שלי',
                        onPressed: onToggleList,
                        filled: isInList,
                      ),
                    ],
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

class _HeroMeta extends StatelessWidget {
  const _HeroMeta({required this.video});

  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    final duration = video.duration.isNotEmpty
        ? video.displayDuration
        : DurationStore.of(video.id);
    final parts = <String>[
      if (video.year != null) '${video.year}',
      if (video.category.isNotEmpty) video.category,
      ?duration,
    ];

    return Row(
      children: <Widget>[
        if (parts.isNotEmpty)
          Flexible(
            child: Text(
              parts.join('  ·  '),
              style: AppTypography.meta.copyWith(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 12.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.16),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              color: filled ? AppColors.red : Colors.white,
              size: 23,
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/video_item.dart';
import '../services/duration_store.dart';
import '../services/library_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/catalog_artwork.dart';
import '../widgets/episode_badge.dart';
import '../widgets/video_card.dart';

/// Result returned by the details sheet to the caller.
class VideoDetailsResult {
  const VideoDetailsResult.play() : video = null, shouldPlay = true;

  const VideoDetailsResult.open(this.video) : shouldPlay = false;

  final VideoItem? video;
  final bool shouldPlay;
}

/// Bottom sheet with title details, actions and related titles.
class VideoDetailsSheet extends StatelessWidget {
  const VideoDetailsSheet({
    super.key,
    required this.video,
    required this.relatedVideos,
  });

  final VideoItem video;
  final List<VideoItem> relatedVideos;

  @override
  Widget build(BuildContext context) {
    final library = LibraryScope.of(context);
    final inList = library.isFavorite(video.id);
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadii.sheet),
            ),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadii.sheet),
            ),
            child: Stack(
              children: <Widget>[
                ListView(
                  controller: scrollController,
                  padding: EdgeInsets.only(bottom: bottomInset + 28),
                  children: <Widget>[
                    _SheetArtwork(video: video),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            video.displayTitle,
                            style: AppTypography.sheetTitle,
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
                                color: AppColors.mutedDeep,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          _SheetMeta(video: video),
                          const SizedBox(height: 16),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => Navigator.of(
                                    context,
                                  ).pop(const VideoDetailsResult.play()),
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 26,
                                  ),
                                  label: const Text('נגן'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _SquareAction(
                                icon: inList
                                    ? Icons.check_rounded
                                    : Icons.add_rounded,
                                label: inList ? 'ברשימה' : 'הרשימה שלי',
                                color: inList ? AppColors.red : AppColors.white,
                                onTap: () {
                                  final added = library.toggleFavorite(
                                    video.id,
                                  );
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          added
                                              ? '${video.title} נוסף לרשימה שלי'
                                              : '${video.title} הוסר מהרשימה שלי',
                                        ),
                                      ),
                                    );
                                },
                              ),
                              const SizedBox(width: 8),
                              _SquareAction(
                                icon: Icons.share_rounded,
                                label: 'שיתוף',
                                onTap: () => _share(context),
                              ),
                            ],
                          ),
                          if (video.description.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 22),
                            Text(
                              video.description,
                              style: AppTypography.body.copyWith(
                                color: AppColors.text,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          const Divider(),
                          const SizedBox(height: 16),
                          const Text(
                            'פרטים',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _InfoLine(
                            label: 'קטגוריה',
                            value: video.category.isEmpty
                                ? '—'
                                : video.category,
                          ),
                          _InfoLine(
                            label: 'משך',
                            value: _durationFor(video) ?? '—',
                          ),
                          if (video.year != null)
                            _InfoLine(label: 'שנה', value: '${video.year}'),
                          _InfoLine(
                            label: 'מקור',
                            value: video.driveLink.contains('gdplayer')
                                ? 'gdplayer.to'
                                : 'Google Drive',
                          ),
                        ],
                      ),
                    ),
                    if (relatedVideos.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 26),
                      const Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(
                          AppSpacing.lg,
                          0,
                          AppSpacing.lg,
                          12,
                        ),
                        child: Text(
                          'עוד כמו זה',
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      SizedBox(
                        height: 116 * 1.5 + 68,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                          ),
                          itemCount: relatedVideos.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            final related = relatedVideos[index];
                            return VideoPosterCard(
                              video: related,
                              width: 116,
                              onTap: () => Navigator.of(
                                context,
                              ).pop(VideoDetailsResult.open(related)),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
                PositionedDirectional(
                  top: 10,
                  start: 0,
                  end: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _share(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    await SharePlus.instance.share(
      ShareParams(
        text: '${video.title}\n${video.driveLink}',
        subject: video.title,
        sharePositionOrigin: origin,
      ),
    );
  }
}

class _SheetArtwork extends StatelessWidget {
  const _SheetArtwork({required this.video});

  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 270,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CatalogArtwork(
            video: video,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            cacheWidth: 1000,
            useBackdrop: true,
            fallback: const ColoredBox(color: AppColors.surface),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: <double>[0, 0.45, 1],
                colors: <Color>[
                  Color(0x59000000),
                  Color(0x33000000),
                  AppColors.background,
                ],
              ),
            ),
          ),
          PositionedDirectional(
            top: 8,
            start: 8,
            child: SafeArea(
              bottom: false,
              child: Material(
                color: Colors.black.withValues(alpha: 0.55),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  tooltip: 'סגור',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 22),
                  color: Colors.white,
                ),
              ),
            ),
          ),
          if (video.episodeLabel != null)
            PositionedDirectional(
              bottom: 14,
              end: 14,
              child: EpisodeBadge(label: video.episodeLabel!, fontSize: 11),
            ),
          PositionedDirectional(
            bottom: 12,
            start: 16,
            child: Row(
              children: <Widget>[
                const Text(
                  'N',
                  style: TextStyle(
                    color: AppColors.red,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  video.episodeLabel == null ? 'סרט' : 'סדרה',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Catalog duration, or the one learned during playback.
String? _durationFor(VideoItem video) {
  if (video.duration.isNotEmpty) return video.displayDuration;
  return DurationStore.of(video.id);
}

class _SheetMeta extends StatelessWidget {
  const _SheetMeta({required this.video});

  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (video.year != null) '${video.year}',
      if (_durationFor(video) != null) _durationFor(video)!,
      // For an episode the category is its own show, already in the heading.
      if (video.category.isNotEmpty && video.episodeLabel == null)
        video.category,
    ];

    return Row(
      children: <Widget>[
        if (parts.isNotEmpty)
          Flexible(
            child: Text(
              parts.join('  ·  '),
              style: AppTypography.meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

class _SquareAction extends StatelessWidget {
  const _SquareAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AppColors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.button),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.button),
          child: Container(
            width: 68,
            height: 48,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(AppRadii.button),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 18, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: AppTypography.meta.copyWith(color: AppColors.mutedDeep),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.meta.copyWith(color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

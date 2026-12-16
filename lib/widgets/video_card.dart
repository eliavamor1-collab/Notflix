import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../services/duration_store.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'catalog_artwork.dart';
import 'episode_badge.dart';

/// Landscape 16:9 card used in the horizontal catalog rows.
class VideoThumbnailCard extends StatefulWidget {
  const VideoThumbnailCard({
    super.key,
    required this.video,
    required this.onTap,
    this.width = 178,
    this.showTitle = false,
    this.badge,
    this.progress,
    this.onLongPress,
  });

  final VideoItem video;
  final VoidCallback onTap;
  final double width;
  final bool showTitle;
  final String? badge;
  final double? progress;
  final VoidCallback? onLongPress;

  @override
  State<VideoThumbnailCard> createState() => _VideoThumbnailCardState();
}

class _VideoThumbnailCardState extends State<VideoThumbnailCard> {
  bool _hovered = false;

  /// Notflix-style preview: after holding a card briefly, an info panel
  /// appears. It is cancelled on movement so scrolling never triggers it.
  Timer? _previewTimer;
  bool _previewing = false;
  Offset? _pointerDownAt;

  @override
  void dispose() {
    _previewTimer?.cancel();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointerDownAt = event.position;
    _previewTimer?.cancel();
    _previewTimer = Timer(AppMotion.previewDelay, () {
      if (mounted) setState(() => _previewing = true);
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _pointerDownAt;
    if (start == null) return;
    if ((event.position - start).distance > kTouchSlop) {
      _cancelPreview();
    }
  }

  void _cancelPreview() {
    _previewTimer?.cancel();
    _previewTimer = null;
    _pointerDownAt = null;
    if (_previewing && mounted) setState(() => _previewing = false);
  }

  @override
  Widget build(BuildContext context) {
    // The category is already the row heading under the card, so repeating it
    // here reads like a fake series name ("סרטים נוספים"). Show facts instead.
    final duration = widget.video.duration.isNotEmpty
        ? widget.video.displayDuration
        : DurationStore.of(widget.video.id) ?? '';
    final meta = <String>[
      if (widget.video.year != null) '${widget.video.year}',
      if (duration.isNotEmpty) duration,
    ];

    final card = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedScale(
            scale: _hovered || _previewing ? 1.035 : 1,
            duration: AppMotion.of(context, AppMotion.fast),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.fast),
              width: widget.width,
              height: widget.width * 9 / 16,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.card),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: _hovered ? 0.75 : 0.35,
                    ),
                    blurRadius: _hovered ? 18 : 10,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.card),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Artwork(
                      video: widget.video,
                      cacheWidth: 520,
                      useBackdrop: true,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: <double>[0.5, 1],
                          colors: <Color>[
                            Colors.transparent,
                            Color(0x99000000),
                          ],
                        ),
                      ),
                    ),
                    if (widget.badge != null)
                      PositionedDirectional(
                        top: 7,
                        start: 7,
                        child: _CardBadge(label: widget.badge!),
                      ),
                    if (widget.video.episodeLabel != null && !_previewing)
                      PositionedDirectional(
                        bottom: widget.progress != null ? 14 : 8,
                        start: 7,
                        child: EpisodeBadge(label: widget.video.episodeLabel!),
                      ),
                    if (_hovered && !_previewing)
                      const Center(child: _PlayBubble()),
                    if (widget.progress != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _ProgressBar(value: widget.progress!),
                      ),
                    if (_previewing)
                      Positioned.fill(
                        child: _PreviewPanel(video: widget.video),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.showTitle) ...<Widget>[
          const SizedBox(height: 8),
          SizedBox(
            width: widget.width,
            child: Text(
              widget.video.displayTitle,
              style: AppTypography.cardTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (meta.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              meta.join(' • '),
              style: AppTypography.meta.copyWith(fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ],
    );

    return Semantics(
      button: true,
      label: '${widget.video.title}, ${widget.video.category}',
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: (_) => _cancelPreview(),
        onPointerCancel: (_) => _cancelPreview(),
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          borderRadius: BorderRadius.circular(AppRadii.card),
          splashColor: Colors.white10,
          highlightColor: Colors.transparent,
          child: card,
        ),
      ),
    );
  }
}

/// Portrait poster card used for grids, search results and top ranked rows.
class VideoPosterCard extends StatefulWidget {
  const VideoPosterCard({
    super.key,
    required this.video,
    required this.onTap,
    this.width = 122,
    this.showTitle = true,
    this.compactEpisodeTitle = false,
    this.rank,
    this.badge,
    this.onRemove,
  });

  final VideoItem video;
  final VoidCallback onTap;
  final double width;
  final bool showTitle;

  /// Inside a series view the show name is already in the header, so the card
  /// shows the season instead of repeating "שם - עונה 1 פרק 4".
  final bool compactEpisodeTitle;
  final int? rank;
  final String? badge;
  final VoidCallback? onRemove;

  @override
  State<VideoPosterCard> createState() => _VideoPosterCardState();
}

class _VideoPosterCardState extends State<VideoPosterCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final duration = widget.video.duration.isNotEmpty
        ? widget.video.displayDuration
        : DurationStore.of(widget.video.id) ?? '';
    final meta = <String>[
      if (widget.video.year != null) '${widget.video.year}',
      if (duration.isNotEmpty) duration,
    ];

    return Semantics(
      button: true,
      label: widget.video.title,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedScale(
                scale: _hovered ? 1.035 : 1,
                duration: AppMotion.of(context, AppMotion.fast),
                curve: Curves.easeOut,
                child: AnimatedContainer(
                  duration: AppMotion.of(context, AppMotion.fast),
                  width: widget.width,
                  height: widget.width * 1.5,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: _hovered ? 0.7 : 0.35,
                        ),
                        blurRadius: _hovered ? 16 : 9,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        _Artwork(video: widget.video, cacheWidth: 360),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppGradients.cardScrim,
                          ),
                        ),
                        if (widget.badge != null)
                          PositionedDirectional(
                            top: 7,
                            start: 7,
                            child: _CardBadge(label: widget.badge!),
                          ),
                        if (widget.video.episodeLabel != null)
                          PositionedDirectional(
                            bottom: 8,
                            end: 7,
                            child: EpisodeBadge(
                              label: widget.video.episodeLabel!,
                              fontSize: 9,
                            ),
                          ),
                        if (widget.rank != null)
                          PositionedDirectional(
                            bottom: 6,
                            start: 8,
                            child: _RankNumber(rank: widget.rank!),
                          ),
                        if (widget.onRemove != null)
                          PositionedDirectional(
                            top: 4,
                            end: 4,
                            child: _RoundIconButton(
                              icon: Icons.close_rounded,
                              tooltip: 'הסר מהרשימה',
                              onPressed: widget.onRemove!,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.showTitle) ...<Widget>[
                const SizedBox(height: 8),
                SizedBox(
                  width: widget.width,
                  child: Text(
                    widget.compactEpisodeTitle
                        ? widget.video.episodeCardTitle
                        : widget.video.displayTitle,
                    style: AppTypography.cardTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (meta.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    meta.join(' • '),
                    style: AppTypography.meta.copyWith(fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Displays the remote or bundled artwork with a graceful fallback.
class _Artwork extends StatelessWidget {
  const _Artwork({
    required this.video,
    this.cacheWidth,
    this.useBackdrop = false,
  });

  final VideoItem video;
  final int? cacheWidth;
  final bool useBackdrop;

  @override
  Widget build(BuildContext context) {
    return CatalogArtwork(
      video: video,
      fit: BoxFit.cover,
      alignment: useBackdrop ? Alignment.center : Alignment.topCenter,
      cacheWidth: cacheWidth,
      useBackdrop: useBackdrop,
      fallback: _ArtworkFallback(title: video.title),
    );
  }
}

class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final initial = title.trim().isEmpty ? '?' : title.trim().characters.first;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[AppColors.surfaceRaised, AppColors.surface],
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.w900,
            color: Colors.white.withValues(alpha: 0.28),
          ),
        ),
      ),
    );
  }
}

class _CardBadge extends StatelessWidget {
  const _CardBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.red,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _PlayBubble extends StatelessWidget {
  const _PlayBubble();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white70),
      ),
      child: const Icon(
        Icons.play_arrow_rounded,
        color: Colors.white,
        size: 27,
      ),
    );
  }
}

/// Info overlay shown after a short hold on a card, like Notflix's preview.
class _PreviewPanel extends StatelessWidget {
  const _PreviewPanel({required this.video});

  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    final meta = <String>[
      if (video.year != null) '${video.year}',
      if (video.duration.isNotEmpty) video.displayDuration,
      if (video.category.isNotEmpty) video.category,
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const <double>[0.3, 1],
          colors: <Color>[
            Colors.transparent,
            Colors.black.withValues(alpha: 0.9),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 27,
                  height: 27,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 19,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    video.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
            if (meta.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                meta.join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 3.5,
      color: Colors.white24,
      alignment: AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: value.clamp(0.03, 1),
        child: const ColoredBox(color: AppColors.red),
      ),
    );
  }
}

class _RankNumber extends StatelessWidget {
  const _RankNumber({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    // Notflix-style Top 10 numeral: a solid dark digit with a thick white
    // outline on top, so it stays legible over any poster.
    final base = TextStyle(
      fontSize: 54,
      fontWeight: FontWeight.w900,
      height: 0.86,
      letterSpacing: -2,
      shadows: <Shadow>[
        Shadow(color: Colors.black.withValues(alpha: 0.75), blurRadius: 10),
      ],
    );

    return Stack(
      alignment: AlignmentDirectional.bottomStart,
      children: <Widget>[
        Text(
          '$rank',
          style: base.copyWith(
            color: AppColors.surface.withValues(alpha: 0.85),
          ),
        ),
        Text(
          '$rank',
          style: base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4
              ..color = Colors.white,
          ),
        ),
      ],
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: Colors.black.withValues(alpha: 0.65),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(icon, size: 16, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

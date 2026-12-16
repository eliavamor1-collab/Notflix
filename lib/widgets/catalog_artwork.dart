import 'package:flutter/material.dart';

import '../models/video_item.dart';

/// Displays a title's artwork from the web when a [VideoItem.thumbnailUrl] is
/// available, otherwise from the bundled [VideoItem.thumbnailAsset].
///
/// Both paths share the same graceful fallback so a broken or missing image
/// never leaves an empty hole in the UI.
class CatalogArtwork extends StatelessWidget {
  const CatalogArtwork({
    super.key,
    required this.video,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.topCenter,
    this.cacheWidth,
    this.useBackdrop = false,
  });

  final VideoItem video;

  /// Shown while a remote image loads and whenever an image fails to load.
  final Widget fallback;

  final BoxFit fit;
  final AlignmentGeometry alignment;

  /// Decode at display resolution instead of the source size, so full-size
  /// posters don't blow the image cache and cause jank while scrolling.
  final int? cacheWidth;

  /// Wide screens (billboard, details header) prefer the landscape backdrop
  /// so the picture isn't cropped to the top half of a portrait poster.
  final bool useBackdrop;

  @override
  Widget build(BuildContext context) {
    final url = useBackdrop && video.backdropUrl.isNotEmpty
        ? video.backdropUrl
        : video.thumbnailUrl;

    final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
    if (scheme == 'https' || scheme == 'http') {
      return Image.network(
        url,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return fallback;
        },
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: child,
          );
        },
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    if (video.thumbnailAsset.isNotEmpty) {
      return Image.asset(
        video.thumbnailAsset,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return fallback;
  }
}

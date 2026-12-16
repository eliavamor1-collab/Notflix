import 'package:flutter/material.dart';

import '../app_info.dart';
import '../models/video_item.dart';
import '../services/library_controller.dart';
import '../services/video_catalog.dart';
import '../theme/app_theme.dart';
import '../widgets/catalog_artwork.dart';
import '../widgets/episode_badge.dart';
import '../widgets/notflix_logo.dart';

/// The profile sheet: who you are, what you have been watching, and every
/// housekeeping action in one place.
///
/// It listens to the [LibraryController], so clearing the history or saving a
/// title updates the counts immediately without closing the sheet.
class ProfileSheet extends StatefulWidget {
  const ProfileSheet({
    super.key,
    required this.onOpenList,
    required this.onOpenVideo,
    this.onClearImageCache,
  });

  /// Jumps to the "My List" tab.
  final VoidCallback onOpenList;

  /// Opens one recently watched title.
  final ValueChanged<VideoItem> onOpenVideo;

  /// Clears the decoded artwork cache; hidden when the app cannot do it.
  final VoidCallback? onClearImageCache;

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  static const int _maxRecent = 8;

  @override
  Widget build(BuildContext context) {
    final library = LibraryScope.of(context);

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final recent = <VideoItem>[
          for (final id in library.recentIds)
            if (VideoCatalog.findById(id) case final VideoItem video) video,
        ];
        final favoriteCount = library.favoriteIds.length;
        final catalogCount = VideoCatalog.allVideos.length;

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const _ProfileHeader(),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: <Widget>[
                      _StatPill(
                        icon: Icons.video_library_rounded,
                        label: '${_thousands(catalogCount)} כותרים בקטלוג',
                      ),
                      _StatPill(
                        icon: Icons.bookmark_rounded,
                        label: favoriteCount == 0
                            ? 'הרשימה ריקה'
                            : favoriteCount == 1
                            ? 'כותר 1 ברשימה'
                            : '$favoriteCount ברשימה',
                      ),
                      if (recent.isNotEmpty)
                        _StatPill(
                          icon: Icons.history_rounded,
                          label: recent.length == 1
                              ? 'נצפה לאחרונה 1'
                              : '${recent.length} נצפו לאחרונה',
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (recent.isEmpty)
                    const _EmptyHistory()
                  else ...<Widget>[
                    _SectionTitle(
                      title: 'המשך לצפייה',
                      actionLabel: 'נקה היסטוריה',
                      onAction: library.clearRecent,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 176,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: recent.length.clamp(0, _maxRecent),
                        separatorBuilder: (context, index) =>
                            const SizedBox(width: 9),
                        itemBuilder: (context, index) {
                          final video = recent[index];
                          return _RecentCard(
                            video: video,
                            onTap: () => widget.onOpenVideo(video),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  _ActionTile(
                    icon: Icons.bookmark_outline_rounded,
                    title: 'הרשימה שלי',
                    subtitle: favoriteCount == 0
                        ? 'עוד אין כותרים שמורים'
                        : favoriteCount == 1
                        ? 'כותר אחד שמור'
                        : '$favoriteCount כותרים שמורים',
                    onTap: widget.onOpenList,
                  ),
                  _ActionTile(
                    icon: Icons.history_toggle_off_rounded,
                    title: 'נקה היסטוריית צפייה',
                    subtitle: 'מסיר את הכותרים מ"המשך לצפייה"',
                    onTap: recent.isEmpty ? null : library.clearRecent,
                  ),
                  _ActionTile(
                    icon: Icons.search_off_rounded,
                    title: 'נקה חיפושים אחרונים',
                    subtitle: 'מסיר את החיפושים מהצעות החיפוש',
                    onTap: library.recentSearches.isEmpty
                        ? null
                        : library.clearSearches,
                  ),
                  if (widget.onClearImageCache != null)
                    _ActionTile(
                      icon: Icons.image_outlined,
                      title: 'נקה מטמון תמונות',
                      subtitle: 'משחרר זיכרון וטוען מחדש את הכרזות',
                      onTap: widget.onClearImageCache,
                    ),
                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 12),
                  Center(
                    child: Column(
                      children: <Widget>[
                        const NotflixMark(height: 14),
                        const SizedBox(height: 6),
                        Text(
                          'גרסה $appVersion · ${_thousands(catalogCount)} כותרים',
                          style: AppTypography.meta.copyWith(
                            color: AppColors.mutedDeep,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'כל התוכן מוזרם מ-Google Drive',
                          style: AppTypography.meta.copyWith(
                            color: AppColors.mutedDeep,
                            fontSize: 11,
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
      },
    );
  }
}

/// 4833 -> "4,833" so the counts stay readable at a glance.
String _thousands(int value) {
  final digits = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    final account = LibraryScope.of(context).accountName;
    return Row(
      children: <Widget>[
        const ProfileAvatar(size: 54),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'הספרייה שלי',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                account.isEmpty ? 'הספרייה האישית שלך' : 'מחובר כ־$account',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.meta.copyWith(
                  color: AppColors.muted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        const NotflixMark(height: 16),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(9, 6, 11, 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: AppColors.muted),
          const SizedBox(width: 5),
          Text(label, style: AppTypography.meta.copyWith(fontSize: 11)),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: AppColors.muted,
            ),
            child: Text(
              actionLabel!,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.video, required this.onTap});

  final VideoItem video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final episode = video.episodeLabel;
    return Semantics(
      button: true,
      label: video.title,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: SizedBox(
          width: 92,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.card),
                child: SizedBox(
                  width: 92,
                  height: 138,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      CatalogArtwork(
                        video: video,
                        cacheWidth: 276,
                        fallback: const ColoredBox(
                          color: AppColors.surfaceRaised,
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: AppGradients.cardScrim,
                        ),
                      ),
                      if (episode != null)
                        PositionedDirectional(
                          bottom: 6,
                          start: 5,
                          child: EpisodeBadge(label: episode, fontSize: 8.5),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                video.displayTitle,
                style: AppTypography.cardTitle.copyWith(fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.history_rounded,
            size: 18,
            color: AppColors.mutedDeep,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'עוד לא צפית בכלום - כל כותר שתפתח יופיע כאן להמשך צפייה',
              style: AppTypography.meta.copyWith(
                color: AppColors.muted,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(2, 10, 2, 10),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(
                icon,
                size: 18,
                color: enabled ? AppColors.text : AppColors.mutedDeep,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: enabled ? AppColors.text : AppColors.mutedDeep,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: AppTypography.meta.copyWith(
                      color: AppColors.muted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            if (enabled)
              const Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: AppColors.mutedDeep,
              ),
          ],
        ),
      ),
    );
  }
}

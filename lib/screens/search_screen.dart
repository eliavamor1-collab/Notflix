import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../services/duration_store.dart';
import '../services/library_controller.dart';
import '../services/video_catalog.dart';
import '../theme/app_theme.dart';
import '../widgets/catalog_artwork.dart';
import '../widgets/episode_badge.dart';
import '../widgets/video_card.dart';
import 'browse_screen.dart';

/// Notflix-style live search over titles, categories and descriptions.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.videos,
    required this.onVideoTap,
    this.focusRequest = 0,
  });

  final List<VideoItem> videos;
  final ValueChanged<VideoItem> onVideoTap;

  /// Incremented by the shell when the header search icon is tapped, so the
  /// field focuses itself (and opens the keyboard) even if the tab is open.
  final int focusRequest;

  @override
  State<SearchScreen> createState() => SearchScreenState();
}

class SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.focusRequest > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusNode.requestFocus(),
      );
    }
  }

  @override
  void didUpdateWidget(SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest) {
      _focusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _setQuery(String value) {
    setState(() => _query = value);
    if (_controller.text != value) {
      _controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
  }

  /// Fills the field and remembers the term for the "חיפושים אחרונים" row.
  void _submitQuery(String value) {
    _setQuery(value);
    LibraryScope.of(context).addSearch(value);
  }

  /// Collapses every series into one cell so 200 episodes cannot flood the
  /// results. Movies stay individual cards.
  List<Object> _groupResults(List<VideoItem> results) {
    if (results.isEmpty) return const <Object>[];

    final episodesBySeries = <String, List<VideoItem>>{};
    for (final video in VideoCatalog.allVideos) {
      if (video.episodeLabel == null) continue;
      episodesBySeries
          .putIfAbsent(_seriesKey(video), () => <VideoItem>[])
          .add(video);
    }
    for (final episodes in episodesBySeries.values) {
      episodes.sort(_compareEpisodes);
    }

    final cells = <Object>[];
    final seenSeries = <String>{};
    for (final video in results) {
      if (video.episodeLabel == null) {
        cells.add(video);
        continue;
      }

      final key = _seriesKey(video);
      if (!seenSeries.add(key)) continue;

      final episodes = episodesBySeries[key];
      final display = video.displayTitle.trim();
      cells.add(
        episodes == null || episodes.isEmpty
            ? video
            : _SeriesGroup(
                title: display.isEmpty ? video.category : display,
                episodes: episodes,
              ),
      );
    }
    return cells;
  }

  /// Series identity: usually the title without its episode tail, but a bare
  /// "פרק 3" is scoped by category so unrelated shows never merge.
  static String _seriesKey(VideoItem video) {
    final display = video.displayTitle.trim();
    if (display.isEmpty ||
        RegExp(r'^(פרק|עונה|חלק|season)').hasMatch(display)) {
      return '${video.category}|$display';
    }
    return display;
  }

  static int _compareEpisodes(VideoItem a, VideoItem b) {
    final byNumber = VideoItem.compareEpisodes(a, b);
    if (byNumber != 0) return byNumber;
    return a.title.compareTo(b.title);
  }

  @override
  Widget build(BuildContext context) {
    // Use the ranked catalog search so prefix matches surface first; the old
    // inline filter searched raw catalog order and buried the best matches.
    final results = VideoCatalog.search(_query);
    final cells = _groupResults(results);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.screenPadding,
            12,
            AppSpacing.screenPadding,
            14,
          ),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: AppColors.text, fontSize: 14),
            onChanged: (value) => setState(() => _query = value),
            onSubmitted: _submitQuery,
            decoration: InputDecoration(
              hintText: 'חפש סרטים, קטגוריות או שנים',
              prefixIcon: const Icon(Icons.search_rounded, size: 22),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'נקה חיפוש',
                      onPressed: () => _setQuery(''),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
            ),
          ),
        ),
        Expanded(
          child: _query.trim().isEmpty
              ? _SearchSuggestions(
                  videos: widget.videos,
                  recentSearches: LibraryScope.of(context).recentSearches,
                  onSuggestionTap: _submitQuery,
                  onClearSearches: () =>
                      LibraryScope.of(context).clearSearches(),
                )
              : results.isEmpty
              ? _NoResults(query: _query)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        AppSpacing.screenPadding,
                        0,
                        AppSpacing.screenPadding,
                        10,
                      ),
                      child: Text(
                        '${cells.length} ${cells.length == 1 ? 'תוצאה' : 'תוצאות'} עבור "$_query"',
                        style: AppTypography.meta.copyWith(
                          color: AppColors.mutedDeep,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      child: _SearchResultsGrid(
                        cells: cells,
                        onVideoTap: widget.onVideoTap,
                        onSeriesTap: (group) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (context) => BrowseScreen(
                                title: group.title,
                                videos: group.episodes,
                                onVideoTap: widget.onVideoTap,
                                emptyMessage: 'אין פרקים זמינים לסדרה הזו.',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _SearchSuggestions extends StatelessWidget {
  const _SearchSuggestions({
    required this.videos,
    required this.recentSearches,
    required this.onSuggestionTap,
    required this.onClearSearches,
  });

  final List<VideoItem> videos;
  final List<String> recentSearches;
  final ValueChanged<String> onSuggestionTap;
  final VoidCallback onClearSearches;

  @override
  Widget build(BuildContext context) {
    // "Trending" = the categories with the most titles, so the chips reflect
    // what the catalog actually offers instead of an arbitrary order.
    final counts = <String, int>{};
    for (final video in videos) {
      if (video.category.isEmpty) continue;
      counts[video.category] = (counts[video.category] ?? 0) + 1;
    }
    final trending = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final titles = videos.take(6).toList(growable: false);

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.screenPadding,
        4,
        AppSpacing.screenPadding,
        112,
      ),
      children: <Widget>[
        if (recentSearches.isNotEmpty) ...<Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'חיפושים אחרונים',
                  style: AppTypography.sectionTitle,
                ),
              ),
              TextButton(onPressed: onClearSearches, child: const Text('נקה')),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final term in recentSearches)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  avatar: const Icon(Icons.history_rounded, size: 14),
                  label: Text(term),
                  onPressed: () => onSuggestionTap(term),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
        const Text('מגמות עכשיו', style: AppTypography.sectionTitle),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final category in trending)
              ActionChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                label: Text(category),
                onPressed: () => onSuggestionTap(category),
              ),
          ],
        ),
        const SizedBox(height: 28),
        const Text('כותרים בקטלוג', style: AppTypography.sectionTitle),
        const SizedBox(height: 4),
        for (final video in titles)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => onSuggestionTap(video.title),
            leading: Stack(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 56,
                    height: 32,
                    child: CatalogArtwork(
                      video: video,
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      cacheWidth: 160,
                      useBackdrop: true,
                      fallback: const ColoredBox(
                        color: AppColors.surfaceRaised,
                      ),
                    ),
                  ),
                ),
                if (video.episodeLabel != null)
                  PositionedDirectional(
                    bottom: 1,
                    start: 1,
                    child: EpisodeBadge(
                      label: video.episodeLabel!,
                      fontSize: 7.5,
                    ),
                  ),
              ],
            ),
            title: Text(
              video.displayTitle,
              style: AppTypography.cardTitle.copyWith(fontSize: 13.5),
            ),
            subtitle: Text(
              <String>[
                if (video.year != null) '${video.year}',
                if (video.duration.isNotEmpty)
                  video.displayDuration
                else
                  ?DurationStore.of(video.id),
              ].join(' · '),
              style: AppTypography.meta.copyWith(fontSize: 11),
            ),
            trailing: const Icon(
              Icons.chevron_left_rounded,
              color: AppColors.mutedDeep,
              size: 20,
            ),
          ),
        if (titles.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'הקטלוג עדיין ריק. הוסף סרטונים לקובץ content/videos.json.',
              style: AppTypography.body,
            ),
          ),
      ],
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.search_off_rounded,
              size: 52,
              color: AppColors.mutedDeep,
            ),
            const SizedBox(height: 14),
            Text(
              'לא נמצאו תוצאות עבור "$query"',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'נסה לחפש שם אחר, קטגוריה או שנה.',
              textAlign: TextAlign.center,
              style: AppTypography.body,
            ),
          ],
        ),
      ),
    );
  }
}

/// All episodes of one series, shown as a single search result.
class _SeriesGroup {
  const _SeriesGroup({required this.title, required this.episodes});

  final String title;
  final List<VideoItem> episodes;
}

class _SearchResultsGrid extends StatelessWidget {
  const _SearchResultsGrid({
    required this.cells,
    required this.onVideoTap,
    required this.onSeriesTap,
  });

  final List<Object> cells;
  final ValueChanged<VideoItem> onVideoTap;
  final ValueChanged<_SeriesGroup> onSeriesTap;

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
        const padding = EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          0,
          AppSpacing.screenPadding,
          88,
        );
        final width =
            (constraints.maxWidth -
                padding.horizontal -
                spacing * (columns - 1)) /
            columns;
        final cellHeight = width * 1.5 + 56;

        return GridView.builder(
          padding: padding,
          physics: const BouncingScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: 8,
            childAspectRatio: width / cellHeight,
          ),
          itemCount: cells.length,
          itemBuilder: (context, index) {
            final cell = cells[index];
            if (cell is _SeriesGroup) {
              return _SeriesStackCard(
                group: cell,
                width: width,
                onTap: () => onSeriesTap(cell),
              );
            }

            final video = cell as VideoItem;
            return VideoPosterCard(
              video: video,
              width: width,
              showTitle: true,
              onTap: () => onVideoTap(video),
            );
          },
        );
      },
    );
  }
}

/// A deck of three posters representing a whole series.
class _SeriesStackCard extends StatelessWidget {
  const _SeriesStackCard({
    required this.group,
    required this.width,
    required this.onTap,
  });

  final _SeriesGroup group;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final frontWidth = width - 16;
    final frontHeight = frontWidth * 1.5;
    final sample = group.episodes.first;
    final year = group.episodes
        .map((episode) => episode.year)
        .firstWhere((value) => value != null, orElse: () => null);

    Widget layer(double darken) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.card + 2),
          // A thin black rim separates the three stacked posters.
          border: Border.all(color: Colors.black, width: 1.2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.card),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CatalogArtwork(
                video: sample,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                cacheWidth: 360,
                fallback: const ColoredBox(color: AppColors.surfaceRaised),
              ),
              if (darken > 0)
                ColoredBox(color: Colors.black.withValues(alpha: darken)),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: width,
            height: frontHeight + 16,
            child: Stack(
              children: <Widget>[
                Positioned(
                  right: 16,
                  top: 16,
                  width: frontWidth,
                  height: frontHeight,
                  child: layer(0.55),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  width: frontWidth,
                  height: frontHeight,
                  child: layer(0.3),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  width: frontWidth,
                  height: frontHeight,
                  child: layer(0),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: width,
            child: Text(
              group.title,
              style: AppTypography.cardTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            <String>[
              '${group.episodes.length} פרקים',
              if (year != null) '$year',
            ].join(' · '),
            style: AppTypography.meta.copyWith(fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

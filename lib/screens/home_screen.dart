import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../services/link_service.dart';
import '../services/library_controller.dart';
import '../services/video_catalog.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/catalog_sections.dart';
import '../widgets/hero_billboard.dart';
import '../widgets/notflix_logo.dart';
import '../widgets/skeleton.dart';
import '../widgets/update_dialog.dart';
import 'browse_screen.dart';
import 'my_list_screen.dart';
import 'player_screen.dart';
import 'profile_sheet.dart';
import 'search_screen.dart';
import 'video_details_sheet.dart';

/// App shell: billboard home, live search and the persisted My List.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Height of the custom header, excluding the top inset and breathing gap.
const double _headerBarHeight = 56;

/// Extra gap above the header when the system status bar is hidden.
const double _headerTopGap = 6;

class _HomeScreenState extends State<HomeScreen> {
  List<VideoItem> _videos = const <VideoItem>[];
  List<VideoItem> _recommended = const <VideoItem>[];

  /// The big top title. Picked once per app launch (not on every rebuild or
  /// pull-to-refresh) at random from the curated "מבחר מהקטלוג" selection.
  VideoItem? _billboardVideo;
  int _searchFocusRequest = 0;
  bool _isLoading = true;
  String? _error;
  int _tabIndex = 0;

  /// Only the header listens to this, so scrolling never rebuilds the rows.
  final ValueNotifier<bool> _solidHeader = ValueNotifier<bool>(false);

  final ScrollController _homeScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _homeScrollController.addListener(_handleHomeScroll);
    _loadCatalog();
  }

  @override
  void dispose() {
    _homeScrollController
      ..removeListener(_handleHomeScroll)
      ..dispose();
    _solidHeader.dispose();
    super.dispose();
  }

  void _handleHomeScroll() {
    final solid =
        _homeScrollController.hasClients && _homeScrollController.offset > 210;
    if (solid != _solidHeader.value) {
      _solidHeader.value = solid;
    }
  }

  Future<void> _loadCatalog({
    bool forceReload = false,
    bool showSkeleton = true,
  }) async {
    setState(() {
      if (showSkeleton) {
        _isLoading = true;
      }
      _error = null;
    });

    try {
      final videos = await VideoCatalog.loadVideos(forceReload: forceReload);
      if (!mounted) return;
      final recommended = _buildRecommendations(videos);
      // Roll the billboard once per launch; a catalog refresh keeps the
      // current pick unless that title disappeared from the catalog.
      final current = _billboardVideo;
      if (current == null || !videos.any((v) => v.id == current.id)) {
        _billboardVideo = _pickBillboard(recommended, videos);
      }
      setState(() {
        _videos = videos;
        _recommended = recommended;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException
            ? error.message
            : 'אירעה שגיאה בלתי צפויה בטעינת הקטלוג.';
        _isLoading = false;
      });
    }
  }

  /// Random hero title from the curated recommendation pool. Episodes are
  /// excluded so the big top slot always promotes a standalone film with
  /// artwork; falls back to any film, then to the catalog's featured title.
  VideoItem? _pickBillboard(
    List<VideoItem> recommended,
    List<VideoItem> videos,
  ) {
    bool isFilmWithPoster(VideoItem video) =>
        video.episodeLabel == null && video.thumbnailUrl.isNotEmpty;

    final pool = recommended.where(isFilmWithPoster).toList(growable: false);
    if (pool.isNotEmpty) {
      return pool[Random().nextInt(pool.length)];
    }
    final films = videos.where(isFilmWithPoster).toList(growable: false);
    if (films.isNotEmpty) {
      return films[Random().nextInt(films.length)];
    }
    return VideoCatalog.featuredVideo;
  }

  /// A short, varied selection — not the entire catalog.
  static List<VideoItem> _buildRecommendations(List<VideoItem> videos) {
    const int limit = 12;
    final picked = <VideoItem>[];

    void add(VideoItem video) {
      if (picked.length < limit && !picked.contains(video)) picked.add(video);
    }

    for (final video in videos) {
      if (video.isFeatured) add(video);
    }
    final seenCategories = <String>{};
    for (final video in videos) {
      if (picked.length >= limit) break;
      if (seenCategories.add(video.category)) add(video);
    }
    for (final video in videos) {
      if (picked.length >= limit) break;
      add(video);
    }
    return List<VideoItem>.unmodifiable(picked);
  }

  void _selectTab(int index) {
    if (_tabIndex == index) {
      // Tapping the current tab (home) jumps back to the top.
      if (index == 0) _scrollHomeToTop();
      return;
    }
    // The search field lives in its own tab; closing the tab must not leave
    // the on-screen keyboard hovering over the other pages.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tabIndex = index);
    if (index == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollHomeToTop());
    }
  }

  void _scrollHomeToTop() {
    if (!_homeScrollController.hasClients) return;
    _homeScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDetails(VideoItem video) async {
    VideoItem? current = video;

    while (current != null && mounted) {
      final item = current;
      final result = await showModalBottomSheet<VideoDetailsResult>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.68),
        builder: (context) => VideoDetailsSheet(
          video: item,
          relatedVideos: VideoCatalog.relatedTo(item),
        ),
      );

      if (!mounted || result == null) return;
      if (result.shouldPlay) {
        await _play(item);
        return;
      }
      current = result.video;
    }
  }

  Future<void> _play(VideoItem video) async {
    final parsed = LinkService.parseDriveLink(video.driveLink);
    if (parsed == null) {
      _showMessage('קישור הסרטון אינו תקין. בדוק אותו בקובץ videos.json');
      return;
    }

    LibraryScope.of(context).markWatched(video.id);

    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 360),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (context, animation, secondaryAnimation) => PlayerScreen(
          previewUrl: parsed.isEmbedUrl ? parsed.fileId : null,
          driveUrl: parsed.isEmbedUrl
              ? null
              : LinkService.buildDriveViewUrl(parsed),
          title: video.playbackTitle,
          videoId: video.id,
          versions: video.versions,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.02, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleFavorite(VideoItem video) async {
    final added = LibraryScope.of(context).toggleFavorite(video.id);
    _showMessage(
      added
          ? '${video.title} נוסף לרשימה שלי'
          : '${video.title} הוסר מהרשימה שלי',
    );
  }

  void _openBrowse(String title, List<VideoItem> videos) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => BrowseScreen(
          title: title,
          videos: videos,
          onVideoTap: _openDetails,
          emptyMessage: 'אין עדיין כותרים בקטגוריה הזו.',
        ),
      ),
    );
  }

  void _openFavorites() => _selectTab(2);

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            // Build only the visible tab: search tiles and My List's image
            // grid no longer load while the user is browsing home.
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.medium),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: KeyedSubtree(
                key: ValueKey<int>(_tabIndex),
                child: _buildActiveTab(topInset),
              ),
            ),
          ),
          PositionedDirectional(
            bottom: 12,
            start: 22,
            end: 22,
            child: _FloatingNavBar(selected: _tabIndex, onSelected: _selectTab),
          ),
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            child: AnimatedBuilder(
              animation: _solidHeader,
              builder: (context, child) => _Header(
                solid: _solidHeader.value || _tabIndex != 0,
                onLogoTap: () {
                  if (_tabIndex != 0) {
                    _selectTab(0);
                  } else if (_homeScrollController.hasClients) {
                    _homeScrollController.animateTo(
                      0,
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
                onSearchTap: () {
                  // Open the search tab with the field focused and the
                  // keyboard ready, not just the tab.
                  setState(() => _searchFocusRequest++);
                  _selectTab(1);
                },
                onProfileTap: _showProfileSheet,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTab(double topInset) {
    // Content runs edge to edge and behind the floating nav; each scrollable
    // adds its own bottom breathing room instead of a black band here.
    switch (_tabIndex) {
      case 1:
        return Padding(
          padding: EdgeInsets.only(
            top: topInset + _headerBarHeight + _headerTopGap,
          ),
          child: SearchScreen(
            videos: _videos,
            onVideoTap: _openDetails,
            focusRequest: _searchFocusRequest,
          ),
        );
      case 2:
        return Padding(
          padding: EdgeInsets.only(
            top: topInset + _headerBarHeight + _headerTopGap,
          ),
          child: MyListScreen(
            onVideoTap: _openDetails,
            onBrowse: () => _selectTab(0),
          ),
        );
      default:
        return _buildHomeTab();
    }
  }

  Widget _buildHomeTab() {
    if (_isLoading) {
      return const HomeSkeleton();
    }

    if (_error != null) {
      return _ErrorState(
        message: _error!,
        onRetry: () => _loadCatalog(forceReload: true),
      );
    }

    if (_videos.isEmpty) {
      return _EmptyCatalog(onRetry: () => _loadCatalog(forceReload: true));
    }

    final library = LibraryScope.of(context);
    final featured = _billboardVideo ?? VideoCatalog.featuredVideo;
    // Compute these once per build instead of once per section/sliver item.
    final recent = library.recentIds
        .map(VideoCatalog.findById)
        .whereType<VideoItem>()
        .toList(growable: false);
    final favorites = library.favoriteIds
        .map(VideoCatalog.findById)
        .whereType<VideoItem>()
        .toList(growable: false);
    final sectionCount = _homeSectionCount(recent, favorites);

    return RefreshIndicator(
      onRefresh: () async {
        await _loadCatalog(forceReload: true, showSkeleton: false);
        // A pull on the home page also looks for a published update.
        if (mounted) await showUpdateIfAvailable(context);
      },
      color: AppColors.red,
      backgroundColor: AppColors.surfaceRaised,
      child: CustomScrollView(
        controller: _homeScrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: <Widget>[
          if (featured != null)
            SliverToBoxAdapter(
              child: HeroBillboard(
                video: featured,
                onPlay: () => _play(featured),
                onMoreInfo: () => _openDetails(featured),
                isInList: library.isFavorite(featured.id),
                onToggleList: () => _toggleFavorite(featured),
              ),
            ),
          SliverList.builder(
            itemCount: sectionCount + 4,
            itemBuilder: (context, index) {
              if (index == 0) return const SizedBox(height: 4);
              if (index <= sectionCount) {
                return _buildHomeSection(index - 1, recent, favorites);
              }
              switch (index - sectionCount) {
                case 1:
                  return const SizedBox(height: 8);
                case 2:
                  return const SizedBox.shrink();
                default:
                  return const SizedBox(height: 108);
              }
            },
          ),
        ],
      ),
    );
  }

  int _homeSectionCount(List<VideoItem> recent, List<VideoItem> favorites) {
    return 2 + // recommended + popular
        (recent.isEmpty ? 0 : 1) +
        (favorites.isEmpty ? 0 : 1) +
        VideoCatalog.getAllCategories().length;
  }

  Widget _buildHomeSection(
    int index,
    List<VideoItem> recent,
    List<VideoItem> favorites,
  ) {
    final categories = VideoCatalog.getAllCategories();

    var i = 0;
    if (recent.isNotEmpty) {
      if (i++ == index) {
        return VideoRow(
          title: 'נצפה לאחרונה',
          videos: recent,
          onVideoTap: _openDetails,
          showTitles: true,
        );
      }
    }

    if (i++ == index) {
      return VideoRow(
        title: 'מבחר מהקטלוג',
        videos: _recommended,
        onVideoTap: _openDetails,
        onSeeAll: () => _openBrowse('מבחר מהקטלוג', _recommended),
        showTitles: true,
        badgeBuilder: (video) => video.isFeatured ? 'מומלץ' : null,
      );
    }

    if (i++ == index) {
      return PosterRow(
        title: 'מובילי האוסף',
        videos: _videos.take(10).toList(growable: false),
        onVideoTap: _openDetails,
        ranked: true,
      );
    }

    if (favorites.isNotEmpty && i++ == index) {
      return PosterRow(
        title: 'הרשימה שלי',
        videos: favorites,
        onVideoTap: _openDetails,
        onSeeAll: _openFavorites,
      );
    }

    final category = categories[index - i];
    final categoryVideos = VideoCatalog.getByCategory(category);
    return VideoRow(
      title: category,
      // Long series (200+ episodes) stay usable: the row shows the first
      // few and "see all" opens the full grid.
      videos: categoryVideos.take(20).toList(growable: false),
      onVideoTap: _openDetails,
      onSeeAll: () => _openBrowse(category, categoryVideos),
      showTitles: true,
    );
  }

  Future<void> _showProfileSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
      ),
      builder: (sheetContext) {
        return ProfileSheet(
          onOpenList: () {
            Navigator.of(sheetContext).pop();
            _selectTab(2);
          },
          onOpenVideo: (video) {
            Navigator.of(sheetContext).pop();
            _openDetails(video);
          },
          onClearImageCache: () {
            Navigator.of(sheetContext).pop();
            imageCache
              ..clear()
              ..clearLiveImages();
            _loadCatalog(forceReload: true, showSkeleton: false);
            _showMessage('מטמון התמונות נוקה');
          },
        );
      },
    );
  }
}

/// Notflix-style floating pill navigation: a compact bar that hovers above
/// the content with a soft shadow, instead of a full-width bottom bar.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  static const List<(IconData, IconData, String)> _tabs =
      <(IconData, IconData, String)>[
        (Icons.home_outlined, Icons.home_rounded, 'בית'),
        (Icons.search_rounded, Icons.search_rounded, 'חיפוש'),
        (Icons.bookmark_border_rounded, Icons.bookmark_rounded, 'הרשימה שלי'),
      ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(29),
        border: Border.all(color: AppColors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: _NavItem(
                icon: _tabs[i].$1,
                selectedIcon: _tabs[i].$2,
                label: _tabs[i].$3,
                selected: selected == i,
                onTap: () => onSelected(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.white : AppColors.mutedDeep;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(29),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(selected ? selectedIcon : icon, size: 23, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Translucent dark pill/circle used for the header controls, so they stay
/// readable over bright artwork like the Notflix app.
class _GlassSurface extends StatelessWidget {
  const _GlassSurface({
    required this.onTap,
    required this.child,
    required this.radius,
    this.tooltip,
  });

  final VoidCallback onTap;
  final Widget child;
  final double radius;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.solid,
    required this.onLogoTap,
    required this.onSearchTap,
    required this.onProfileTap,
  });

  final bool solid;
  final VoidCallback onLogoTap;
  final VoidCallback onSearchTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.medium),
      // Never a solid bar: a scrim that deepens slightly while scrolling so
      // the artwork stays visible behind the header (like Notflix).
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const <double>[0, 0.62, 1],
          colors: <Color>[
            Colors.black.withValues(alpha: solid ? 0.82 : 0.58),
            Colors.black.withValues(alpha: solid ? 0.34 : 0.1),
            Colors.transparent,
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: _headerTopGap),
          child: SizedBox(
            height: _headerBarHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: <Widget>[
                  GestureDetector(
                    onTap: onLogoTap,
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 10,
                      ),
                      child: NotflixMark(height: 18),
                    ),
                  ),
                  const Spacer(),
                  _GlassSurface(
                    onTap: onSearchTap,
                    radius: 19,
                    tooltip: 'חיפוש',
                    child: const SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.search_rounded,
                        size: 21,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ProfileAvatar(size: 38, onTap: onProfileTap),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 100, 32, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.red.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: AppColors.red,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'לא הצלחנו לטעון את הקטלוג',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.body,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 19),
              label: const Text('נסה שוב'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 100, 32, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.video_library_outlined,
              size: 56,
              color: AppColors.mutedDeep,
            ),
            const SizedBox(height: 16),
            const Text(
              'הקטלוג ריק',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'הוסף סרטונים לקובץ content/videos.json והרץ רענון.',
              textAlign: TextAlign.center,
              style: AppTypography.body,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 19),
              label: const Text('רענן'),
            ),
          ],
        ),
      ),
    );
  }
}

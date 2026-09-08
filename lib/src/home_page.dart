import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'bili_api.dart';
import 'history_page.dart';
import 'login_sheet.dart';
import 'models.dart';
import 'search_page.dart';
import 'settings.dart';
import 'space_page.dart';
import 'sponsor_block.dart';
import 'video_card.dart';
import 'video_page.dart';
import 'web_login.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.service});

  final BiliService service;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final PageController _pageController = PageController(initialPage: 2);
  BiliUser? _user;
  String _mode = 'popular';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final user = await widget.service.restoreSession();
      if (!mounted) return;
      setState(() => _user = user);
      if (user != null) _pageController.jumpToPage(1);
    } catch (_) {
      // Session restore is best-effort; feed pages load independently.
    }
  }

  void _switchToMode(String mode) {
    if (_mode == mode) return;
    final index = ['recommend', 'following', 'popular'].indexOf(mode);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _onPageChanged(int index) {
    final mode = ['recommend', 'following', 'popular'][index];
    if (mode != _mode) {
      setState(() => _mode = mode);
    }
  }

  Future<void> _showLogin() async {
    final user = await showModalBottomSheet<BiliUser>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => LoginSheet(service: widget.service),
    );
    if (user == null || !mounted) return;
    setState(() => _user = user);
    _pageController.animateToPage(
      1,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录？'),
        content: const Text('将删除这台设备上加密保存的哔哩哔哩会话。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.service.logout();
    try {
      await WebLoginScreen.clearCookies();
    } catch (_) {
      // The API session is already cleared. Cookie cleanup is best-effort on
      // platforms where an embedded WebView is unavailable.
    }
    if (!mounted) return;
    setState(() => _user = null);
    // If on following tab, switch to popular
    if (_mode == 'following') {
      _pageController.jumpToPage(2);
    }
  }

  void _openVideo(VideoSummary video) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoPage(service: widget.service, summary: video),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header row: avatar + search + settings
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Row(
                children: [
                  _Header(
                    user: _user,
                    onLogin: _showLogin,
                    onAvatarTap: () {
                      if (_user != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SpacePage(
                              service: widget.service,
                              mid: _user!.id,
                              initialUser: SpaceUser(
                                mid: _user!.id,
                                name: _user!.name,
                                face: _user!.avatarUrl,
                                sign: '',
                                sex: '',
                                level: 0,
                              ),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SearchPage(service: widget.service),
                          ),
                        );
                      },
                      child: Container(
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: isDark
                              ? const Color(0xFF242A36)
                              : const Color(0xFFE5E5EA),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: isDark
                                  ? const Color(0xFF929CAC)
                                  : const Color(0xFF8E8E93),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '搜索视频、UP 主',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark
                                    ? const Color(0xFF697383)
                                    : const Color(0xFF8E8E93),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    key: const Key('settings-button'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SettingsPage(
                            service: widget.service,
                            user: _user,
                            onLogout: _logout,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.settings_outlined, size: 20),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                ],
              ),
            ),
            // Tab chips
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Row(
                children: [
                  ChoiceChip(
                    key: const Key('recommend-tab'),
                    selected: _mode == 'recommend',
                    onSelected: (_) => _switchToMode('recommend'),
                    avatar: const Icon(Icons.auto_awesome_rounded, size: 15),
                    label: const Text('推荐', style: TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('following-tab'),
                    selected: _mode == 'following',
                    onSelected: (_) => _switchToMode('following'),
                    avatar: const Icon(Icons.people_alt_rounded, size: 15),
                    label: const Text('关注', style: TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('popular-tab'),
                    selected: _mode == 'popular',
                    onSelected: (_) => _switchToMode('popular'),
                    avatar: const Icon(Icons.local_fire_department, size: 15),
                    label: const Text('热门', style: TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
                  const Spacer(),
                  IconButton(
                    key: const Key('history-button'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => HistoryPage(service: widget.service),
                        ),
                      );
                    },
                    icon: const Icon(Icons.history_rounded, size: 20),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    tooltip: '历史记录',
                  ),
                ],
              ),
            ),
            // Content
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                children: [
                  _FeedPage(
                    mode: 'recommend',
                    service: widget.service,
                    user: _user,
                    settings: context.settings,
                    onLogin: _showLogin,
                    onOpenVideo: _openVideo,
                  ),
                  _FeedPage(
                    mode: 'following',
                    service: widget.service,
                    user: _user,
                    settings: context.settings,
                    onLogin: _showLogin,
                    onOpenVideo: _openVideo,
                  ),
                  _FeedPage(
                    mode: 'popular',
                    service: widget.service,
                    user: _user,
                    settings: context.settings,
                    onLogin: _showLogin,
                    onOpenVideo: _openVideo,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// _FeedPage – independent feed for each tab
// ---------------------------------------------------------------------------

class _FeedPage extends StatefulWidget {
  const _FeedPage({
    required this.service,
    required this.mode,
    required this.user,
    required this.settings,
    required this.onLogin,
    required this.onOpenVideo,
  });

  final BiliService service;
  final String mode;
  final BiliUser? user;
  final AppSettings settings;
  final VoidCallback onLogin;
  final void Function(VideoSummary) onOpenVideo;

  @override
  State<_FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<_FeedPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _scrollController = ScrollController();
  List<VideoSummary> _videos = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  String? _paginationError;
  int _page = 0;
  String _offset = '';
  final Map<int, int> _followerCache = {};
  Timer? _prefetchTimer;
  int _loadGeneration = 0;
  late String _settingsSignature;

  @override
  void initState() {
    super.initState();
    _settingsSignature = _currentSettingsSignature();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _prefetchTimer?.cancel();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _schedulePrefetch() {
    _prefetchTimer?.cancel();
    if (!_hasMore || _loading || _loadingMore) return;
    if (_page > 1 && _videos.isNotEmpty) return;
    if (_page >= 4) return;
    _prefetchTimer = Timer(const Duration(seconds: 2), () {
      if (_hasMore && !_loading && !_loadingMore) {
        _loadNextPage();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _FeedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSignature = _currentSettingsSignature();
    final settingsChanged = nextSignature != _settingsSignature;
    _settingsSignature = nextSignature;
    if (widget.mode == 'following' && widget.user == null) {
      if (oldWidget.user != null) {
        _loadGeneration++;
        _prefetchTimer?.cancel();
        setState(() {
          _videos = const [];
          _loading = false;
          _loadingMore = false;
          _hasMore = true;
          _offset = '';
        });
      }
      return;
    }
    if (settingsChanged ||
        (oldWidget.user != widget.user && widget.mode == 'following')) {
      unawaited(_refreshCurrent());
    }
  }

  String _currentSettingsSignature() {
    final settings = widget.settings;
    return [
      settings.hideAds,
      settings.titleFilterEnabled,
      settings.minFollowerCount,
      settings.minViewCount,
      settings.maxVideoAgeDays,
    ].join(':');
  }

  void _onScroll() {
    if (!_scrollController.hasClients ||
        _loading ||
        _loadingMore ||
        !_hasMore) {
      return;
    }
    if (_scrollController.position.extentAfter < 700) _loadNextPage();
  }

  Future<void>? _loadNextPage() {
    if (_loading || _loadingMore || !_hasMore) return null;
    return switch (widget.mode) {
      'following' => _loadFollowing(),
      'recommend' => _loadRecommend(),
      _ => _loadPopular(),
    };
  }

  Future<void> _refreshCurrent() => switch (widget.mode) {
    'following' => _loadFollowing(refresh: true),
    'recommend' => _loadRecommend(refresh: true),
    _ => _loadPopular(refresh: true),
  };

  Future<void> _loadInitial() {
    if (widget.mode == 'following' && widget.user == null) {
      setState(() => _loading = false);
      return Future.value();
    }
    return _refreshCurrent();
  }

  int _beginLoad({required bool refresh}) {
    if (refresh) _loadGeneration++;
    final generation = _loadGeneration;
    setState(() {
      if (refresh) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
      _paginationError = null;
    });
    return generation;
  }

  void _finishLoad({required bool refresh, required int generation}) {
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      if (refresh) {
        _loading = false;
      } else {
        _loadingMore = false;
      }
    });
    _schedulePrefetch();
  }

  void _setLoadError(
    Object error, {
    required bool refresh,
    required int generation,
  }) {
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      if (refresh) {
        _error = error.toString();
      } else {
        _paginationError = error.toString();
      }
    });
  }

  List<VideoSummary> _mergeVideos(
    List<VideoSummary> current,
    List<VideoSummary> incoming,
  ) {
    final seen = current.map((video) => video.bvid).toSet();
    return [...current, ...incoming.where((video) => seen.add(video.bvid))];
  }

  void _prefetchVisibleDetails(Iterable<VideoSummary> videos) {
    for (final video in videos.take(4)) {
      unawaited(() async {
        try {
          await widget.service.detail(video.bvid);
        } catch (_) {
          // Prefetch is optional; the video page performs the normal retry.
        }
      }());
    }
  }

  Future<void> _loadPopular({bool refresh = false}) async {
    if ((_loading || _loadingMore) && !refresh) return;
    final nextPage = refresh ? 1 : _page + 1;
    final generation = _beginLoad(refresh: refresh);
    try {
      final titleFilterOn = widget.settings.titleFilterEnabled;
      final maxAgeDays = widget.settings.maxVideoAgeDays;
      final incoming = await widget.service.popular(page: nextPage);
      if (!mounted || generation != _loadGeneration) return;

      List<VideoSummary> filtered = titleFilterOn
          ? incoming
                .where((v) => !SponsorBlockService.isSponsoredTitle(v.title))
                .toList()
          : incoming;

      if (maxAgeDays > 0) {
        final cutoff =
            DateTime.now().millisecondsSinceEpoch ~/ 1000 - maxAgeDays * 86400;
        filtered = filtered
            .where((v) => v.pubdate <= 0 || v.pubdate >= cutoff)
            .toList();
      }

      setState(() {
        final merged = refresh ? filtered : _mergeVideos(_videos, filtered);
        _page = nextPage;
        _offset = '';
        _videos = merged;
        _hasMore = incoming.isNotEmpty;
      });
      _prefetchVisibleDetails(incoming);
    } catch (error) {
      _setLoadError(error, refresh: refresh, generation: generation);
    } finally {
      _finishLoad(refresh: refresh, generation: generation);
    }
  }

  Future<void> _loadRecommend({bool refresh = false}) async {
    if ((_loading || _loadingMore) && !refresh) return;
    final nextPage = refresh ? 1 : _page + 1;
    final generation = _beginLoad(refresh: refresh);
    try {
      final titleFilterOn = widget.settings.titleFilterEnabled;
      final minFollowers = widget.settings.minFollowerCount;
      final minViews = widget.settings.minViewCount;
      final maxAgeDays = widget.settings.maxVideoAgeDays;
      final incoming = await widget.service.recommend(
        page: nextPage,
        hideAds: widget.settings.hideAds,
      );
      if (!mounted || generation != _loadGeneration) return;

      // Filter by view count (no extra API calls needed)
      List<VideoSummary> viewFiltered = incoming;
      if (minViews > 0) {
        viewFiltered = incoming.where((v) => v.viewCount >= minViews).toList();
      }

      // Filter by publish date
      List<VideoSummary> ageFiltered = viewFiltered;
      if (maxAgeDays > 0) {
        final cutoff =
            DateTime.now().millisecondsSinceEpoch ~/ 1000 - maxAgeDays * 86400;
        ageFiltered = viewFiltered
            .where((v) => v.pubdate <= 0 || v.pubdate >= cutoff)
            .toList();
      }

      // Filter by follower count if enabled
      List<VideoSummary> followerFiltered = ageFiltered;
      if (minFollowers > 0) {
        followerFiltered = await _filterByFollowers(ageFiltered, minFollowers);
      }
      if (!mounted || generation != _loadGeneration) return;

      setState(() {
        final filtered = titleFilterOn
            ? followerFiltered
                  .where((v) => !SponsorBlockService.isSponsoredTitle(v.title))
                  .toList()
            : followerFiltered;
        final merged = refresh ? filtered : _mergeVideos(_videos, filtered);
        _page = nextPage;
        _offset = '';
        _videos = merged;
        _hasMore = incoming.isNotEmpty;
      });
      _prefetchVisibleDetails(incoming);
    } catch (error) {
      _setLoadError(error, refresh: refresh, generation: generation);
    } finally {
      _finishLoad(refresh: refresh, generation: generation);
    }
  }

  Future<List<VideoSummary>> _filterByFollowers(
    List<VideoSummary> videos,
    int minFollowers,
  ) async {
    final mids = <int>{};
    final uncached = <int>{};
    for (final v in videos) {
      if (v.ownerMid <= 0) continue;
      mids.add(v.ownerMid);
      if (!_followerCache.containsKey(v.ownerMid)) {
        uncached.add(v.ownerMid);
      }
    }
    // Fetch uncached follower counts sequentially to avoid rate limiting
    if (uncached.isNotEmpty) {
      for (final mid in uncached) {
        try {
          final stat = await widget.service.relationStat(mid);
          _followerCache[mid] = stat.follower;
        } catch (_) {
          _followerCache[mid] = 0; // treat API errors as 0
        }
      }
    }
    if (!mounted) return videos;
    return videos.where((v) {
      final followers = _followerCache[v.ownerMid];
      return followers == null || followers >= minFollowers;
    }).toList();
  }

  Future<void> _loadFollowing({bool refresh = false}) async {
    if (widget.user == null) return;
    if ((_loading || _loadingMore) && !refresh) return;
    final cursor = refresh ? '' : _offset;
    final generation = _beginLoad(refresh: refresh);
    try {
      final titleFilterOn = widget.settings.titleFilterEnabled;
      final page = await widget.service.following(offset: cursor);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        final videos = titleFilterOn
            ? page.videos
                  .where((v) => !SponsorBlockService.isSponsoredTitle(v.title))
                  .toList()
            : page.videos;
        _page = 0;
        _offset = page.offset;
        _videos = refresh ? videos : _mergeVideos(_videos, videos);
        _hasMore =
            page.hasMore && page.offset.isNotEmpty && page.offset != cursor;
      });
      _prefetchVisibleDetails(page.videos);
    } catch (error) {
      _setLoadError(error, refresh: refresh, generation: generation);
    } finally {
      _finishLoad(refresh: refresh, generation: generation);
    }
  }

  String get _eyebrow => switch (widget.mode) {
    'following' => 'FOLLOWING',
    'recommend' => 'FOR YOU',
    _ => 'DISCOVER',
  };

  String get _title => switch (widget.mode) {
    'following' => '我的关注',
    'recommend' => '为你推荐',
    _ => '正在热门',
  };

  @override
  Widget build(BuildContext context) {
    super.build(context); // required for AutomaticKeepAliveClientMixin

    // Following tab without logged-in user: show login prompt
    if (widget.mode == 'following' && widget.user == null) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.people_outline_rounded,
                size: 50,
                color: isDark
                    ? const Color(0xFF697383)
                    : const Color(0xFF8E8E93),
              ),
              const SizedBox(height: 14),
              Text(
                '登录后查看关注动态',
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFFA8B1BF)
                      : const Color(0xFF8E8E93),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: widget.onLogin,
                icon: const Icon(Icons.login_rounded),
                label: const Text('登录'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshCurrent,
      child: CustomScrollView(
        key: Key('${widget.mode}-feed-scroll'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _eyebrow,
                          style: const TextStyle(
                            color: Color(0xFFFB8EAC),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Row(
                    children: [
                      Icon(
                        Icons.south_rounded,
                        size: 12,
                        color: Color(0xFF697383),
                      ),
                      SizedBox(width: 4),
                      Text(
                        '滑动加载',
                        style: TextStyle(color: Color(0xFF697383), fontSize: 9),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_loading && _videos.isEmpty)
            const _FeedLoadingSkeleton()
          else if (_error != null && _videos.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _ErrorView(message: _error!, onRetry: _refreshCurrent),
            )
          else if (_videos.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyView(
                following: widget.mode == 'following',
                onRetry: _refreshCurrent,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              sliver: SliverGrid.builder(
                itemCount: _videos.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (context, index) {
                  final video = _videos[index];
                  return VideoCard(
                    video: video,
                    onTap: () => widget.onOpenVideo(video),
                    onOwnerTap: video.ownerMid > 0
                        ? () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SpacePage(
                                  service: widget.service,
                                  mid: video.ownerMid,
                                  initialUser: SpaceUser(
                                    mid: video.ownerMid,
                                    name: video.ownerName,
                                    face: video.ownerFace,
                                    sign: '',
                                    sex: '',
                                    level: 0,
                                  ),
                                ),
                              ),
                            );
                          }
                        : null,
                  );
                },
              ),
            ),
          SliverToBoxAdapter(
            child: _PaginationFooter(
              itemCount: _videos.length,
              loading: _loadingMore,
              hasMore: _hasMore,
              error: _paginationError,
              onRetry: _loadNextPage,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared widgets
// ---------------------------------------------------------------------------

class _FeedLoadingSkeleton extends StatelessWidget {
  const _FeedLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final strong = dark ? const Color(0xFF1A1F29) : const Color(0xFFE2E4E9);
    final soft = dark ? const Color(0xFF141821) : const Color(0xFFEEEFF2);
    return SliverPadding(
      key: const Key('feed-loading-skeleton'),
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 16,
          crossAxisSpacing: 14,
          childAspectRatio: 0.95,
        ),
        delegate: SliverChildBuilderDelegate(
          (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: strong,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 12,
                decoration: BoxDecoration(
                  color: strong,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 8),
              FractionallySizedBox(
                widthFactor: 0.62,
                child: Container(
                  height: 9,
                  decoration: BoxDecoration(
                    color: soft,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ],
          ),
          childCount: 6,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.user,
    required this.onLogin,
    required this.onAvatarTap,
  });

  final BiliUser? user;
  final VoidCallback onLogin;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    final currentUser = user;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (currentUser == null) {
      return OutlinedButton.icon(
        key: const Key('login-button'),
        onPressed: onLogin,
        icon: const Icon(Icons.account_circle_outlined, size: 16),
        label: const Text('登录', style: TextStyle(fontSize: 13)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          minimumSize: Size.zero,
        ),
      );
    }

    return GestureDetector(
      key: const Key('user-avatar'),
      onTap: onAvatarTap,
      child: CircleAvatar(
        radius: 16,
        backgroundColor: isDark
            ? const Color(0xFF252B38)
            : const Color(0xFFE5E5EA),
        foregroundImage: currentUser.avatarUrl.isEmpty
            ? null
            : CachedNetworkImageProvider(currentUser.avatarUrl),
        child: currentUser.avatarUrl.isEmpty
            ? const Icon(Icons.person_rounded, size: 18)
            : null,
      ),
    );
  }
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.itemCount,
    required this.loading,
    required this.hasMore,
    required this.error,
    required this.onRetry,
  });

  final int itemCount;
  final bool loading;
  final bool hasMore;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 10),
            Text(
              '正在加载更多 · 已加载 $itemCount 个',
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF929CAC)
                    : const Color(0xFF8E8E93),
                fontSize: 11,
              ),
            ),
          ],
        ),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
        child: Center(
          child: TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('加载失败，点此重试'),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
      child: Center(
        child: Text(
          '已加载 $itemCount 个 · ${hasMore ? '继续向下滑动' : '已经到底了'}',
          style: TextStyle(
            color: isDark ? const Color(0xFF697383) : const Color(0xFF8E8E93),
            fontSize: 11,
          ),
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.following, required this.onRetry});

  final bool following;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              following
                  ? Icons.people_outline_rounded
                  : Icons.video_library_outlined,
              size: 50,
              color: isDark ? const Color(0xFF697383) : const Color(0xFF8E8E93),
            ),
            const SizedBox(height: 14),
            Text(
              following ? '关注的 UP 主暂时没有新视频' : '没有找到视频',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFFA8B1BF)
                    : const Color(0xFF8E8E93),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('刷新')),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: isDark ? const Color(0xFF818B9C) : const Color(0xFF8E8E93),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFFA8B1BF)
                    : const Color(0xFF8E8E93),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

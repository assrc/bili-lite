import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'bili_api.dart';
import 'models.dart';
import 'video_card.dart';
import 'video_page.dart';

class SpacePage extends StatefulWidget {
  const SpacePage({
    super.key,
    required this.service,
    required this.mid,
    this.initialUser,
  });

  final BiliService service;
  final int mid;
  final SpaceUser? initialUser;

  @override
  State<SpacePage> createState() => _SpacePageState();
}

class _SpacePageState extends State<SpacePage> {
  final _scrollController = ScrollController();
  SpaceUser? _userInfo;
  RelationStat? _relationStat;
  List<VideoSummary> _videos = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 1;
  String? _error;
  String? _paginationError;

  @override
  void initState() {
    super.initState();
    _userInfo = widget.initialUser;
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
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

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final videos = await widget.service.spaceUserVideos(widget.mid);
      if (!mounted) return;

      setState(() {
        _videos = videos;
        _page = 1;
        _hasMore = _videos.length >= 30;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }

    // Profile details are independent from the submission list. A risk-control
    // failure on the video endpoint must not blank the whole user space.
    try {
      await Future<void>.delayed(const Duration(milliseconds: 750));
      if (!mounted) return;
      final userInfo = await widget.service.spaceUserInfo(widget.mid);
      if (mounted) setState(() => _userInfo = userInfo);
    } catch (_) {
      if (_userInfo == null && _videos.isNotEmpty && mounted) {
        setState(() {
          _userInfo = SpaceUser(
            mid: widget.mid,
            name: _videos.first.ownerName,
            face: _videos.first.ownerFace,
            sign: '',
            sex: '',
            level: 0,
          );
        });
      }
    }

    try {
      await Future<void>.delayed(const Duration(milliseconds: 750));
      if (!mounted) return;
      final stat = await widget.service.relationStat(widget.mid);
      if (mounted) setState(() => _relationStat = stat);
    } catch (_) {
      // Relation statistics are optional.
    }
  }

  Future<void> _loadNextPage() async {
    if (_loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _paginationError = null;
    });
    try {
      final nextPage = _page + 1;
      final newVideos = await widget.service.spaceUserVideos(
        widget.mid,
        page: nextPage,
      );
      if (!mounted) return;
      setState(() {
        _page = nextPage;
        _videos = [..._videos, ...newVideos];
        _hasMore = newVideos.length >= 30;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _paginationError = error.toString();
        _loadingMore = false;
      });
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
      appBar: AppBar(
        title: Text(
          _userInfo?.name ?? '用户空间',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverToBoxAdapter(child: _buildUserHeader(isDark)),
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_videos.isEmpty && _error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _ErrorView(message: '投稿视频暂时无法加载', onRetry: _loadInitial),
            )
          else ...[
            if (_videos.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    '暂无视频',
                    style: TextStyle(fontSize: 14, color: Color(0xFF929CAC)),
                  ),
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
                      onTap: () => _openVideo(video),
                      onOwnerTap: null,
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
        ],
      ),
    );
  }

  Widget _buildUserHeader(bool isDark) {
    final user = _userInfo;
    if (user == null) return const SizedBox.shrink();
    final mutedColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF6B7280);
    final dividerColor = isDark
        ? const Color(0x1AFFFFFF)
        : const Color(0x1A000000);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '用户资料',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: isDark
                      ? const Color(0xFF252B38)
                      : const Color(0xFFE5E5EA),
                  foregroundImage: user.face.isEmpty
                      ? null
                      : CachedNetworkImageProvider(
                          user.face,
                          headers: const {
                            'Referer': 'https://space.bilibili.com/',
                          },
                        ),
                  child: user.face.isEmpty
                      ? const Icon(Icons.person_rounded, size: 40)
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF111827),
                              ),
                            ),
                          ),
                          if (user.level > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFFFB7299,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Lv${user.level}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFB7299),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (_relationStat != null) ...[
                            _StatBadge(
                              label: '粉丝',
                              count: formatCount(_relationStat!.follower),
                              isDark: isDark,
                            ),
                            const SizedBox(width: 16),
                            _StatBadge(
                              label: '关注',
                              count: formatCount(_relationStat!.following),
                              isDark: isDark,
                            ),
                          ],
                          if (user.sex.isNotEmpty) ...[
                            const SizedBox(width: 16),
                            Icon(
                              user.sex == '男'
                                  ? Icons.male_rounded
                                  : Icons.female_rounded,
                              size: 16,
                              color: mutedColor,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              user.sex,
                              style: TextStyle(fontSize: 12, color: mutedColor),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (user.sign.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  user.sign,
                  style: TextStyle(
                    fontSize: 13,
                    color: mutedColor,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Divider(color: dividerColor, height: 1),
          ],
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.label,
    required this.count,
    required this.isDark,
  });

  final String label;
  final String count;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final mutedColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF6B7280);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF111827),
          ),
        ),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 12, color: mutedColor)),
      ],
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
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: isDark ? const Color(0x55FFFFFF) : const Color(0x55000000),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF929CAC)
                    : const Color(0xFF6B7280),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('重试'),
            ),
          ],
        ),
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
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              error!,
              style: TextStyle(
                color: isDark
                    ? const Color(0xFF929CAC)
                    : const Color(0xFF6B7280),
                fontSize: 12,
              ),
            ),
            TextButton(
              onPressed: onRetry,
              child: const Text('重试', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      );
    }
    if (itemCount > 0 && !hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            '没有更多了',
            style: TextStyle(
              color: isDark ? const Color(0xFF697383) : const Color(0xFF8E8E93),
              fontSize: 12,
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: 24);
  }
}

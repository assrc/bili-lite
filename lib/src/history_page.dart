import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'bili_api.dart';
import 'models.dart';
import 'video_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.service});

  final BiliService service;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _scrollController = ScrollController();
  List<HistoryItem> _items = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _cursorMax = 0;
  int _cursorViewAt = 0;
  String? _error;
  String? _paginationError;

  @override
  void initState() {
    super.initState();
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
      final feed = await widget.service.history();
      if (!mounted) return;
      setState(() {
        _items = feed.items;
        _cursorMax = feed.max;
        _cursorViewAt = feed.viewAt;
        _hasMore = feed.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadNextPage() async {
    if (_loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _paginationError = null;
    });
    try {
      final feed = await widget.service.history(
        max: _cursorMax,
        viewAt: _cursorViewAt,
      );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...feed.items];
        _cursorMax = feed.max;
        _cursorViewAt = feed.viewAt;
        _hasMore = feed.hasMore;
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

  Future<void> _refresh() async {
    _cursorMax = 0;
    _cursorViewAt = 0;
    await _loadInitial();
  }

  void _openVideo(HistoryItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoPage(
          service: widget.service,
          summary: VideoSummary(
            bvid: item.bvid,
            title: item.title,
            coverUrl: item.coverUrl,
            ownerName: item.authorName,
            duration: item.duration,
            viewCount: 0,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);

    return Scaffold(
      appBar: AppBar(title: const Text('历史记录')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      size: 48,
                      color: Color(0xFF818B9C),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFA8B1BF)),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              ),
            )
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history_rounded, size: 50, color: mutedColor),
                    const SizedBox(height: 14),
                    Text(
                      '暂无观看记录',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: mutedColor),
                    ),
                    const SizedBox(height: 12),
                    TextButton(onPressed: _refresh, child: const Text('刷新')),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                itemCount: _items.length + 1,
                itemBuilder: (context, index) {
                  if (index == _items.length) {
                    return _PaginationFooter(
                      itemCount: _items.length,
                      loading: _loadingMore,
                      hasMore: _hasMore,
                      error: _paginationError,
                      onRetry: _loadNextPage,
                    );
                  }
                  return _HistoryCard(
                    item: _items[index],
                    onTap: () => _openVideo(_items[index]),
                  );
                },
              ),
            ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.item, required this.onTap});

  final HistoryItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    final onSurface = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final progress = item.duration > 0
        ? (item.progress / item.duration).clamp(0.0, 1.0)
        : 0.0;
    final progressText = item.duration > 0
        ? '已看${(progress * 100).round()}%'
        : '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cover image
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 120,
                height: 75,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: item.coverUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        color: isDark
                            ? const Color(0xFF171B25)
                            : const Color(0xFFE5E7EB),
                      ),
                    ),
                    // Duration badge
                    if (item.duration > 0)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            formatDuration(item.duration),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                    // Progress bar at bottom
                    if (progress > 0 && progress < 1)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 2,
                          backgroundColor: Colors.transparent,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFFB7299),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Info
            Expanded(
              child: SizedBox(
                height: 75,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Title
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: onSurface,
                        height: 1.3,
                      ),
                    ),
                    // Bottom row
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Author + badge
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 8,
                              backgroundColor: isDark
                                  ? const Color(0xFF252B38)
                                  : const Color(0xFFE5E5EA),
                              foregroundImage: item.authorFace.isEmpty
                                  ? null
                                  : CachedNetworkImageProvider(item.authorFace),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                item.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: mutedColor,
                                ),
                              ),
                            ),
                            if (item.badge != null &&
                                item.badge!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0x18FFFFFF)
                                      : const Color(0x0A000000),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  item.badge!,
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: mutedColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        // Time + progress
                        Row(
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              size: 11,
                              color: mutedColor,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              formatRelativeTime(item.viewAt),
                              style: TextStyle(fontSize: 11, color: mutedColor),
                            ),
                            if (progressText.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 3,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: mutedColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                progressText,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: const Color(0xFFFB7299),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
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

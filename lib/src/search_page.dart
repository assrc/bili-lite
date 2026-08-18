import 'package:flutter/material.dart';

import 'bili_api.dart';
import 'models.dart';
import 'video_card.dart';
import 'video_page.dart';

/// Full-screen search page navigated to from the home page.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.service});

  final BiliService service;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  List<VideoSummary> _results = const [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  String? _paginationError;
  int _page = 0;
  bool _hasSearched = false;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // Auto-focus after the first frame so the keyboard opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients ||
        _loading ||
        _loadingMore ||
        !_hasMore) {
      return;
    }
    if (_scrollController.position.extentAfter < 600) {
      _search();
    }
  }

  Future<void> _search({bool refresh = false}) async {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) return;
    if ((_loading || _loadingMore) && !refresh) return;
    _focusNode.unfocus();
    final nextPage = refresh ? 1 : _page + 1;
    if (refresh) _searchGeneration++;
    final generation = _searchGeneration;
    setState(() {
      _hasSearched = true;
      if (refresh) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
      _paginationError = null;
    });
    try {
      final incoming = await widget.service.search(keyword, page: nextPage);
      if (!mounted ||
          generation != _searchGeneration ||
          keyword != _searchController.text.trim()) {
        return;
      }
      setState(() {
        final previousLength = refresh ? 0 : _results.length;
        final merged = refresh ? incoming : _mergeVideos(_results, incoming);
        _page = nextPage;
        _results = merged;
        _hasMore = incoming.isNotEmpty && merged.length > previousLength;
      });
    } catch (error) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        if (refresh) {
          _error = error.toString();
        } else {
          _paginationError = error.toString();
        }
      });
    } finally {
      if (mounted && generation == _searchGeneration) {
        setState(() {
          if (refresh) {
            _loading = false;
          } else {
            _loadingMore = false;
          }
        });
      }
    }
  }

  List<VideoSummary> _mergeVideos(
    List<VideoSummary> current,
    List<VideoSummary> incoming,
  ) {
    final seen = current.map((video) => video.bvid).toSet();
    return [...current, ...incoming.where((video) => seen.add(video.bvid))];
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
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: TextField(
                        controller: _searchController,
                        focusNode: _focusNode,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(refresh: true),
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: '搜索视频、UP 主',
                          hintStyle: const TextStyle(fontSize: 14),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 0,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchGeneration++;
                                    _searchController.clear();
                                    setState(() {
                                      _results = const [];
                                      _hasSearched = false;
                                      _error = null;
                                      _paginationError = null;
                                      _loading = false;
                                      _loadingMore = false;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Results
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    final hintColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);

    if (!_hasSearched) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_rounded,
              size: 56,
              color: mutedColor.withAlpha(128),
            ),
            const SizedBox(height: 14),
            Text('输入关键词搜索视频', style: TextStyle(color: hintColor, fontSize: 14)),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _search(refresh: true),
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_loading && _results.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null && _results.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildError(_error!),
            )
          else if (_results.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _buildEmpty())
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
              sliver: SliverToBoxAdapter(
                child: Text(
                  '\u201c${_searchController.text.trim()}\u201d的结果',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              sliver: SliverGrid.builder(
                itemCount: _results.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (context, index) {
                  final video = _results[index];
                  return VideoCard(
                    video: video,
                    onTap: () => _openVideo(video),
                  );
                },
              ),
            ),
          ],
          SliverToBoxAdapter(
            child: _PaginationFooter(
              itemCount: _results.length,
              loading: _loadingMore,
              hasMore: _hasMore,
              error: _paginationError,
              onRetry: () => _search(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFF818B9C)
        : const Color(0xFF8E8E93);
    final textColor = isDark
        ? const Color(0xFFA8B1BF)
        : const Color(0xFF8E8E93);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: iconColor),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: textColor),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => _search(refresh: true),
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    final textColor = isDark
        ? const Color(0xFFA8B1BF)
        : const Color(0xFF8E8E93);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 48, color: mutedColor),
            const SizedBox(height: 14),
            Text('没有找到相关视频', style: TextStyle(color: textColor)),
            const SizedBox(height: 4),
            Text('试试其他关键词吧', style: TextStyle(color: mutedColor, fontSize: 13)),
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
    final mutedColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    final loadingColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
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
              style: TextStyle(color: loadingColor, fontSize: 11),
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
          style: TextStyle(color: mutedColor, fontSize: 11),
        ),
      ),
    );
  }
}

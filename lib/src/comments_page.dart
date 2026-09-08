import 'package:flutter/material.dart';

import 'bili_api.dart';
import 'comments_section.dart';
import 'models.dart';

typedef CommentRepliesPageLoader = Future<CommentReplyPage> Function(int page);

class CommentRepliesPage extends StatelessWidget {
  const CommentRepliesPage({
    super.key,
    required this.service,
    required this.aid,
    required this.root,
  });

  final BiliService service;
  final int aid;
  final VideoComment root;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: CommentRepliesPanel(
        root: root,
        loadPage: (page) => service.commentReplies(aid, root.id, page: page),
        onBack: () => Navigator.of(context).pop(),
      ),
    ),
  );
}

/// A reply thread that can live inside the video's comment tab, keeping the
/// player and tab bar visible while the user reads nested replies.
class CommentRepliesPanel extends StatefulWidget {
  const CommentRepliesPanel({
    super.key,
    required this.root,
    required this.loadPage,
    required this.onBack,
  });

  final VideoComment root;
  final CommentRepliesPageLoader loadPage;
  final VoidCallback onBack;

  @override
  State<CommentRepliesPanel> createState() => _CommentRepliesPanelState();
}

class _CommentRepliesPanelState extends State<CommentRepliesPanel> {
  final _scrollController = ScrollController();
  final List<VideoComment> _replies = [];
  int _page = 0;
  late int _total;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _total = widget.root.replyCount;
    _scrollController.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 600) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final requestedPage = _page + 1;
    try {
      final result = await widget.loadPage(requestedPage);
      if (!mounted) return;
      setState(() {
        final ids = _replies.map((reply) => reply.id).toSet();
        _replies.addAll(result.replies.where((reply) => ids.add(reply.id)));
        _page = result.page;
        _hasMore = result.hasMore;
        _total = result.total;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0x14FFFFFF)
        : const Color(0x14000000);
    return Column(
      key: const Key('comment-replies-panel'),
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                IconButton(
                  key: const Key('close-inline-replies'),
                  onPressed: widget.onBack,
                  tooltip: '返回评论',
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 2),
                Text(
                  '评论回复 ${formatCount(_total)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: dividerColor),
        Expanded(
          child: CustomScrollView(
            key: const Key('comment-replies-list'),
            controller: _scrollController,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CommentCard(comment: widget.root),
                      Divider(height: 28, color: dividerColor),
                      Text(
                        '全部回复 ${formatCount(_total)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverList.separated(
                  itemCount: _replies.length,
                  itemBuilder: (context, index) =>
                      CommentCard(comment: _replies[index]),
                  separatorBuilder: (context, index) =>
                      Divider(height: 1, color: dividerColor),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                sliver: SliverToBoxAdapter(
                  child: _CommentsFooter(
                    loading: _loading,
                    error: _error,
                    hasMore: _hasMore,
                    onRetry: _loadMore,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CommentsFooter extends StatelessWidget {
  const _CommentsFooter({
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final bool hasMore;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('加载失败，点击重试'),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Center(
        child: Text(
          hasMore ? '上滑加载更多' : '已显示全部',
          style: const TextStyle(color: Color(0xFF697383), fontSize: 12),
        ),
      ),
    );
  }
}

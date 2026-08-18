import 'package:flutter/material.dart';

import 'bili_api.dart';
import 'comments_section.dart';
import 'models.dart';

class CommentRepliesPage extends StatefulWidget {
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
  State<CommentRepliesPage> createState() => _CommentRepliesPageState();
}

class _CommentRepliesPageState extends State<CommentRepliesPage> {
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
      final result = await widget.service.commentReplies(
        widget.aid,
        widget.root.id,
        page: requestedPage,
      );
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
    return Scaffold(
      appBar: AppBar(title: Text('评论回复 ${formatCount(_total)}')),
      body: CustomScrollView(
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

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'models.dart';

/// Theme-aware color palette for comment components.
class _C {
  const _C._();

  static Color dim(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF818B9C)
      : const Color(0xFF8E8E93);

  static Color muted(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF697383)
      : const Color(0xFF9999A0);

  static Color accent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF71BDEB)
      : const Color(0xFF007AFF);

  static Color divider(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0x14FFFFFF)
      : const Color(0x14000000);

  static Color skeletonBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF202631)
      : const Color(0xFFE5E5EA);

  static Color skeletonBg2(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF1B212B)
      : const Color(0xFFF2F2F7);

  static Color avatarBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF242A35)
      : const Color(0xFFE5E5EA);

  static Color replyBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF151923)
      : const Color(0xFFF2F2F7);

  static Color previewText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFB7BFCA)
      : const Color(0xFF6E6E73);
}

class CommentsSection extends StatelessWidget {
  const CommentsSection({
    super.key,
    required this.comments,
    required this.total,
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.onLoadMore,
    required this.onOpenReplies,
  });

  final List<VideoComment> comments;
  final int total;
  final bool loading;
  final String? error;
  final bool hasMore;
  final VoidCallback onLoadMore;
  final ValueChanged<VideoComment> onOpenReplies;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('comments-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '评论',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            Text(
              total > 0 ? formatCount(total) : '',
              style: TextStyle(color: _C.dim(context), fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (loading && comments.isEmpty)
          const _CommentSkeleton()
        else if (error != null && comments.isEmpty)
          _CommentError(message: error!, onRetry: onLoadMore)
        else if (comments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 26),
            child: Center(
              child: Text('还没有评论', style: TextStyle(color: _C.dim(context))),
            ),
          )
        else
          for (var index = 0; index < comments.length; index++) ...[
            CommentCard(
              comment: comments[index],
              onOpenReplies: comments[index].replyCount > 0
                  ? () => onOpenReplies(comments[index])
                  : null,
            ),
            if (index != comments.length - 1)
              Divider(height: 1, color: _C.divider(context)),
          ],
        if (comments.isNotEmpty)
          _CommentsFooter(
            loading: loading,
            error: error,
            hasMore: hasMore,
            onRetry: onLoadMore,
          ),
      ],
    );
  }
}

class _CommentSkeleton extends StatelessWidget {
  const _CommentSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: '评论加载中',
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 19, backgroundColor: _C.skeletonBg(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 88,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _C.skeletonBg(context),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 14),
                for (final width in [double.infinity, 220.0]) ...[
                  Container(
                    width: width,
                    height: 11,
                    decoration: BoxDecoration(
                      color: _C.skeletonBg2(context),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(height: 9),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class CommentCard extends StatelessWidget {
  const CommentCard({super.key, required this.comment, this.onOpenReplies});

  final VideoComment comment;
  final VoidCallback? onOpenReplies;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: _C.avatarBg(context),
                foregroundImage: comment.avatarUrl.isEmpty
                    ? null
                    : CachedNetworkImageProvider(
                        comment.avatarUrl,
                        headers: const {'Referer': 'https://www.bilibili.com/'},
                      ),
                child: comment.avatarUrl.isEmpty
                    ? const Icon(Icons.person_rounded, size: 19)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            comment.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _C.muted(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _LevelBadge(level: comment.level),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      comment.message,
                      style: const TextStyle(fontSize: 14, height: 1.55),
                    ),
                    if (comment.previewReplies.isNotEmpty &&
                        onOpenReplies != null) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: _C.replyBg(context),
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('open-replies-${comment.id}'),
                          onTap: onOpenReplies,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final reply in comment.previewReplies)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(text: reply.userName),
                                          WidgetSpan(
                                            child: _LevelBadge(
                                              level: reply.level,
                                              size: 11,
                                            ),
                                            alignment:
                                                PlaceholderAlignment.middle,
                                          ),
                                          const TextSpan(text: '：'),
                                          TextSpan(text: reply.message),
                                        ],
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: _C.previewText(context),
                                        fontSize: 12,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                if (comment.replyCount >
                                    comment.previewReplies.length)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '查看全部 ${comment.replyCount} 条回复',
                                        style: TextStyle(
                                          color: _C.accent(context),
                                          fontSize: 11,
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: _C.accent(context),
                                        size: 16,
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (comment.previewReplies.isEmpty &&
                        comment.replyCount > 0 &&
                        onOpenReplies != null) ...[
                      const SizedBox(height: 4),
                      TextButton.icon(
                        key: Key('open-replies-${comment.id}'),
                        onPressed: onOpenReplies,
                        icon: const Icon(Icons.chat_bubble_outline, size: 15),
                        label: Text('查看全部 ${comment.replyCount} 条回复'),
                      ),
                    ],
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Text(
                          formatRelativeTime(comment.createdAt),
                          style: TextStyle(
                            color: _C.muted(context),
                            fontSize: 10,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.thumb_up_alt_outlined,
                          size: 14,
                          color: _C.muted(context),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          formatCount(comment.likeCount),
                          style: TextStyle(
                            color: _C.muted(context),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CommentError extends StatelessWidget {
  const _CommentError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Column(
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: _C.muted(context), fontSize: 12),
            ),
            TextButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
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
          style: TextStyle(color: _C.muted(context), fontSize: 12),
        ),
      ),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.level, this.size = 12});

  final int level;
  final double size;

  static const _levelColors = [
    Color(0xFF9E9E9E), // 0
    Color(0xFFBDBDBD), // 1
    Color(0xFF85C43B), // 2
    Color(0xFF2C9FFF), // 3
    Color(0xFFFF8A2C), // 4
    Color(0xFFFF5C5C), // 5
    Color(0xFFFFC828), // 6
  ];

  Color get _color =>
      level < _levelColors.length ? _levelColors[level] : _levelColors[0];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.33, vertical: 1),
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        'Lv$level',
        style: TextStyle(
          color: Colors.white,
          fontSize: size,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }
}

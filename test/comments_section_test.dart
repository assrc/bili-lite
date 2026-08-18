import 'package:bili_lite/src/comments_section.dart';
import 'package:bili_lite/src/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _comment = VideoComment(
  id: 10,
  userName: '主评论',
  avatarUrl: '',
  level: 5,
  message: '正文',
  likeCount: 1,
  createdAt: 1,
  replyCount: 3,
  previewReplies: [
    CommentReplyPreview(userName: '回复用户', level: 4, message: '回复正文'),
  ],
);

void main() {
  testWidgets('reply preview opens the dedicated reply flow', (tester) async {
    var openCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CommentsSection(
              comments: const [_comment],
              total: 1,
              loading: false,
              error: null,
              hasMore: false,
              onLoadMore: () {},
              onOpenReplies: (_) => openCount++,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-replies-10')));
    expect(openCount, 1);
  });

  testWidgets('root comment does not duplicate reply previews', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CommentCard(comment: _comment)),
      ),
    );

    expect(find.text('回复用户'), findsNothing);
    expect(find.byKey(const Key('open-replies-10')), findsNothing);
  });
}

import 'package:bili_lite/src/models.dart';
import 'package:bili_lite/src/video_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('video details show date, category and a tappable owner', (
    tester,
  ) async {
    var ownerTaps = 0;
    const detail = VideoDetail(
      aid: 1,
      bvid: 'BV1e8Mk6wEWZ',
      title: '详情测试',
      coverUrl: '',
      ownerName: '测试 UP',
      ownerMid: 42,
      ownerFace: '',
      publishTime: 1704067200,
      categoryName: '科技',
      description: '简介',
      viewCount: 100,
      danmakuCount: 20,
      favoriteCount: 30,
      likeCount: 40,
      coinCount: 50,
      shareCount: 60,
      replyCount: 70,
      parts: [],
    );
    const summary = VideoSummary(
      bvid: 'BV1e8Mk6wEWZ',
      title: '详情测试',
      coverUrl: '',
      ownerName: '测试 UP',
      duration: 120,
      viewCount: 100,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VideoInfoTab(
            detail: detail,
            summary: summary,
            qualityLabel: '720P',
            onQualityTap: () {},
            related: const [],
            selectedPart: 0,
            onPartSelected: (_) {},
            onRelatedTap: (_) {},
            onOwnerTap: () => ownerTaps++,
          ),
        ),
      ),
    );

    expect(find.text('2024-01-01'), findsOneWidget);
    expect(find.text('科技'), findsOneWidget);
    expect(find.text('BV1e8Mk6wEWZ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('video-owner-link')));
    expect(ownerTaps, 1);
  });
}

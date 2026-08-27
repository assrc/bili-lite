import 'package:bili_lite/src/bili_api.dart';
import 'package:bili_lite/src/models.dart';
import 'package:bili_lite/src/space_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SpaceService implements BiliService {
  @override
  Future<List<VideoSummary>> spaceUserVideos(int mid, {int page = 1}) {
    throw const BiliApiException('搜索请求失败（HTTP 412）', code: 412);
  }

  @override
  Future<SpaceUser> spaceUserInfo(int mid) async => SpaceUser(
    mid: mid,
    name: '测试空间',
    face: '',
    sign: '个人签名',
    sex: '',
    level: 6,
  );

  @override
  Future<RelationStat> relationStat(int mid) async =>
      const RelationStat(follower: 12, following: 3);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('space keeps the user profile visible when videos are blocked', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SpacePage(service: _SpaceService(), mid: 42)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('测试空间'), findsWidgets);
    expect(find.bySemanticsLabel('用户资料'), findsOneWidget);
    expect(find.text('投稿视频暂时无法加载'), findsOneWidget);
  });
}

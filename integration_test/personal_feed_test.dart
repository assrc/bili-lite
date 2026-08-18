import 'package:bili_lite/main.dart';
import 'package:bili_lite/src/bili_api.dart';
import 'package:bili_lite/src/models.dart';
import 'package:bili_lite/src/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _LoggedInService implements BiliService {
  final followingOffsets = <String>[];

  @override
  Future<CommentPage> comments(int aid, {int next = 0}) =>
      throw UnimplementedError();

  @override
  Future<CommentReplyPage> commentReplies(
    int aid,
    int rootId, {
    int page = 1,
  }) => throw UnimplementedError();

  @override
  Future<List<DanmakuItem>> danmaku(int cid, {int durationSeconds = 0}) =>
      throw UnimplementedError();

  @override
  Future<HistoryFeed> history({int max = 0, int viewAt = 0, int ps = 20}) =>
      throw UnimplementedError();

  @override
  Future<RelationStat> relationStat(int mid) => throw UnimplementedError();

  @override
  Future<SpaceUser> spaceUserInfo(int mid) => throw UnimplementedError();

  @override
  Future<List<VideoSummary>> spaceUserVideos(int mid, {int page = 1}) =>
      throw UnimplementedError();

  List<VideoSummary> _page(int page) => List.generate(
    20,
    (index) => VideoSummary(
      bvid: 'BV${(page * 100 + index).toString().padLeft(10, '0')}',
      title: '关注第$page页视频$index',
      coverUrl: '',
      ownerName: '已关注 UP',
      duration: 90,
      viewCount: 12345,
    ),
  );

  @override
  Future<BiliUser?> restoreSession() async =>
      const BiliUser(id: 42, name: '测试用户', avatarUrl: '');

  @override
  Future<FeedPage> following({String offset = ''}) async {
    followingOffsets.add(offset);
    if (offset.isEmpty) {
      return FeedPage(videos: _page(1), offset: 'page-2', hasMore: true);
    }
    return FeedPage(videos: _page(2), offset: '', hasMore: false);
  }

  @override
  Future<List<VideoSummary>> popular({int page = 1}) async => _page(page);

  @override
  Future<List<VideoSummary>> recommend({
    int page = 1,
    bool hideAds = true,
  }) async => _page(page);

  @override
  Future<List<VideoSummary>> search(String keyword, {int page = 1}) async =>
      _page(page);

  @override
  Future<LoginQr> createLoginQr() => throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<LoginPollResult> pollLogin(String key) => throw UnimplementedError();

  @override
  Future<BiliUser> loginWithCookie(String sessdata, String biliJct) =>
      throw UnimplementedError();

  @override
  Future<VideoDetail> detail(String bvid) => throw UnimplementedError();

  @override
  Future<PlaySource> play(
    String bvid,
    int cid, {
    int quality = 64,
    VideoCodecPreference codec = VideoCodecPreference.auto,
  }) => throw UnimplementedError();

  @override
  Future<List<VideoSummary>> related(String bvid) => throw UnimplementedError();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('logged-in home defaults to following and paginates', (
    tester,
  ) async {
    final service = _LoggedInService();
    await tester.pumpWidget(
      SettingsProvider(child: BiliLiteApp(service: service)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('user-avatar')), findsOneWidget);
    expect(find.byKey(const Key('login-button')), findsNothing);
    expect(find.text('我的关注'), findsWidgets);
    expect(find.text('关注第1页视频0'), findsOneWidget);
    expect(service.followingOffsets, equals(['']));

    await tester.fling(
      find.byKey(const Key('following-feed-scroll')),
      const Offset(0, -6000),
      6000,
    );
    await tester.pumpAndSettle();

    expect(service.followingOffsets, contains('page-2'));
    expect(find.textContaining('已加载 40 个'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:bili_lite/main.dart';
import 'package:bili_lite/src/bili_api.dart';
import 'package:bili_lite/src/models.dart';
import 'package:bili_lite/src/search_page.dart';
import 'package:bili_lite/src/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeService implements BiliService {
  _FakeService({this.sponsoredFirstPage = false});

  final bool sponsoredFirstPage;
  static const video = VideoSummary(
    bvid: 'BV1e8Mk6wEWZ',
    title: '轻量测试视频',
    coverUrl: '',
    ownerName: '测试 UP',
    duration: 125,
    viewCount: 12000,
  );

  int popularCalls = 0;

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
  Future<LoginQr> createLoginQr() => throw UnimplementedError();

  @override
  Future<FeedPage> following({String offset = ''}) async =>
      const FeedPage(videos: [video], offset: '', hasMore: false);

  @override
  Future<void> logout() async {}

  @override
  Future<LoginPollResult> pollLogin(String key) => throw UnimplementedError();

  @override
  Future<BiliUser> loginWithCookie(String sessdata, String biliJct) =>
      throw UnimplementedError();

  @override
  Future<BiliUser?> restoreSession() async => null;

  @override
  Future<List<VideoSummary>> popular({int page = 1}) async {
    popularCalls++;
    return List.generate(
      20,
      (index) => VideoSummary(
        bvid: 'BV${(page * 100 + index).toString().padLeft(10, '0')}',
        title: sponsoredFirstPage && page == 1
            ? '618 优惠视频$index'
            : '第$page页视频$index',
        coverUrl: '',
        ownerName: '测试 UP',
        duration: 125,
        viewCount: 12000,
      ),
    );
  }

  @override
  Future<List<VideoSummary>> recommend({
    int page = 1,
    bool hideAds = true,
  }) async => const [video];

  @override
  Future<List<VideoSummary>> search(String keyword, {int page = 1}) async =>
      const [video];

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
}

class _RaceSearchService extends _FakeService {
  final requests = <String, Completer<List<VideoSummary>>>{};

  @override
  Future<List<VideoSummary>> search(String keyword, {int page = 1}) {
    return (requests[keyword] ??= Completer<List<VideoSummary>>()).future;
  }
}

class _SlowHomeService extends _FakeService {
  final popularResult = Completer<List<VideoSummary>>();

  @override
  Future<List<VideoSummary>> popular({int page = 1}) => popularResult.future;
}

void main() {
  testWidgets('shows feed structure immediately while the first page loads', (
    tester,
  ) async {
    final service = _SlowHomeService();
    await tester.pumpWidget(
      SettingsProvider(child: BiliLiteApp(service: service)),
    );
    await tester.pump();

    expect(find.byKey(const Key('feed-loading-skeleton')), findsOneWidget);
  });

  testWidgets('loads popular videos and supports search', (tester) async {
    final service = _FakeService();
    await tester.pumpWidget(
      SettingsProvider(child: BiliLiteApp(service: service)),
    );
    await tester.pumpAndSettle();

    expect(find.text('正在热门'), findsOneWidget);
    expect(find.byKey(const Key('login-button')), findsOneWidget);
    expect(find.text('第1页视频0'), findsOneWidget);

    // Tap the search tap target to navigate to the dedicated search page.
    await tester.tap(find.text('搜索视频、UP 主'));
    await tester.pumpAndSettle();

    // On the search page, enter a keyword and submit.
    await tester.enterText(find.byType(TextField), '科技');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('\u201c科技\u201d的结果'), findsOneWidget);
  });

  testWidgets('loads the next popular page near the bottom', (tester) async {
    final service = _FakeService();
    await tester.pumpWidget(
      SettingsProvider(child: BiliLiteApp(service: service)),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const Key('popular-feed-scroll')),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();

    expect(service.popularCalls, greaterThanOrEqualTo(2));
    expect(find.text('第2页视频0'), findsWidgets);
  });

  testWidgets('filtered first page continues loading later pages', (
    tester,
  ) async {
    final service = _FakeService(sponsoredFirstPage: true);
    final settings = AppSettings()..titleFilterEnabled = true;
    await tester.pumpWidget(
      SettingsProvider(
        settings: settings,
        child: BiliLiteApp(service: service),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(service.popularCalls, greaterThanOrEqualTo(2));
    expect(find.text('第2页视频0'), findsOneWidget);
  });

  testWidgets('changing content filters refreshes the current feed', (
    tester,
  ) async {
    final service = _FakeService(sponsoredFirstPage: true);
    final settings = AppSettings();
    await tester.pumpWidget(
      SettingsProvider(
        settings: settings,
        child: BiliLiteApp(service: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('618 优惠视频0'), findsOneWidget);
    final callsBeforeChange = service.popularCalls;

    settings.titleFilterEnabled = true;
    await tester.pumpAndSettle();

    expect(service.popularCalls, greaterThan(callsBeforeChange));
    expect(find.text('618 优惠视频0'), findsNothing);
  });

  testWidgets('an older search response cannot overwrite a newer query', (
    tester,
  ) async {
    final service = _RaceSearchService();
    await tester.pumpWidget(MaterialApp(home: SearchPage(service: service)));
    await tester.pump();

    await tester.enterText(find.byType(TextField), '旧关键词');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.enterText(find.byType(TextField), '新关键词');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    service.requests['新关键词']!.complete(const [
      VideoSummary(
        bvid: 'BV1234567890',
        title: '新结果',
        coverUrl: '',
        ownerName: '新 UP',
        duration: 10,
        viewCount: 1,
      ),
    ]);
    await tester.pumpAndSettle();
    service.requests['旧关键词']!.complete(const [
      VideoSummary(
        bvid: 'BV0987654321',
        title: '旧结果',
        coverUrl: '',
        ownerName: '旧 UP',
        duration: 10,
        viewCount: 1,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('新结果'), findsOneWidget);
    expect(find.text('旧结果'), findsNothing);
  });
}

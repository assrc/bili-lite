import 'dart:convert';

import 'package:bili_lite/src/auth_utils.dart';
import 'package:bili_lite/src/danmaku_proto.dart';
import 'package:bili_lite/src/models.dart';
import 'package:test/test.dart';

void main() {
  test('parses popular video data', () {
    final video = VideoSummary.fromJson({
      'bvid': 'BV1e8Mk6wEWZ',
      'title': '测试视频',
      'pic': '//i0.hdslb.com/test.jpg',
      'duration': 125,
      'owner': {'name': '测试 UP'},
      'stat': {'view': 120000},
    });

    expect(video.bvid, 'BV1e8Mk6wEWZ');
    expect(video.coverUrl, 'https://i0.hdslb.com/test.jpg');
    expect(video.ownerName, '测试 UP');
    expect(video.viewCount, 120000);
    expect(formatDuration(video.duration), '2:05');
  });

  test('parses useful video detail metadata and owner identity', () {
    final detail = VideoDetail.fromJson({
      'aid': 123,
      'bvid': 'BV1e8Mk6wEWZ',
      'title': '详情测试',
      'pic': '//i0.hdslb.com/detail.jpg',
      'pubdate': 1704067200,
      'tname': '科技',
      'owner': {
        'mid': 42,
        'name': '测试 UP',
        'face': '//i0.hdslb.com/avatar.jpg',
      },
      'stat': {
        'view': 100,
        'danmaku': 20,
        'favorite': 30,
        'like': 40,
        'coin': 50,
        'share': 60,
        'reply': 70,
      },
      'pages': const [],
    });

    expect(detail.ownerMid, 42);
    expect(detail.ownerFace, 'https://i0.hdslb.com/avatar.jpg');
    expect(detail.publishTime, 1704067200);
    expect(detail.categoryName, '科技');
    expect(detail.likeCount, 40);
    expect(detail.coinCount, 50);
    expect(detail.shareCount, 60);
    expect(detail.replyCount, 70);
  });

  test('parses search duration and strips title tags', () {
    final video = VideoSummary.fromJson({
      'bvid': 'BV1e8Mk6wEWZ',
      'title': '<em class="keyword">科技</em>视频',
      'pic': 'http://i0.hdslb.com/test.jpg',
      'duration': '1:02:03',
      'author': '作者',
      'play': 999,
    });

    expect(video.title, '科技视频');
    expect(video.duration, 3723);
    expect(video.coverUrl, 'https://i0.hdslb.com/test.jpg');
  });

  test('formats large counters', () {
    expect(formatCount(1234), '1234');
    expect(formatCount(12345), '1.2万');
    expect(formatCount(123456789), '1.2亿');
  });

  test('parses readable dynamic counters', () {
    expect(parseReadableCount('12.3万'), 123000);
    expect(parseReadableCount('1.2亿'), 120000000);
    expect(parseReadableCount('1,234'), 1234);
  });

  test('parses videos from a following dynamic feed', () {
    final page = FeedPage.fromDynamicData({
      'offset': 'next-cursor',
      'has_more': true,
      'items': [
        {
          'modules': {
            'module_author': {'name': '关注的 UP'},
            'module_dynamic': {
              'major': {
                'archive': {
                  'bvid': 'BV1e8Mk6wEWZ',
                  'title': '关注流视频',
                  'cover': '//i0.hdslb.com/dynamic.jpg',
                  'duration_text': '03:21',
                  'stat': {'play': '12.3万'},
                },
              },
            },
          },
        },
        {
          'modules': {
            'module_author': {'name': '图文作者'},
            'module_dynamic': {'major': null},
          },
        },
      ],
    });

    expect(page.videos, hasLength(1));
    expect(page.videos.single.title, '关注流视频');
    expect(page.videos.single.ownerName, '关注的 UP');
    expect(page.videos.single.duration, 201);
    expect(page.videos.single.viewCount, 123000);
    expect(page.offset, 'next-cursor');
    expect(page.hasMore, isTrue);
  });

  test('extracts login cookies from headers and redirect URL', () {
    final cookies = extractLoginCookies(
      'SESSDATA=session%2Cvalue; Path=/; Expires=Wed, 01 Jan 2030 00:00:00 GMT; HttpOnly, '
          'bili_jct=csrf-token; Path=/, ignored=value; Path=/',
      'https://www.bilibili.com/?DedeUserID=12345&sid=session-id',
    );

    expect(cookies['SESSDATA'], 'session%2Cvalue');
    expect(cookies['bili_jct'], 'csrf-token');
    expect(cookies['DedeUserID'], '12345');
    expect(cookies['sid'], 'session-id');
    expect(cookies.containsKey('ignored'), isFalse);
  });

  test(
    'parses comment cursor, nested replies and deduplicates pinned comments',
    () {
      final rawComment = {
        'rpid': 123,
        'member': {'uname': '评论用户', 'avatar': '//i0.hdslb.com/avatar.jpg'},
        'content': {'message': '主评论'},
        'like': 88,
        'ctime': 1700000000,
        'count': 3,
        'replies': [
          {
            'member': {'uname': '回复用户'},
            'content': {'message': '回复内容'},
          },
        ],
      };
      final page = CommentPage.fromJson({
        'cursor': {'next': 2, 'is_end': false, 'all_count': 321},
        'top_replies': [rawComment],
        'replies': [rawComment],
      });

      expect(page.comments, hasLength(1));
      expect(page.comments.single.userName, '评论用户');
      expect(page.comments.single.previewReplies.single.message, '回复内容');
      expect(page.next, 2);
      expect(page.hasMore, isTrue);
      expect(page.total, 321);
    },
  );

  test('parses full comment reply pagination', () {
    final page = CommentReplyPage.fromJson({
      'page': {'num': 2, 'size': 20, 'count': 45},
      'replies': [
        {
          'rpid': 456,
          'member': {'uname': '楼中楼用户'},
          'content': {'message': '完整回复'},
          'like': 3,
          'ctime': 1700000000,
          'count': 0,
        },
      ],
    });

    expect(page.replies, hasLength(1));
    expect(page.replies.single.userName, '楼中楼用户');
    expect(page.page, 2);
    expect(page.total, 45);
    expect(page.hasMore, isTrue);
  });

  test('parses danmaku timing, mode, size and color', () {
    final scrolling = DanmakuItem.fromXml(
      '12.345,1,25,16711680,1700000000,0,hash,dm-id,10',
      '红色滚动弹幕',
    );
    final top = DanmakuItem.fromXml(
      '3.2,5,36,16777215,1700000000,0,hash,top-id,10',
      '顶部弹幕',
    );

    expect(scrolling.timeMs, 12345);
    expect(scrolling.type, DanmakuType.scrolling);
    expect(scrolling.colorValue, 0xFF0000);
    expect(top.type, DanmakuType.top);
    expect(top.fontSize, 36);
  });

  test('parses segmented protobuf danmaku', () {
    final element = <int>[
      ..._protoVarintField(1, 9876),
      ..._protoVarintField(2, 12345),
      ..._protoVarintField(3, 5),
      ..._protoVarintField(4, 30),
      ..._protoVarintField(5, 0x00FF00),
      ..._protoBytesField(7, utf8.encode('分段弹幕')),
      ..._protoBytesField(12, utf8.encode('dm-9876')),
    ];
    final segment = _protoBytesField(1, element);

    final items = parseDanmakuSegment(segment);

    expect(items, hasLength(1));
    expect(items.single.id, 'dm-9876');
    expect(items.single.timeMs, 12345);
    expect(items.single.type, DanmakuType.top);
    expect(items.single.fontSize, 30);
    expect(items.single.colorValue, 0x00FF00);
    expect(items.single.text, '分段弹幕');
  });

  test('formats relative comment time', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1700003600 * 1000);
    expect(formatRelativeTime(1700000000, now: now), '1小时前');
  });

  test('labels common video qualities', () {
    expect(videoQualityLabel(80), '1080P');
    expect(videoQualityLabel(64), '720P');
    expect(videoQualityLabel(999), 'Q999');
  });

  test('labels selectable video codecs', () {
    expect(videoCodecLabel(VideoCodecPreference.auto), '自动');
    expect(videoCodecLabel(VideoCodecPreference.avc), 'H.264');
    expect(videoCodecLabel(VideoCodecPreference.hevc), 'H.265 / HEVC');
    expect(videoCodecLabel(VideoCodecPreference.av1), 'AV1');
  });

  test('keeps domestic playback backup lines in priority order', () {
    const source = PlaySource(
      url: 'https://primary.bilivideo.com/video.m4s',
      backupUrls: ['https://backup.bilivideo.com/video.m4s'],
      audioUrl: 'https://primary.bilivideo.com/audio.m4s',
      audioBackupUrls: ['https://backup.bilivideo.com/audio.m4s'],
      quality: 80,
      size: 100,
      codec: VideoCodecPreference.avc,
    );
    expect(source.videoUrls, hasLength(2));
    expect(source.videoUrls.first, contains('primary.bilivideo.com'));
    expect(source.audioUrls, hasLength(2));
  });
}

List<int> _protoVarintField(int field, int value) => [
  ..._protoVarint(field << 3),
  ..._protoVarint(value),
];

List<int> _protoBytesField(int field, List<int> value) => [
  ..._protoVarint((field << 3) | 2),
  ..._protoVarint(value.length),
  ...value,
];

List<int> _protoVarint(int value) {
  final bytes = <int>[];
  var remaining = value;
  do {
    var byte = remaining & 0x7F;
    remaining >>= 7;
    if (remaining != 0) byte |= 0x80;
    bytes.add(byte);
  } while (remaining != 0);
  return bytes;
}

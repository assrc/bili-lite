import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'auth_utils.dart';
import 'danmaku_proto.dart';
import 'models.dart';
import 'session_store.dart';

abstract class BiliService {
  Future<BiliUser?> restoreSession();
  Future<LoginQr> createLoginQr();
  Future<LoginPollResult> pollLogin(String key);
  Future<BiliUser> loginWithCookie(String sessdata, String biliJct);
  Future<void> logout();
  Future<FeedPage> following({String offset = ''});
  Future<List<VideoSummary>> popular({int page = 1});
  Future<List<VideoSummary>> search(String keyword, {int page = 1});
  Future<List<VideoSummary>> recommend({int page = 1, bool hideAds = true});
  Future<VideoDetail> detail(String bvid);
  Future<List<VideoSummary>> related(String bvid);
  Future<PlaySource> play(
    String bvid,
    int cid, {
    int quality = 64,
    VideoCodecPreference codec = VideoCodecPreference.auto,
  });
  Future<CommentPage> comments(int aid, {int next = 0});
  Future<CommentReplyPage> commentReplies(int aid, int rootId, {int page = 1});
  Future<List<DanmakuItem>> danmaku(int cid, {int durationSeconds = 0});
  Future<HistoryFeed> history({int max = 0, int viewAt = 0, int ps = 20});
  Future<RelationStat> relationStat(int mid);
  Future<SpaceUser> spaceUserInfo(int mid);
  Future<List<VideoSummary>> spaceUserVideos(int mid, {int page = 1});
}

class BiliApiException implements Exception {
  const BiliApiException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}

class BiliApi implements BiliService {
  BiliApi({http.Client? client, SessionStore? sessionStore})
    : _client = client ?? http.Client(),
      _sessionStore = sessionStore ?? SecureSessionStore();

  static const _base = 'https://api.bilibili.com';
  static const _passportBase = 'https://passport.bilibili.com';
  static const _headers = <String, String>{
    'Accept': 'application/json, text/plain, */*',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Referer': 'https://www.bilibili.com/',
  };

  static const _mixinKeyPositions = <int>[
    46,
    47,
    18,
    2,
    53,
    8,
    23,
    32,
    15,
    50,
    10,
    31,
    58,
    3,
    45,
    35,
    27,
    43,
    5,
    49,
    33,
    9,
    42,
    19,
    29,
    28,
    14,
    39,
    12,
    38,
    41,
    13,
    37,
    48,
    7,
    16,
    24,
    55,
    40,
    61,
    26,
    17,
    0,
    1,
    60,
    51,
    30,
    4,
    22,
    25,
    54,
    21,
    56,
    59,
    6,
    63,
    57,
    62,
    11,
    36,
    20,
    34,
    44,
    52,
  ];

  static final _wbiCleanPattern = RegExp(r"[!'()*]");

  final http.Client _client;
  final SessionStore _sessionStore;
  static final _detailCacheTtl = const Duration(minutes: 3);

  final Map<String, ({DateTime createdAt, Future<VideoDetail> future})>
  _detailRequests = {};

  void _pruneExpiredDetailRequests() {
    final cutoff = DateTime.now().subtract(_detailCacheTtl);
    _detailRequests.removeWhere((_, entry) => entry.createdAt.isBefore(cutoff));
  }

  String? _mixinKey;
  String _cookieHeader = '';

  Map<String, String> _requestHeaders({String? referer}) => {
    ..._headers,
    'Referer': referer ?? _headers['Referer']!,
    if (_cookieHeader.isNotEmpty) 'Cookie': _cookieHeader,
  };

  Future<Object?> _getRawData(
    String path, {
    Map<String, String> query = const {},
    String? referer,
  }) async {
    final uri = Uri.parse('$_base$path').replace(queryParameters: query);
    final response = await _client
        .get(uri, headers: _requestHeaders(referer: referer))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BiliApiException(
        '接口请求失败（HTTP ${response.statusCode}）',
        code: response.statusCode,
      );
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map<String, dynamic>) throw const BiliApiException('接口数据格式异常');
    final code = body['code'] is int ? body['code'] as int : -1;
    if (code != 0) {
      throw BiliApiException(
        body['message']?.toString() ?? '接口请求失败',
        code: code,
      );
    }
    return body['data'];
  }

  @override
  Future<BiliUser?> restoreSession() async {
    final saved = await _sessionStore.read();
    if (saved == null || saved.trim().isEmpty) return null;
    _cookieHeader = saved;
    try {
      final data = await _getData('/x/web-interface/nav');
      if (data['isLogin'] != true) {
        await logout();
        return null;
      }
      return BiliUser.fromNav(data);
    } on BiliApiException catch (error) {
      if (error.code == -101) {
        await logout();
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<LoginQr> createLoginQr() async {
    final uri = Uri.parse(
      '$_passportBase/x/passport-login/web/qrcode/generate',
    );
    final response = await _client
        .get(uri, headers: _requestHeaders())
        .timeout(const Duration(seconds: 15));
    final data = _responseData(response, failureMessage: '无法生成登录二维码');
    final url = data['url']?.toString() ?? '';
    final key = data['qrcode_key']?.toString() ?? '';
    if (!url.startsWith('https://') || key.isEmpty) {
      throw const BiliApiException('登录二维码数据无效');
    }
    return LoginQr(url: url, key: key);
  }

  @override
  Future<LoginPollResult> pollLogin(String key) async {
    if (key.trim().isEmpty) throw const BiliApiException('登录二维码无效');
    final uri = Uri.parse(
      '$_passportBase/x/passport-login/web/qrcode/poll',
    ).replace(queryParameters: {'qrcode_key': key});
    final response = await _client
        .get(uri, headers: _requestHeaders())
        .timeout(const Duration(seconds: 15));
    final data = _responseData(response, failureMessage: '登录状态查询失败');
    final statusCode = data['code'] is int ? data['code'] as int : -1;
    final message = data['message']?.toString() ?? '';
    switch (statusCode) {
      case 86101:
        return const LoginPollResult(
          status: LoginQrStatus.waitingForScan,
          message: '等待扫码',
        );
      case 86090:
        return const LoginPollResult(
          status: LoginQrStatus.waitingForConfirm,
          message: '已扫码，请在哔哩哔哩确认',
        );
      case 86038:
        return const LoginPollResult(
          status: LoginQrStatus.expired,
          message: '二维码已失效，请刷新',
        );
      case 0:
        final cookies = extractLoginCookies(
          response.headers['set-cookie'] ?? '',
          data['url']?.toString(),
        );
        if (!cookies.containsKey('SESSDATA')) {
          throw const BiliApiException('登录成功，但没有取得会话信息');
        }
        _cookieHeader = cookies.entries
            .map((entry) => '${entry.key}=${entry.value}')
            .join('; ');
        await _sessionStore.write(_cookieHeader);
        final nav = await _getData('/x/web-interface/nav');
        final user = BiliUser.fromNav(nav);
        return LoginPollResult(
          status: LoginQrStatus.success,
          message: '登录成功',
          user: user,
        );
      default:
        throw BiliApiException(message.isEmpty ? '登录失败' : message);
    }
  }

  /// Login using cookies obtained from WebView (SESSDATA + bili_jct).
  @override
  Future<BiliUser> loginWithCookie(String sessdata, String biliJct) async {
    final cleanSessdata = sessdata.trim();
    if (cleanSessdata.isEmpty) {
      throw const BiliApiException('登录信息不完整，请重试');
    }
    final previousCookieHeader = _cookieHeader;
    final candidate = [
      'SESSDATA=$cleanSessdata',
      if (biliJct.trim().isNotEmpty) 'bili_jct=${biliJct.trim()}',
    ].join('; ');
    _cookieHeader = candidate;
    try {
      final nav = await _getData('/x/web-interface/nav');
      if (nav['isLogin'] != true) {
        throw const BiliApiException('登录凭证无效或已过期');
      }
      await _sessionStore.write(candidate);
      return BiliUser.fromNav(nav);
    } catch (_) {
      _cookieHeader = previousCookieHeader;
      rethrow;
    }
  }

  @override
  Future<void> logout() async {
    _cookieHeader = '';
    await _sessionStore.clear();
  }

  @override
  Future<FeedPage> following({String offset = ''}) async {
    if (_cookieHeader.isEmpty) throw const BiliApiException('请先登录');
    final data = await _getData(
      '/x/polymer/web-dynamic/v1/feed/all',
      query: {'type': 'video', if (offset.isNotEmpty) 'offset': offset},
      referer: 'https://t.bilibili.com/',
    );
    return FeedPage.fromDynamicData(data);
  }

  @override
  Future<HistoryFeed> history({
    int max = 0,
    int viewAt = 0,
    int ps = 20,
  }) async {
    if (_cookieHeader.isEmpty) throw const BiliApiException('请先登录');
    final data = await _getData(
      '/x/web-interface/history/cursor',
      query: {
        'max': max.toString(),
        'view_at': viewAt.toString(),
        'ps': ps.clamp(1, 30).toString(),
      },
      referer: 'https://www.bilibili.com/',
    );
    return HistoryFeed.fromJson(data);
  }

  @override
  Future<RelationStat> relationStat(int mid) async {
    final data = await _getData(
      '/x/relation/stat',
      query: {'vmid': mid.toString()},
      referer: 'https://space.bilibili.com/',
    );
    return RelationStat.fromJson(data);
  }

  @override
  Future<SpaceUser> spaceUserInfo(int mid) async {
    final data = await _getData(
      '/x/space/acc/info',
      query: {'mid': mid.toString()},
      referer: 'https://space.bilibili.com/',
    );
    return SpaceUser.fromJson(data);
  }

  @override
  Future<List<VideoSummary>> spaceUserVideos(int mid, {int page = 1}) async {
    final query = <String, String>{
      'mid': mid.toString(),
      'ps': '30',
      'pn': (page < 1 ? 1 : page).toString(),
      'order': 'pubdate',
      'index': '1',
      'platform': 'web',
      'order_avoided': 'true',
    };
    late final Map<String, dynamic> data;
    try {
      data = await _getWbiData(
        '/x/space/wbi/arc/search',
        query,
        referer: 'https://space.bilibili.com/',
      );
    } on BiliApiException catch (error) {
      if (error.code != 412 && error.code != -412 && error.code != -352) {
        rethrow;
      }
      data = await _getWbiData(
        '/x/space/wbi/arc/search',
        query,
        refreshMixinKey: true,
        referer: 'https://space.bilibili.com/',
      );
    }
    final list = data['list'] as Map?;
    final vlist = list?['vlist'] as List? ?? const [];
    return _videoList(vlist);
  }

  Future<Map<String, dynamic>> _getData(
    String path, {
    Map<String, String> query = const {},
    String? referer,
  }) async {
    final data = await _getRawData(path, query: query, referer: referer);
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const BiliApiException('接口缺少数据');
  }

  @override
  Future<List<VideoSummary>> popular({int page = 1}) async {
    final data = await _getData(
      '/x/web-interface/popular',
      query: {'pn': (page < 1 ? 1 : page).toString(), 'ps': '20'},
    );
    return _videoList(data['list']);
  }

  @override
  Future<List<VideoSummary>> recommend({
    int page = 1,
    bool hideAds = true,
  }) async {
    // Bilibili's personalised recommendation feed.  Uses WBI signing so
    // that the request is authenticated.  The payload is structurally
    // similar to the search result, so we reuse the same parser.
    const path = '/x/web-interface/wbi/index/top/feed/rcmd';
    final params = <String, String>{
      'fresh_type': '3',
      'feed_version': 'V8',
      'ps': '30',
      'fn': (page < 1 ? 0 : page - 1).toString(),
    };
    try {
      final data = await _getWbiData(path, params);
      return _videoList(data['item'], hideAds: hideAds);
    } on BiliApiException catch (error) {
      if (error.code != 412 && error.code != -412) rethrow;
      // WBI key may have expired; refresh and retry once.
      final data = await _getWbiData(path, params, refreshMixinKey: true);
      return _videoList(data['item'], hideAds: hideAds);
    }
  }

  @override
  Future<List<VideoSummary>> search(String keyword, {int page = 1}) async {
    final cleanKeyword = keyword.trim();
    if (cleanKeyword.isEmpty) return const [];
    final query = <String, String>{
      'search_type': 'video',
      'keyword': cleanKeyword,
      'page': (page < 1 ? 1 : page).toString(),
    };
    try {
      final data = await _getData(
        '/x/web-interface/search/type',
        query: query,
        referer: 'https://search.bilibili.com/',
      );
      return _videoList(data['result']);
    } on BiliApiException catch (error) {
      if (error.code != 412 && error.code != -412) rethrow;
      try {
        final data = await _getWbiData(
          '/x/web-interface/wbi/search/type',
          query,
          referer: 'https://search.bilibili.com/',
        );
        return _videoList(data['result']);
      } on BiliApiException {
        // WBI key may have expired; refresh and retry once.
        final data = await _getWbiData(
          '/x/web-interface/wbi/search/type',
          query,
          refreshMixinKey: true,
          referer: 'https://search.bilibili.com/',
        );
        return _videoList(data['result']);
      }
    }
  }

  @override
  Future<VideoDetail> detail(String bvid) {
    final checked = _checkedBvid(bvid);
    _pruneExpiredDetailRequests();
    final cached = _detailRequests[checked];
    if (cached != null &&
        DateTime.now().difference(cached.createdAt) < _detailCacheTtl) {
      return cached.future;
    }
    late final Future<VideoDetail> request;
    request = () async {
      try {
        final data = await _getData(
          '/x/web-interface/view',
          query: {'bvid': checked},
        );
        return VideoDetail.fromJson(data);
      } catch (_) {
        if (identical(_detailRequests[checked]?.future, request)) {
          _detailRequests.remove(checked);
        }
        rethrow;
      }
    }();
    _detailRequests[checked] = (createdAt: DateTime.now(), future: request);
    return request;
  }

  @override
  Future<List<VideoSummary>> related(String bvid) async {
    final data = await _getRawData(
      '/x/web-interface/archive/related',
      query: {'bvid': _checkedBvid(bvid)},
    );
    return _videoList(data);
  }

  @override
  Future<PlaySource> play(
    String bvid,
    int cid, {
    int quality = 64,
    VideoCodecPreference codec = VideoCodecPreference.auto,
  }) async {
    if (cid <= 0) throw const BiliApiException('无效的视频分集');
    final data = await _getData(
      '/x/player/playurl',
      query: {
        'bvid': _checkedBvid(bvid),
        'cid': cid.toString(),
        'qn': quality.clamp(16, 127).toString(),
        'fnval': '4048',
        'fourk': '1',
      },
    );
    final acceptedCodes = (data['accept_quality'] as List? ?? const [])
        .map((value) => value is int ? value : int.tryParse('$value') ?? 0)
        .where((value) => value > 0)
        .toList(growable: false);
    final acceptedDescriptions =
        (data['accept_description'] as List? ?? const [])
            .map((value) => value.toString().trim())
            .toList(growable: false);
    final availableQualities = <VideoQuality>[];
    for (var index = 0; index < acceptedCodes.length; index++) {
      final code = acceptedCodes[index];
      final description = index < acceptedDescriptions.length
          ? acceptedDescriptions[index]
          : '';
      availableQualities.add(
        VideoQuality(
          code: code,
          label: description.isEmpty ? videoQualityLabel(code) : description,
        ),
      );
    }

    final dash = data['dash'] as Map?;
    if (dash != null) {
      final videos = (dash['video'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
      final audios = (dash['audio'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
      final responseQuality = data['quality'] is int
          ? data['quality'] as int
          : quality;
      final matching = videos
          .where((item) => item['id'] == responseQuality)
          .toList(growable: false);
      final candidates = matching.isNotEmpty ? matching : videos;
      VideoCodecPreference codecOf(Map<String, dynamic> item) {
        final name = item['codecs']?.toString().toLowerCase() ?? '';
        final id = item['codecid'] is num
            ? (item['codecid'] as num).toInt()
            : 0;
        if (name.startsWith('av01') || id == 13) {
          return VideoCodecPreference.av1;
        }
        if (name.startsWith('hev') || name.startsWith('hvc') || id == 12) {
          return VideoCodecPreference.hevc;
        }
        return VideoCodecPreference.avc;
      }

      final availableCodecs = <VideoCodecPreference>[];
      for (final candidate in candidates) {
        final value = codecOf(candidate);
        if (!availableCodecs.contains(value)) availableCodecs.add(value);
      }

      Map<String, dynamic>? selectedVideo;
      if (codec != VideoCodecPreference.auto) {
        selectedVideo = candidates
            .where((candidate) => codecOf(candidate) == codec)
            .firstOrNull;
      }
      // H.264 is the fastest and most widely hardware-decoded default on
      // Android. Users can explicitly select HEVC or AV1 in playback settings.
      selectedVideo ??= candidates
          .where((candidate) => codecOf(candidate) == VideoCodecPreference.avc)
          .firstOrNull;
      selectedVideo ??= candidates.firstOrNull;
      int bandwidth(Map<String, dynamic> item) =>
          item['bandwidth'] is num ? (item['bandwidth'] as num).toInt() : 0;
      String stringValue(
        Map<String, dynamic>? item,
        String camel,
        String snake,
      ) => (item?[camel] ?? item?[snake])?.toString() ?? '';
      String segmentValue(
        Map<String, dynamic>? item,
        String camel,
        String snake,
      ) {
        final segment = item?['SegmentBase'] ?? item?['segment_base'];
        if (segment is! Map) return '';
        return (segment[camel] ?? segment[snake])?.toString() ?? '';
      }

      audios.sort((left, right) => bandwidth(right).compareTo(bandwidth(left)));
      final selectedAudio = audios.firstOrNull;
      List<String> urls(Map<String, dynamic>? item) {
        if (item == null) return const [];
        final values = <String>[
          (item['baseUrl'] ?? item['base_url'])?.toString() ?? '',
          ...(item['backupUrl'] as List? ??
                  item['backup_url'] as List? ??
                  const [])
              .map((value) => value.toString()),
        ];
        final result = <String>[];
        for (var value in values) {
          if (value.startsWith('http://')) {
            value = value.replaceFirst('http://', 'https://');
          }
          if (value.startsWith('https://') && !result.contains(value)) {
            result.add(value);
          }
        }
        return result;
      }

      final videoUrls = urls(selectedVideo);
      final audioUrls = urls(selectedAudio);
      final videoUrl = videoUrls.firstOrNull ?? '';
      final audioUrl = audioUrls.firstOrNull ?? '';
      if (videoUrl.startsWith('http')) {
        final actualQuality = selectedVideo?['id'] is int
            ? selectedVideo!['id'] as int
            : responseQuality;
        final dashCodes = videos
            .map((item) => item['id'])
            .whereType<int>()
            .toSet();
        final dashQualities = availableQualities
            .where((item) => dashCodes.contains(item.code))
            .toList(growable: false);
        return PlaySource(
          url: videoUrl,
          audioUrl: audioUrl.startsWith('http') ? audioUrl : null,
          backupUrls: videoUrls.skip(1).toList(growable: false),
          audioBackupUrls: audioUrls.skip(1).toList(growable: false),
          quality: actualQuality,
          size: selectedVideo == null ? 0 : bandwidth(selectedVideo),
          codec: selectedVideo == null
              ? VideoCodecPreference.auto
              : codecOf(selectedVideo),
          availableCodecs: availableCodecs,
          width: selectedVideo?['width'] is num
              ? (selectedVideo!['width'] as num).toInt()
              : 0,
          height: selectedVideo?['height'] is num
              ? (selectedVideo!['height'] as num).toInt()
              : 0,
          durationSeconds: dash['duration'] is num
              ? (dash['duration'] as num).ceil()
              : 0,
          minBufferTime:
              (dash['minBufferTime'] ?? dash['min_buffer_time']) is num
              ? ((dash['minBufferTime'] ?? dash['min_buffer_time']) as num)
                    .toDouble()
              : 1.5,
          videoMimeType: stringValue(selectedVideo, 'mimeType', 'mime_type'),
          videoCodecs: selectedVideo?['codecs']?.toString() ?? '',
          videoInitialization: segmentValue(
            selectedVideo,
            'Initialization',
            'initialization',
          ),
          videoIndexRange: segmentValue(
            selectedVideo,
            'indexRange',
            'index_range',
          ),
          audioMimeType: stringValue(selectedAudio, 'mimeType', 'mime_type'),
          audioCodecs: selectedAudio?['codecs']?.toString() ?? '',
          audioBandwidth: selectedAudio == null ? 0 : bandwidth(selectedAudio),
          audioInitialization: segmentValue(
            selectedAudio,
            'Initialization',
            'initialization',
          ),
          audioIndexRange: segmentValue(
            selectedAudio,
            'indexRange',
            'index_range',
          ),
          availableQualities: dashQualities.isEmpty
              ? availableQualities
              : dashQualities,
        );
      }
    }

    final segments = data['durl'] as List? ?? const [];
    if (segments.isEmpty || segments.first is! Map) {
      throw const BiliApiException('该视频暂无可用的公开播放地址');
    }
    final first = Map<String, dynamic>.from(segments.first as Map);
    final url = first['url']?.toString() ?? '';
    if (!url.startsWith('http')) throw const BiliApiException('播放地址无效');
    return PlaySource(
      url: url,
      quality: data['quality'] is int ? data['quality'] as int : 0,
      size: first['size'] is int ? first['size'] as int : 0,
      availableQualities: availableQualities,
    );
  }

  @override
  Future<CommentPage> comments(int aid, {int next = 0}) async {
    if (aid <= 0) throw const BiliApiException('无效的视频评论标识');
    final data = await _getData(
      '/x/v2/reply/main',
      query: {
        'type': '1',
        'oid': aid.toString(),
        'mode': '3',
        'next': (next < 0 ? 0 : next).toString(),
        'ps': '20',
      },
      referer: 'https://www.bilibili.com/',
    );
    return CommentPage.fromJson(data);
  }

  @override
  Future<CommentReplyPage> commentReplies(
    int aid,
    int rootId, {
    int page = 1,
  }) async {
    if (aid <= 0 || rootId <= 0) {
      throw const BiliApiException('无效的评论回复标识');
    }
    final data = await _getData(
      '/x/v2/reply/reply',
      query: {
        'type': '1',
        'oid': aid.toString(),
        'root': rootId.toString(),
        'pn': (page < 1 ? 1 : page).toString(),
        'ps': '20',
      },
      referer: 'https://www.bilibili.com/',
    );
    return CommentReplyPage.fromJson(data);
  }

  @override
  Future<List<DanmakuItem>> danmaku(int cid, {int durationSeconds = 0}) async {
    if (cid <= 0) throw const BiliApiException('无效的弹幕标识');
    try {
      final legacy = await _legacyDanmaku(cid);
      if (legacy.isNotEmpty) return legacy;
    } catch (_) {
      // Newer videos can reject or omit the legacy XML endpoint. In that case,
      // continue with the current segmented protobuf endpoint.
    }
    return _segmentedDanmaku(cid, durationSeconds: durationSeconds);
  }

  Future<List<DanmakuItem>> _legacyDanmaku(int cid) async {
    final uri = Uri.parse('https://comment.bilibili.com/$cid.xml');
    final response = await _client
        .get(uri, headers: _requestHeaders())
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BiliApiException(
        '弹幕请求失败（HTTP ${response.statusCode}）',
        code: response.statusCode,
      );
    }
    try {
      final document = XmlDocument.parse(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      final items = <DanmakuItem>[];
      for (final element in document.findAllElements('d')) {
        final parameters = element.getAttribute('p') ?? '';
        final modeParts = parameters.split(',');
        final mode = modeParts.length > 1 ? int.tryParse(modeParts[1]) ?? 1 : 1;
        if (mode == 7 || mode == 8 || mode == 9) continue;
        final text = element.innerText.trim();
        if (text.isEmpty) continue;
        items.add(DanmakuItem.fromXml(parameters, text));
      }
      items.sort((left, right) => left.timeMs.compareTo(right.timeMs));
      return items;
    } on XmlParserException {
      throw const BiliApiException('弹幕数据格式异常');
    }
  }

  Future<List<DanmakuItem>> _segmentedDanmaku(
    int cid, {
    required int durationSeconds,
  }) async {
    var segmentCount = durationSeconds > 0 ? (durationSeconds + 359) ~/ 360 : 1;
    if (segmentCount < 1) segmentCount = 1;
    if (segmentCount > 30) segmentCount = 30;

    final requests = List.generate(segmentCount, (zeroBasedIndex) async {
      final uri = Uri.parse('$_base/x/v2/dm/web/seg.so').replace(
        queryParameters: {
          'type': '1',
          'oid': cid.toString(),
          'segment_index': (zeroBasedIndex + 1).toString(),
        },
      );
      try {
        final response = await _client
            .get(
              uri,
              headers: {
                ..._requestHeaders(referer: 'https://www.bilibili.com/'),
                'Accept': 'application/octet-stream',
              },
            )
            .timeout(const Duration(seconds: 15));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw BiliApiException(
            '弹幕请求失败（HTTP ${response.statusCode}）',
            code: response.statusCode,
          );
        }
        try {
          return parseDanmakuSegment(response.bodyBytes);
        } on FormatException {
          throw const BiliApiException('弹幕数据格式异常');
        }
      } catch (_) {
        return const <DanmakuItem>[];
      }
    });
    final segments = await Future.wait(requests);
    final byId = <String, DanmakuItem>{};
    for (final segment in segments) {
      for (final item in segment) {
        byId['${item.id}:${item.timeMs}:${item.text}'] = item;
      }
    }
    final items = byId.values.toList()
      ..sort((left, right) => left.timeMs.compareTo(right.timeMs));
    return items;
  }

  Future<Map<String, dynamic>> _getWbiData(
    String path,
    Map<String, String> params, {
    bool refreshMixinKey = false,
    String referer = 'https://www.bilibili.com/',
  }) async {
    final mixinKey = await _getMixinKey(forceRefresh: refreshMixinKey);
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final signed = <String, String>{...params, 'wts': timestamp.toString()};
    final keys = signed.keys.toList()..sort();
    final query = keys
        .map((key) {
          final cleanValue = signed[key]!.replaceAll(_wbiCleanPattern, '');
          return '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(cleanValue)}';
        })
        .join('&');
    final signature = md5.convert(utf8.encode('$query$mixinKey')).toString();
    final uri = Uri.parse('$_base$path?$query&w_rid=$signature');
    final response = await _client
        .get(uri, headers: _requestHeaders(referer: referer))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BiliApiException(
        '搜索请求失败（HTTP ${response.statusCode}）',
        code: response.statusCode,
      );
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map<String, dynamic> ||
        body['code'] != 0 ||
        body['data'] is! Map) {
      throw BiliApiException(
        body is Map ? body['message']?.toString() ?? '搜索失败' : '搜索数据异常',
        code: body is Map
            ? (body['code'] is int ? body['code'] as int : -1)
            : -1,
      );
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  Future<String> _getMixinKey({bool forceRefresh = false}) async {
    if (!forceRefresh && _mixinKey != null) return _mixinKey!;
    final data = await _getData('/x/web-interface/nav');
    final wbiImage = data['wbi_img'] as Map?;
    if (wbiImage == null) throw const BiliApiException('无法取得搜索签名');
    String fileStem(Object? rawUrl) {
      final uri = Uri.parse(rawUrl?.toString() ?? '');
      return uri.pathSegments.last.split('.').first;
    }

    final source =
        '${fileStem(wbiImage['img_url'])}${fileStem(wbiImage['sub_url'])}';
    final mixed = _mixinKeyPositions
        .where((index) => index < source.length)
        .map((index) => source[index])
        .join();
    _mixinKey = mixed.substring(0, mixed.length < 32 ? mixed.length : 32);
    return _mixinKey!;
  }

  List<VideoSummary> _videoList(Object? raw, {bool hideAds = true}) {
    if (raw is! List) return const [];
    final items = raw.whereType<Map>();
    return items
        .where(
          (item) => !hideAds || item['goto'] == null || item['goto'] == 'av',
        )
        .map((item) => VideoSummary.fromJson(Map<String, dynamic>.from(item)))
        .where((video) => video.bvid.isNotEmpty)
        .toList(growable: false);
  }

  String _checkedBvid(String value) {
    final bvid = value.trim();
    if (!RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(bvid)) {
      throw const BiliApiException('无效的 BV 号');
    }
    return bvid;
  }

  Map<String, dynamic> _responseData(
    http.Response response, {
    required String failureMessage,
  }) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BiliApiException(
        '$failureMessage（HTTP ${response.statusCode}）',
        code: response.statusCode,
      );
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map<String, dynamic>) throw BiliApiException(failureMessage);
    final code = body['code'] is int ? body['code'] as int : -1;
    if (code != 0 || body['data'] is! Map) {
      throw BiliApiException(
        body['message']?.toString() ?? failureMessage,
        code: code,
      );
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }
}

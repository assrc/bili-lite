String normalizeImageUrl(String value) {
  if (value.startsWith('//')) return 'https:$value';
  return value.replaceFirst(RegExp(r'^http://'), 'https://');
}

int _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int parseReadableCount(Object? value) {
  if (value is num) return value.toInt();
  final text = value?.toString().trim().replaceAll(',', '') ?? '';
  if (text.isEmpty) return 0;
  if (text.endsWith('万')) {
    return ((double.tryParse(text.substring(0, text.length - 1)) ?? 0) * 10000)
        .round();
  }
  if (text.endsWith('亿')) {
    return ((double.tryParse(text.substring(0, text.length - 1)) ?? 0) *
            100000000)
        .round();
  }
  return int.tryParse(text) ?? 0;
}

int parseDuration(Object? value) {
  if (value is num) return value.toInt();
  final text = value?.toString() ?? '';
  if (!text.contains(':')) return int.tryParse(text) ?? 0;
  final parts = text.split(':').map((part) => int.tryParse(part) ?? 0).toList();
  var seconds = 0;
  for (final part in parts) {
    seconds = seconds * 60 + part;
  }
  return seconds;
}

String formatDuration(int totalSeconds) {
  final duration = Duration(seconds: totalSeconds.clamp(0, 864000));
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:$minutes:$seconds'
      : '${duration.inMinutes}:$seconds';
}

String formatCount(int value) {
  if (value >= 100000000) return '${(value / 100000000).toStringAsFixed(1)}亿';
  if (value >= 10000) return '${(value / 10000).toStringAsFixed(1)}万';
  return value.toString();
}

String stripHtml(String value) => value.replaceAll(RegExp(r'<[^>]+>'), '');

String formatRelativeTime(int unixSeconds, {DateTime? now}) {
  if (unixSeconds <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
  final difference = (now ?? DateTime.now()).difference(date);
  if (difference.isNegative || difference.inSeconds < 60) return '刚刚';
  if (difference.inMinutes < 60) return '${difference.inMinutes}分钟前';
  if (difference.inHours < 24) return '${difference.inHours}小时前';
  if (difference.inDays < 30) return '${difference.inDays}天前';
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

class VideoSummary {
  const VideoSummary({
    required this.bvid,
    required this.title,
    required this.coverUrl,
    required this.ownerName,
    required this.duration,
    required this.viewCount,
    this.cid = 0,
    this.pubdate = 0,
    this.promotionBadge,
    this.ownerMid = 0,
    this.ownerFace = '',
  });

  final String bvid;
  final String title;
  final String coverUrl;
  final String ownerName;
  final int duration;
  final int viewCount;
  final int cid;
  final int pubdate;
  final String? promotionBadge;
  final int ownerMid;
  final String ownerFace;

  factory VideoSummary.fromJson(Map<String, dynamic> json) {
    final owner = json['owner'];
    final stat = json['stat'];
    final badge = json['card_badge']?.toString() ?? '';
    return VideoSummary(
      bvid: json['bvid']?.toString() ?? '',
      title: stripHtml(json['title']?.toString() ?? ''),
      coverUrl: normalizeImageUrl(json['pic']?.toString() ?? ''),
      ownerName: owner is Map
          ? owner['name']?.toString() ?? ''
          : json['author']?.toString() ?? json['uname']?.toString() ?? '',
      duration: parseDuration(json['duration']),
      viewCount: stat is Map
          ? parseReadableCount(stat['view'] ?? stat['play'])
          : parseReadableCount(json['play']),
      cid: _intValue(json['cid']),
      pubdate: _intValue(json['pubdate']),
      promotionBadge: badge.isNotEmpty ? badge : null,
      ownerMid: owner is Map ? _intValue(owner['mid']) : _intValue(json['mid']),
      ownerFace: owner is Map
          ? normalizeImageUrl(owner['face']?.toString() ?? '')
          : '',
    );
  }
}

class BiliUser {
  const BiliUser({
    required this.id,
    required this.name,
    required this.avatarUrl,
  });

  final int id;
  final String name;
  final String avatarUrl;

  factory BiliUser.fromNav(Map<String, dynamic> json) => BiliUser(
    id: _intValue(json['mid']),
    name: json['uname']?.toString() ?? '',
    avatarUrl: normalizeImageUrl(json['face']?.toString() ?? ''),
  );
}

class LoginQr {
  const LoginQr({required this.url, required this.key});

  final String url;
  final String key;
}

enum LoginQrStatus { waitingForScan, waitingForConfirm, success, expired }

class LoginPollResult {
  const LoginPollResult({
    required this.status,
    required this.message,
    this.user,
  });

  final LoginQrStatus status;
  final String message;
  final BiliUser? user;
}

class FeedPage {
  const FeedPage({
    required this.videos,
    required this.offset,
    required this.hasMore,
  });

  final List<VideoSummary> videos;
  final String offset;
  final bool hasMore;

  factory FeedPage.fromDynamicData(Map<String, dynamic> data) {
    final items = data['items'] as List? ?? const [];
    final videos = <VideoSummary>[];
    for (final rawItem in items.whereType<Map>()) {
      final item = Map<String, dynamic>.from(rawItem);
      final modules = item['modules'] as Map?;
      final author = modules?['module_author'] as Map?;
      final dynamicModule = modules?['module_dynamic'] as Map?;
      final major = dynamicModule?['major'] as Map?;
      final archive = major?['archive'] as Map?;
      if (archive == null) continue;
      final stat = archive['stat'] as Map? ?? const {};
      final video = VideoSummary.fromJson({
        'bvid': archive['bvid'],
        'title': archive['title'],
        'pic': archive['cover'],
        'author': author?['name'],
        'duration': archive['duration_text'] ?? archive['duration'],
        'play': stat['play'],
        'cid': archive['cid'],
      });
      if (video.bvid.isNotEmpty) videos.add(video);
    }
    return FeedPage(
      videos: videos,
      offset: data['offset']?.toString() ?? '',
      hasMore: data['has_more'] == true,
    );
  }
}

class VideoPart {
  const VideoPart({
    required this.page,
    required this.cid,
    required this.title,
    required this.duration,
  });

  final int page;
  final int cid;
  final String title;
  final int duration;

  factory VideoPart.fromJson(Map<String, dynamic> json) => VideoPart(
    page: _intValue(json['page']),
    cid: _intValue(json['cid']),
    title: json['part']?.toString() ?? '',
    duration: parseDuration(json['duration']),
  );
}

class VideoDetail {
  const VideoDetail({
    required this.aid,
    required this.bvid,
    required this.title,
    required this.coverUrl,
    required this.ownerName,
    this.ownerMid = 0,
    this.ownerFace = '',
    this.publishTime = 0,
    this.categoryName = '',
    required this.description,
    required this.viewCount,
    required this.danmakuCount,
    required this.favoriteCount,
    this.likeCount = 0,
    this.coinCount = 0,
    this.shareCount = 0,
    this.replyCount = 0,
    required this.parts,
  });

  final int aid;
  final String bvid;
  final String title;
  final String coverUrl;
  final String ownerName;
  final int ownerMid;
  final String ownerFace;
  final int publishTime;
  final String categoryName;
  final String description;
  final int viewCount;
  final int danmakuCount;
  final int favoriteCount;
  final int likeCount;
  final int coinCount;
  final int shareCount;
  final int replyCount;
  final List<VideoPart> parts;

  factory VideoDetail.fromJson(Map<String, dynamic> json) {
    final owner = json['owner'] as Map? ?? const {};
    final stat = json['stat'] as Map? ?? const {};
    final rawParts = json['pages'] as List? ?? const [];
    return VideoDetail(
      aid: _intValue(json['aid']),
      bvid: json['bvid']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      coverUrl: normalizeImageUrl(json['pic']?.toString() ?? ''),
      ownerName: owner['name']?.toString() ?? '',
      ownerMid: _intValue(owner['mid']),
      ownerFace: normalizeImageUrl(owner['face']?.toString() ?? ''),
      publishTime: _intValue(json['pubdate']),
      categoryName: json['tname']?.toString() ?? '',
      description: json['desc']?.toString() ?? '',
      viewCount: _intValue(stat['view']),
      danmakuCount: _intValue(stat['danmaku']),
      favoriteCount: _intValue(stat['favorite']),
      likeCount: _intValue(stat['like']),
      coinCount: _intValue(stat['coin']),
      shareCount: _intValue(stat['share']),
      replyCount: _intValue(stat['reply']),
      parts: rawParts
          .whereType<Map>()
          .map((part) => VideoPart.fromJson(Map<String, dynamic>.from(part)))
          .toList(growable: false),
    );
  }
}

class CommentReplyPreview {
  const CommentReplyPreview({
    required this.userName,
    required this.level,
    required this.message,
  });

  final String userName;
  final int level;
  final String message;

  factory CommentReplyPreview.fromJson(Map<String, dynamic> json) {
    final member = json['member'] as Map? ?? const {};
    final content = json['content'] as Map? ?? const {};
    final levelInfo = member['level_info'] as Map? ?? const {};
    return CommentReplyPreview(
      userName: member['uname']?.toString() ?? '',
      level: _intValue(levelInfo['current_level']),
      message: content['message']?.toString() ?? '',
    );
  }
}

class VideoComment {
  const VideoComment({
    required this.id,
    required this.userName,
    required this.avatarUrl,
    required this.level,
    required this.message,
    required this.likeCount,
    required this.createdAt,
    required this.replyCount,
    required this.previewReplies,
  });

  final int id;
  final String userName;
  final String avatarUrl;
  final int level;
  final String message;
  final int likeCount;
  final int createdAt;
  final int replyCount;
  final List<CommentReplyPreview> previewReplies;

  factory VideoComment.fromJson(Map<String, dynamic> json) {
    final member = json['member'] as Map? ?? const {};
    final content = json['content'] as Map? ?? const {};
    final replies = json['replies'] as List? ?? const [];
    final levelInfo = member['level_info'] as Map? ?? const {};
    return VideoComment(
      id: _intValue(json['rpid']),
      userName: member['uname']?.toString() ?? '',
      avatarUrl: normalizeImageUrl(member['avatar']?.toString() ?? ''),
      level: _intValue(levelInfo['current_level']),
      message: content['message']?.toString() ?? '',
      likeCount: _intValue(json['like']),
      createdAt: _intValue(json['ctime']),
      replyCount: _intValue(json['count']),
      previewReplies: replies
          .whereType<Map>()
          .take(2)
          .map(
            (reply) =>
                CommentReplyPreview.fromJson(Map<String, dynamic>.from(reply)),
          )
          .toList(growable: false),
    );
  }
}

class CommentPage {
  const CommentPage({
    required this.comments,
    required this.next,
    required this.hasMore,
    required this.total,
  });

  final List<VideoComment> comments;
  final int next;
  final bool hasMore;
  final int total;

  factory CommentPage.fromJson(Map<String, dynamic> data) {
    final cursor = data['cursor'] as Map? ?? const {};
    final rawComments = <Object?>[
      ...(data['top_replies'] as List? ?? const []),
      ...(data['replies'] as List? ?? const []),
    ];
    final comments = <VideoComment>[];
    final seen = <int>{};
    for (final raw in rawComments.whereType<Map>()) {
      final comment = VideoComment.fromJson(Map<String, dynamic>.from(raw));
      if (comment.id > 0 && seen.add(comment.id)) comments.add(comment);
    }
    return CommentPage(
      comments: comments,
      next: _intValue(cursor['next']),
      hasMore: cursor['is_end'] != true,
      total: _intValue(cursor['all_count']),
    );
  }
}

class CommentReplyPage {
  const CommentReplyPage({
    required this.replies,
    required this.page,
    required this.hasMore,
    required this.total,
  });

  final List<VideoComment> replies;
  final int page;
  final bool hasMore;
  final int total;

  factory CommentReplyPage.fromJson(Map<String, dynamic> data) {
    final pageData = data['page'] as Map? ?? const {};
    final currentPage = _intValue(pageData['num']).clamp(1, 1000000);
    final pageSize = _intValue(pageData['size']).clamp(1, 100);
    final total = _intValue(pageData['count']);
    final replies = (data['replies'] as List? ?? const [])
        .whereType<Map>()
        .map((reply) => VideoComment.fromJson(Map<String, dynamic>.from(reply)))
        .where((reply) => reply.id > 0)
        .toList(growable: false);
    return CommentReplyPage(
      replies: replies,
      page: currentPage,
      hasMore: currentPage * pageSize < total && replies.isNotEmpty,
      total: total,
    );
  }
}

enum DanmakuType { scrolling, top, bottom, reverse }

class DanmakuItem {
  const DanmakuItem({
    required this.id,
    required this.timeMs,
    required this.type,
    required this.fontSize,
    required this.colorValue,
    required this.text,
  });

  final String id;
  final int timeMs;
  final DanmakuType type;
  final double fontSize;
  final int colorValue;
  final String text;

  factory DanmakuItem.fromXml(String parameters, String text) {
    final parts = parameters.split(',');
    final mode = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
    final type = switch (mode) {
      4 => DanmakuType.bottom,
      5 => DanmakuType.top,
      6 => DanmakuType.reverse,
      _ => DanmakuType.scrolling,
    };
    return DanmakuItem(
      id: parts.length > 7 ? parts[7] : '$parameters-$text',
      timeMs: ((double.tryParse(parts.firstOrNull ?? '') ?? 0) * 1000).round(),
      type: type,
      fontSize: parts.length > 2 ? double.tryParse(parts[2]) ?? 25 : 25,
      colorValue: parts.length > 3
          ? int.tryParse(parts[3]) ?? 0xFFFFFF
          : 0xFFFFFF,
      text: text,
    );
  }
}

class PlaySource {
  const PlaySource({
    required this.url,
    required this.quality,
    required this.size,
    this.audioUrl,
    this.backupUrls = const [],
    this.audioBackupUrls = const [],
    this.availableQualities = const [],
    this.codec = VideoCodecPreference.auto,
    this.availableCodecs = const [],
    this.width = 0,
    this.height = 0,
    this.durationSeconds = 0,
    this.minBufferTime = 1.5,
    this.videoMimeType = 'video/mp4',
    this.videoCodecs = '',
    this.videoInitialization = '',
    this.videoIndexRange = '',
    this.audioMimeType = 'audio/mp4',
    this.audioCodecs = '',
    this.audioBandwidth = 0,
    this.audioInitialization = '',
    this.audioIndexRange = '',
  });

  final String url;
  final int quality;
  final int size;
  final String? audioUrl;
  final List<String> backupUrls;
  final List<String> audioBackupUrls;
  final List<VideoQuality> availableQualities;
  final VideoCodecPreference codec;
  final List<VideoCodecPreference> availableCodecs;
  final int width;
  final int height;
  final int durationSeconds;
  final double minBufferTime;
  final String videoMimeType;
  final String videoCodecs;
  final String videoInitialization;
  final String videoIndexRange;
  final String audioMimeType;
  final String audioCodecs;
  final int audioBandwidth;
  final String audioInitialization;
  final String audioIndexRange;

  List<String> get videoUrls => [url, ...backupUrls];
  List<String> get audioUrls => [?audioUrl, ...audioBackupUrls];

  bool get isDash =>
      audioUrl != null &&
      videoInitialization.isNotEmpty &&
      videoIndexRange.isNotEmpty &&
      audioInitialization.isNotEmpty &&
      audioIndexRange.isNotEmpty;
}

class VideoQuality {
  const VideoQuality({required this.code, required this.label});

  final int code;
  final String label;
}

enum VideoCodecPreference { auto, avc, hevc, av1 }

String videoCodecLabel(VideoCodecPreference codec) => switch (codec) {
  VideoCodecPreference.auto => '自动',
  VideoCodecPreference.avc => 'H.264',
  VideoCodecPreference.hevc => 'H.265 / HEVC',
  VideoCodecPreference.av1 => 'AV1',
};

String videoQualityLabel(int code) =>
    const {
      127: '8K',
      126: 'Dolby Vision',
      125: 'HDR',
      120: '4K',
      116: '1080P60',
      112: '1080P+',
      80: '1080P',
      74: '720P60',
      64: '720P',
      32: '480P',
      16: '360P',
    }[code] ??
    'Q$code';

class HistoryItem {
  const HistoryItem({
    required this.title,
    required this.bvid,
    required this.coverUrl,
    required this.authorName,
    required this.authorFace,
    required this.viewAt,
    required this.progress,
    required this.duration,
    required this.videoCount,
    this.badge,
  });

  final String title;
  final String bvid;
  final String coverUrl;
  final String authorName;
  final String authorFace;
  final int viewAt;
  final int progress;
  final int duration;
  final int videoCount;
  final String? badge;

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    final history = json['history'] as Map?;
    final covers = json['covers'] as List?;
    final coverUrl = covers != null && covers.isNotEmpty
        ? covers.first.toString()
        : json['cover']?.toString() ?? '';
    return HistoryItem(
      title: stripHtml(
        (json['show_title'] ?? json['title'] ?? json['long_title'])
                ?.toString() ??
            '',
      ),
      bvid: (history?['bvid'] ?? json['bvid'])?.toString() ?? '',
      coverUrl: normalizeImageUrl(coverUrl),
      authorName: json['author_name']?.toString() ?? '',
      authorFace: normalizeImageUrl(json['author_face']?.toString() ?? ''),
      viewAt: _intValue(json['view_at']),
      progress: _intValue(json['progress']),
      duration: _intValue(json['duration']),
      videoCount: _intValue(json['videos']),
      badge: json['badge']?.toString(),
    );
  }
}

class HistoryFeed {
  const HistoryFeed({
    required this.items,
    required this.max,
    required this.viewAt,
    required this.hasMore,
  });

  final List<HistoryItem> items;
  final int max;
  final int viewAt;
  final bool hasMore;

  factory HistoryFeed.fromJson(Map<String, dynamic> data) {
    final cursor = data['cursor'] as Map? ?? const {};
    final rawList = data['list'] as List? ?? const [];
    final items = rawList
        .whereType<Map>()
        .map((item) => HistoryItem.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => item.bvid.isNotEmpty)
        .toList(growable: false);
    return HistoryFeed(
      items: items,
      max: _intValue(cursor['max']),
      viewAt: _intValue(cursor['view_at']),
      hasMore: cursor['has_more'] == true,
    );
  }
}

class SpaceUser {
  const SpaceUser({
    required this.mid,
    required this.name,
    required this.face,
    required this.sign,
    required this.sex,
    required this.level,
  });

  final int mid;
  final String name;
  final String face;
  final String sign;
  final String sex;
  final int level;

  factory SpaceUser.fromJson(Map<String, dynamic> data) {
    return SpaceUser(
      mid: _intValue(data['mid']),
      name: data['name']?.toString() ?? '',
      face: normalizeImageUrl(data['face']?.toString() ?? ''),
      sign: data['sign']?.toString() ?? '',
      sex: data['sex']?.toString() ?? '',
      level: _intValue(data['level']),
    );
  }
}

class RelationStat {
  const RelationStat({required this.follower, required this.following});

  final int follower;
  final int following;

  factory RelationStat.fromJson(Map<String, dynamic> data) {
    return RelationStat(
      follower: _intValue(data['follower']),
      following: _intValue(data['following']),
    );
  }
}

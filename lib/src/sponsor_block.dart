import 'dart:convert';
import 'dart:ui';

import 'package:http/http.dart' as http;

/// Controls how the app handles a SponsorBlock segment category.
enum CategoryBehavior {
  /// Do nothing — the segment is ignored.
  disabled,

  /// Automatically skip to the end of the segment.
  autoSkip,

  /// Mute audio while the segment plays (restore volume afterwards).
  mute,

  /// Show a manual skip button in the player UI; no automatic action.
  manualSkip,
}

/// Metadata for one SponsorBlock segment category.
class SponsorBlockCategory {
  const SponsorBlockCategory({
    required this.key,
    required this.chineseName,
    required this.color,
    required this.defaultBehavior,
  });

  final String key;
  final String chineseName;
  final Color color;
  final CategoryBehavior defaultBehavior;
}

/// A single sponsor/ad segment within a video, sourced from the
/// BilibiliSponsorBlock community database.
class SponsorSegment {
  const SponsorSegment({
    required this.cid,
    required this.segment,
    required this.uuid,
    required this.category,
    required this.actionType,
    required this.votes,
    required this.locked,
    required this.videoDuration,
  });

  final String cid;
  final List<double> segment; // [start, end] in seconds
  final String uuid;
  final String category;
  final String actionType;
  final int votes;
  final bool locked;
  final int videoDuration;

  double get start => segment[0];
  double get end => segment[1];

  factory SponsorSegment.fromJson(Map<String, dynamic> json) {
    final seg = json['segment'] as List? ?? const [];
    return SponsorSegment(
      cid: json['cid']?.toString() ?? '',
      segment: [
        (seg.isNotEmpty ? (seg[0] as num).toDouble() : 0),
        (seg.length > 1 ? (seg[1] as num).toDouble() : 0),
      ],
      uuid: json['UUID']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      actionType: json['actionType']?.toString() ?? '',
      votes: json['votes'] is int ? json['votes'] as int : 0,
      locked: json['locked'] == 1,
      videoDuration: json['videoDuration'] is int
          ? json['videoDuration'] as int
          : 0,
    );
  }
}

/// Client for the BilibiliSponsorBlock API (https://bsbsb.top).
///
/// Fetches community-submitted sponsor/ad segments for a given video.
class SponsorBlockService {
  SponsorBlockService({http.Client? client})
    : _client = client ?? http.Client();

  static const _base = 'https://bsbsb.top/api';
  final http.Client _client;

  static const _headers = <String, String>{'Accept': 'application/json'};

  /// All supported segment categories with their metadata.
  static const allCategories = <String, SponsorBlockCategory>{
    'sponsor': SponsorBlockCategory(
      key: 'sponsor',
      chineseName: '赞助广告',
      color: Color(0xFF00A040),
      defaultBehavior: CategoryBehavior.autoSkip,
    ),
    'selfpromo': SponsorBlockCategory(
      key: 'selfpromo',
      chineseName: '自我推广',
      color: Color(0xFF4080D0),
      defaultBehavior: CategoryBehavior.autoSkip,
    ),
    'exclusive_access': SponsorBlockCategory(
      key: 'exclusive_access',
      chineseName: '独家内容',
      color: Color(0xFF9040D0),
      defaultBehavior: CategoryBehavior.disabled,
    ),
    'interaction': SponsorBlockCategory(
      key: 'interaction',
      chineseName: '互动提醒',
      color: Color(0xFFE08020),
      defaultBehavior: CategoryBehavior.disabled,
    ),
    'intro': SponsorBlockCategory(
      key: 'intro',
      chineseName: '片头动画',
      color: Color(0xFF20A0C0),
      defaultBehavior: CategoryBehavior.manualSkip,
    ),
    'outro': SponsorBlockCategory(
      key: 'outro',
      chineseName: '片尾动画',
      color: Color(0xFF20A080),
      defaultBehavior: CategoryBehavior.manualSkip,
    ),
    'preview': SponsorBlockCategory(
      key: 'preview',
      chineseName: '预告/回顾',
      color: Color(0xFFC0A020),
      defaultBehavior: CategoryBehavior.manualSkip,
    ),
    'padding': SponsorBlockCategory(
      key: 'padding',
      chineseName: '水时长',
      color: Color(0xFF607080),
      defaultBehavior: CategoryBehavior.manualSkip,
    ),
    'filler': SponsorBlockCategory(
      key: 'filler',
      chineseName: '填充内容',
      color: Color(0xFF806040),
      defaultBehavior: CategoryBehavior.manualSkip,
    ),
    'music_offtopic': SponsorBlockCategory(
      key: 'music_offtopic',
      chineseName: '音乐偏离',
      color: Color(0xFFD06080),
      defaultBehavior: CategoryBehavior.disabled,
    ),
    'poi_highlight': SponsorBlockCategory(
      key: 'poi_highlight',
      chineseName: '高亮标记',
      color: Color(0xFF80C020),
      defaultBehavior: CategoryBehavior.disabled,
    ),
  };

  /// Default category behaviors as a plain map, used to initialise settings.
  static Map<String, CategoryBehavior> get defaultCategoryBehaviors {
    return {
      for (final entry in allCategories.entries)
        entry.key: entry.value.defaultBehavior,
    };
  }

  /// Regex patterns for filtering sponsored/promotional content in video titles.
  static const _titleFilterPatterns = [
    r'双十[一二]',
    r'618',
    r'双\d{1,2}',
    r'年货节',
    r'女神节',
    r'开学季',
    r'优惠券',
    r'优惠价',
    r'满\d+减',
    r'限时.*抢购',
    r'限时.*秒杀',
    r'[0-9]+元.*红包',
    r'领红包',
    r'抽奖.*[送发]',
    r'免费领',
    r'免费试用',
    r'白嫖',
    r'[0Oo]元购',
    r'拼团',
    r'[0-9]+折',
    r'补贴',
    r'大促',
    r'促销',
    r'预售',
    r'返场',
    r'清仓',
    r'捡漏',
    r'必买清单',
    r'好物.*推荐',
    r'好物.*安利',
    r'带货',
    r'[买抢领].*[0-9]+[元块]',
    r'淘宝搜索',
    r'京东搜索',
    r'拼多多搜索',
    r'密令',
    r'口令',
    r'恰饭',
    r'金主',
    r'同款.*推荐',
    r'同款.*入手',
    r'送.*福利',
  ];

  static final _titleFilterRegex = RegExp(
    _titleFilterPatterns.join('|'),
    caseSensitive: false,
  );

  /// Check if a video title contains sponsored/promotional content.
  static bool isSponsoredTitle(String title) {
    return _titleFilterRegex.hasMatch(title);
  }

  void close() => _client.close();

  /// Fetch all segment categories for a video.
  Future<List<SponsorSegment>> fetchSegments(String bvid) async {
    final uri = Uri.parse('$_base/skipSegments?videoID=$bvid');
    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 404) return const [];
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! List) return const [];
      return body
          .whereType<Map>()
          .map(
            (item) => SponsorSegment.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    } catch (_) {
      return const []; // Non-critical — silently fail.
    }
  }
}

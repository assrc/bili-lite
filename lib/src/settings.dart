import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'bili_api.dart';
import 'models.dart';
import 'sponsor_block.dart';

/// Application-wide settings, persisted in memory for the session.
class AppSettings extends ChangeNotifier {
  AppSettings();

  /// The current theme mode (dark or light).
  ThemeMode _themeMode = ThemeMode.dark;

  ThemeMode get themeMode => _themeMode;

  set themeMode(ThemeMode value) {
    if (value == _themeMode) return;
    _themeMode = value;
    notifyListeners();
  }

  /// Minimum comment level to display. 0 means no filter (show all).
  /// Values 1-4 correspond to B站 user levels Lv1-Lv4.
  int _minCommentLevel = 0;

  int get minCommentLevel => _minCommentLevel;

  set minCommentLevel(int value) {
    if (value == _minCommentLevel) return;
    _minCommentLevel = value.clamp(0, 4);
    notifyListeners();
  }

  /// Whether the filter is currently active (level > 0).
  bool get isCommentFilterActive => _minCommentLevel > 0;

  /// Master switch: whether to automatically skip sponsor / self-promotion
  /// segments during video playback. When disabled, no auto-skip or auto-mute
  /// will occur, regardless of per-category settings.
  bool _autoSkipSponsors = true;

  bool get autoSkipSponsors => _autoSkipSponsors;

  set autoSkipSponsors(bool value) {
    if (value == _autoSkipSponsors) return;
    _autoSkipSponsors = value;
    notifyListeners();
  }

  /// Whether to hide advertisement cards (goto=ad) from the feed.
  bool _hideAds = true;

  bool get hideAds => _hideAds;

  set hideAds(bool value) {
    if (value == _hideAds) return;
    _hideAds = value;
    notifyListeners();
  }

  /// Per-category behavior settings for SponsorBlock segments.
  /// The key is the category key (e.g. 'sponsor', 'intro', 'outro').
  final Map<String, CategoryBehavior> _categoryBehaviors =
      Map<String, CategoryBehavior>.from(
        SponsorBlockService.defaultCategoryBehaviors,
      );

  Map<String, CategoryBehavior> get categoryBehaviors =>
      Map.unmodifiable(_categoryBehaviors);

  void setCategoryBehavior(String key, CategoryBehavior value) {
    if (_categoryBehaviors[key] == value) return;
    _categoryBehaviors[key] = value;
    notifyListeners();
  }

  /// Whether to filter video titles using regex patterns for
  /// sponsored/promotional content.
  bool _titleFilterEnabled = false;

  bool get titleFilterEnabled => _titleFilterEnabled;

  set titleFilterEnabled(bool value) {
    if (value == _titleFilterEnabled) return;
    _titleFilterEnabled = value;
    notifyListeners();
  }

  /// Minimum follower count for UP主 in recommendation feed.
  /// 0 means disabled (no filtering).
  int _minFollowerCount = 0;

  int get minFollowerCount => _minFollowerCount;

  set minFollowerCount(int value) {
    final clamped = value.clamp(0, 100000);
    if (clamped == _minFollowerCount) return;
    _minFollowerCount = clamped;
    notifyListeners();
  }

  /// Minimum view count for videos in recommendation feed.
  /// 0 means disabled (no filtering).
  int _minViewCount = 0;

  int get minViewCount => _minViewCount;

  set minViewCount(int value) {
    final clamped = value.clamp(0, 100000);
    if (clamped == _minViewCount) return;
    _minViewCount = clamped;
    notifyListeners();
  }

  /// Maximum age of videos in days for recommendation feed.
  /// 0 means disabled (no filtering).
  int _maxVideoAgeDays = 0;

  int get maxVideoAgeDays => _maxVideoAgeDays;

  set maxVideoAgeDays(int value) {
    final clamped = value.clamp(0, 365);
    if (clamped == _maxVideoAgeDays) return;
    _maxVideoAgeDays = clamped;
    notifyListeners();
  }

  /// Replaces all in-memory values after the persisted settings finish
  /// loading. This emits a single rebuild instead of one per setting.
  void replaceWith(AppSettings other) {
    _themeMode = other._themeMode;
    _minCommentLevel = other._minCommentLevel;
    _autoSkipSponsors = other._autoSkipSponsors;
    _hideAds = other._hideAds;
    _categoryBehaviors
      ..clear()
      ..addAll(other._categoryBehaviors);
    _titleFilterEnabled = other._titleFilterEnabled;
    _minFollowerCount = other._minFollowerCount;
    _minViewCount = other._minViewCount;
    _maxVideoAgeDays = other._maxVideoAgeDays;
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
    'themeMode': _themeMode.name,
    'minCommentLevel': _minCommentLevel,
    'autoSkipSponsors': _autoSkipSponsors,
    'hideAds': _hideAds,
    'categoryBehaviors': _categoryBehaviors.map((k, v) => MapEntry(k, v.name)),
    'titleFilterEnabled': _titleFilterEnabled,
    'minFollowerCount': _minFollowerCount,
    'minViewCount': _minViewCount,
    'maxVideoAgeDays': _maxVideoAgeDays,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    T enumValue<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.where((value) => value.name == raw).firstOrNull ?? fallback;

    final categoryBehaviorsRaw = json['categoryBehaviors'];
    final Map<String, CategoryBehavior> categoryBehaviors = {};
    if (categoryBehaviorsRaw is Map) {
      for (final entry in categoryBehaviorsRaw.entries) {
        if (entry.key is String && entry.value is String) {
          categoryBehaviors[entry.key as String] = enumValue(
            CategoryBehavior.values,
            entry.value,
            SponsorBlockService.defaultCategoryBehaviors[entry.key] ??
                CategoryBehavior.disabled,
          );
        }
      }
    }

    final settings = AppSettings();
    settings._themeMode = enumValue(
      ThemeMode.values,
      json['themeMode'],
      ThemeMode.dark,
    );
    settings._minCommentLevel =
        (json['minCommentLevel'] as num?)?.toInt().clamp(0, 4) ?? 0;
    settings._autoSkipSponsors = json['autoSkipSponsors'] as bool? ?? true;
    settings._hideAds = json['hideAds'] as bool? ?? true;
    settings._titleFilterEnabled = json['titleFilterEnabled'] as bool? ?? false;
    settings._minFollowerCount =
        (json['minFollowerCount'] as num?)?.toInt().clamp(0, 100000) ?? 0;
    settings._minViewCount =
        (json['minViewCount'] as num?)?.toInt().clamp(0, 100000) ?? 0;
    settings._maxVideoAgeDays =
        (json['maxVideoAgeDays'] as num?)?.toInt().clamp(0, 365) ?? 0;
    settings._categoryBehaviors.addAll(categoryBehaviors);
    return settings;
  }
}

/// Persists [AppSettings] to and from secure storage.
class AppSettingsStore {
  AppSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'app_settings_v1';
  final FlutterSecureStorage _storage;

  Future<AppSettings> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return AppSettings();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return AppSettings.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Corrupted data — fall back to defaults.
    }
    return AppSettings();
  }

  Future<void> save(AppSettings settings) =>
      _storage.write(key: _key, value: jsonEncode(settings.toJson()));
}

/// Convenience accessor for the nearest [AppSettings] above in the tree.
extension SettingsAccess on BuildContext {
  AppSettings get settings {
    final scope = dependOnInheritedWidgetOfExactType<_SettingsScope>();
    assert(scope != null, 'No SettingsProvider found in widget tree');
    return scope!.notifier!;
  }
}

class _SettingsScope extends InheritedNotifier<AppSettings> {
  const _SettingsScope({required super.notifier, required super.child});

  /// Wrap [child] with an [AppSettings] instance that descendants can read.
  static Widget wrap({required Widget child, AppSettings? settings}) {
    return _SettingsScope(notifier: settings ?? AppSettings(), child: child);
  }
}

/// Usage: wrap the root widget with `SettingsProvider(child: MyApp())`.
class SettingsProvider extends StatelessWidget {
  const SettingsProvider({super.key, required this.child, this.settings});

  final Widget child;
  final AppSettings? settings;

  @override
  Widget build(BuildContext context) {
    return _SettingsScope.wrap(child: child, settings: settings);
  }
}

// ---------------------------------------------------------------------------
// Settings Page
// ---------------------------------------------------------------------------

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.service,
    this.user,
    this.onLogout,
  });

  final BiliService service;
  final BiliUser? user;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final settings = context.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        children: [
          const SizedBox(height: 8),
          _SectionHeader(title: '外观'),
          _ThemeModeTile(settings: settings),
          const SizedBox(height: 24),
          _SectionHeader(title: '播放'),
          _AutoSkipSponsorsTile(settings: settings),
          _HideAdsTile(settings: settings),
          const SizedBox(height: 24),
          _SectionHeader(title: 'SponsorBlock 分类'),
          ...SponsorBlockService.allCategories.entries.map(
            (entry) => _CategoryBehaviorTile(
              settings: settings,
              category: entry.value,
            ),
          ),
          const SizedBox(height: 24),
          _SectionHeader(title: '内容过滤'),
          _TitleFilterTile(settings: settings),
          _MinFollowerTile(),
          _MinViewCountTile(),
          _MaxVideoAgeTile(),
          const SizedBox(height: 24),
          _SectionHeader(title: '评论'),
          _CommentLevelTile(settings: settings),
          const SizedBox(height: 24),
          _SectionHeader(title: '关于'),
          const _AboutTile(),
          if (user != null) ...[
            const SizedBox(height: 24),
            _SectionHeader(title: '账号'),
            _LogoutTile(onLogout: onLogout!),
          ] else ...[
            const SizedBox(height: 24),
            _SectionHeader(title: '账号'),
            const _NotLoggedInTile(),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      child: Text(
        title,
        style: TextStyle(
          color: isDark ? const Color(0xFFFB8EAC) : const Color(0xFFE55A7D),
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

class _AutoSkipSponsorsTile extends StatelessWidget {
  const _AutoSkipSponsorsTile({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.skip_next_rounded, size: 20, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '自动跳过广告',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    settings.autoSkipSponsors
                        ? '自动跳过视频中的赞助广告与自我推广片段'
                        : '禁用后将不会自动跳过广告片段',
                    style: TextStyle(color: descColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Switch(
              value: settings.autoSkipSponsors,
              activeThumbColor: const Color(0xFFFB7299),
              activeTrackColor: const Color(0x33FB7299),
              onChanged: (value) {
                settings.autoSkipSponsors = value;
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HideAdsTile extends StatelessWidget {
  const _HideAdsTile({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.block_rounded, size: 20, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '隐藏广告卡片',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    settings.hideAds ? '信息流中的广告卡片将被过滤' : '广告卡片将出现在信息流中',
                    style: TextStyle(color: descColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Switch(
              value: settings.hideAds,
              activeThumbColor: const Color(0xFFFB7299),
              activeTrackColor: const Color(0x33FB7299),
              onChanged: (value) {
                settings.hideAds = value;
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CommentLevelTile extends StatelessWidget {
  const _CommentLevelTile({required this.settings});
  final AppSettings settings;

  static const _levelLabels = ['关闭', 'Lv1', 'Lv2', 'Lv3', 'Lv4'];

  String _description(int level) {
    if (level == 0) return '不屏蔽任何评论';
    return '屏蔽 Lv$level 及以下的用户评论';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    final noteColor = isDark
        ? const Color(0xFF929CAC).withValues(alpha: 0.7)
        : const Color(0xFF8E8E93).withValues(alpha: 0.7);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.filter_list_rounded, size: 20, color: iconColor),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '评论等级屏蔽',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _description(settings.minCommentLevel),
              style: TextStyle(color: descColor, fontSize: 12),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _levelLabels.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final selected = settings.minCommentLevel == index;
                  return ChoiceChip(
                    selected: selected,
                    onSelected: (_) {
                      settings.minCommentLevel = index;
                    },
                    label: Text(
                      _levelLabels[index],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                },
              ),
            ),
            if (settings.isCommentFilterActive) ...[
              const SizedBox(height: 10),
              Text(
                '仅对第一层评论生效，回复暂不受影响。被屏蔽的评论可以手动点击查看。',
                style: TextStyle(color: noteColor, fontSize: 11, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryBehaviorTile extends StatelessWidget {
  const _CategoryBehaviorTile({required this.settings, required this.category});

  final AppSettings settings;
  final SponsorBlockCategory category;

  CategoryBehavior _currentBehavior() {
    return settings.categoryBehaviors[category.key] ?? category.defaultBehavior;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    final behavior = _currentBehavior();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: category.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.chineseName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _behaviorDescription(behavior),
                        style: TextStyle(color: descColor, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 3,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final option = _options[index];
                  final selected = behavior == option;
                  return ChoiceChip(
                    selected: selected,
                    onSelected: (_) {
                      settings.setCategoryBehavior(category.key, option);
                    },
                    label: Text(
                      _optionLabel(option),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _options = [
    CategoryBehavior.autoSkip,
    CategoryBehavior.mute,
    CategoryBehavior.disabled,
  ];

  String _optionLabel(CategoryBehavior b) {
    switch (b) {
      case CategoryBehavior.autoSkip:
        return '自动跳过';
      case CategoryBehavior.mute:
        return '静音';
      case CategoryBehavior.disabled:
        return '禁用';
      case CategoryBehavior.manualSkip:
        return '手动跳过';
    }
  }

  String _behaviorDescription(CategoryBehavior b) {
    switch (b) {
      case CategoryBehavior.autoSkip:
        return '自动跳过此类片段';
      case CategoryBehavior.mute:
        return '自动静音此类片段';
      case CategoryBehavior.disabled:
        return '不处理此类片段';
      case CategoryBehavior.manualSkip:
        return '显示跳过按钮';
    }
  }
}

class _TitleFilterTile extends StatelessWidget {
  const _TitleFilterTile({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.title_rounded, size: 20, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '标题过滤',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    settings.titleFilterEnabled ? '自动过滤赞助及推广类视频标题' : '不过滤视频标题',
                    style: TextStyle(color: descColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Switch(
              value: settings.titleFilterEnabled,
              activeThumbColor: const Color(0xFFFB7299),
              activeTrackColor: const Color(0x33FB7299),
              onChanged: (value) {
                settings.titleFilterEnabled = value;
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MinFollowerTile extends StatelessWidget {
  const _MinFollowerTile();

  @override
  Widget build(BuildContext context) {
    final settings = context.settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.people_outline_rounded,
                  size: 20,
                  color: Color(0xFF929CAC),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'UP 主最小粉丝数',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  settings.minFollowerCount == 0
                      ? '关闭'
                      : '≥ ${formatCount(settings.minFollowerCount)}',
                  style: TextStyle(
                    color: settings.minFollowerCount == 0
                        ? descColor
                        : const Color(0xFFFB7299),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              settings.minFollowerCount == 0
                  ? '不过滤小 UP 主'
                  : '过滤推荐流中粉丝数低于 ${settings.minFollowerCount} 的 UP 主',
              style: TextStyle(color: descColor, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Slider(
              value: settings.minFollowerCount.toDouble(),
              min: 0,
              max: 100000,
              divisions: 20,
              label: settings.minFollowerCount == 0
                  ? '关闭'
                  : '≥ ${formatCount(settings.minFollowerCount)}',
              activeColor: const Color(0xFFFB7299),
              inactiveColor: isDark
                  ? const Color(0x33FFFFFF)
                  : const Color(0x1A000000),
              onChanged: (value) {
                settings.minFollowerCount = value.round();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MinViewCountTile extends StatelessWidget {
  const _MinViewCountTile();

  @override
  Widget build(BuildContext context) {
    final settings = context.settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.play_circle_outline_rounded,
                  size: 20,
                  color: Color(0xFF929CAC),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '视频最小播放量',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  settings.minViewCount == 0
                      ? '关闭'
                      : '≥ ${formatCount(settings.minViewCount)}',
                  style: TextStyle(
                    color: settings.minViewCount == 0
                        ? descColor
                        : const Color(0xFFFB7299),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              settings.minViewCount == 0
                  ? '不过滤低播放量视频'
                  : '过滤推荐流中播放量低于 ${settings.minViewCount} 的视频',
              style: TextStyle(color: descColor, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Slider(
              value: settings.minViewCount.toDouble(),
              min: 0,
              max: 100000,
              divisions: 20,
              label: settings.minViewCount == 0
                  ? '关闭'
                  : '≥ ${formatCount(settings.minViewCount)}',
              activeColor: const Color(0xFFFB7299),
              inactiveColor: isDark
                  ? const Color(0x33FFFFFF)
                  : const Color(0x1A000000),
              onChanged: (value) {
                settings.minViewCount = value.round();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MaxVideoAgeTile extends StatelessWidget {
  const _MaxVideoAgeTile();

  @override
  Widget build(BuildContext context) {
    final settings = context.settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.schedule_outlined,
                  size: 20,
                  color: Color(0xFF929CAC),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '视频最大天数',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  settings.maxVideoAgeDays == 0
                      ? '关闭'
                      : '≤ ${settings.maxVideoAgeDays} 天',
                  style: TextStyle(
                    color: settings.maxVideoAgeDays == 0
                        ? descColor
                        : const Color(0xFFFB7299),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              settings.maxVideoAgeDays == 0
                  ? '不过滤旧视频'
                  : '过滤推荐流中发布时间超过 ${settings.maxVideoAgeDays} 天的视频',
              style: TextStyle(color: descColor, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Slider(
              value: settings.maxVideoAgeDays.toDouble(),
              min: 0,
              max: 365,
              divisions: 73,
              label: settings.maxVideoAgeDays == 0
                  ? '关闭'
                  : '≤ ${settings.maxVideoAgeDays} 天',
              activeColor: const Color(0xFFFB7299),
              inactiveColor: isDark
                  ? const Color(0x33FFFFFF)
                  : const Color(0x1A000000),
              onChanged: (value) {
                settings.maxVideoAgeDays = value.round();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutTile extends StatelessWidget {
  const _AboutTile();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 20, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bili Lite',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Flutter 哔哩哔哩轻量客户端',
                    style: TextStyle(color: descColor, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogoutTile extends StatelessWidget {
  const _LogoutTile({required this.onLogout});
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: InkWell(
        onTap: () async {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('退出登录？'),
              content: const Text('将删除这台设备上加密保存的哔哩哔哩会话。'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('退出'),
                ),
              ],
            ),
          );
          if (confirmed == true) {
            onLogout();
          }
        },
        borderRadius: BorderRadius.circular(18),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.logout_rounded, size: 20, color: Color(0xFFFF6B7A)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  '退出登录',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFF6B7A),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotLoggedInTile extends StatelessWidget {
  const _NotLoggedInTile();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.person_outline_rounded, size: 20, color: descColor),
            const SizedBox(width: 10),
            Text(
              '未登录',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: descColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final descColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              settings.themeMode == ThemeMode.dark
                  ? Icons.dark_mode_rounded
                  : Icons.light_mode_rounded,
              size: 20,
              color: const Color(0xFFFB7299),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '主题模式',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    settings.themeMode == ThemeMode.dark ? '深色主题' : '浅色主题',
                    style: TextStyle(color: descColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Switch(
              value: settings.themeMode == ThemeMode.light,
              activeThumbColor: const Color(0xFFFB7299),
              activeTrackColor: const Color(0x33FB7299),
              onChanged: (value) {
                settings.themeMode = value ? ThemeMode.light : ThemeMode.dark;
              },
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:collection';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:video_player/video_player.dart';

import 'models.dart';
import 'danmaku_window.dart';

class DanmakuSettings {
  const DanmakuSettings({
    this.enabled = true,
    this.opacity = 0.86,
    this.fontScale = 1,
    this.speed = 1,
    this.displayArea = 0.5,
    this.showScrolling = true,
    this.showTop = true,
    this.showBottom = true,
  });

  final bool enabled;
  final double opacity;
  final double fontScale;
  final double speed;
  final double displayArea;
  final bool showScrolling;
  final bool showTop;
  final bool showBottom;

  DanmakuSettings copyWith({
    bool? enabled,
    double? opacity,
    double? fontScale,
    double? speed,
    double? displayArea,
    bool? showScrolling,
    bool? showTop,
    bool? showBottom,
  }) => DanmakuSettings(
    enabled: enabled ?? this.enabled,
    opacity: opacity ?? this.opacity,
    fontScale: fontScale ?? this.fontScale,
    speed: speed ?? this.speed,
    displayArea: displayArea ?? this.displayArea,
    showScrolling: showScrolling ?? this.showScrolling,
    showTop: showTop ?? this.showTop,
    showBottom: showBottom ?? this.showBottom,
  );

  Map<String, Object> toJson() => {
    'enabled': enabled,
    'opacity': opacity,
    'fontScale': fontScale,
    'speed': speed,
    'displayArea': displayArea,
    'showScrolling': showScrolling,
    'showTop': showTop,
    'showBottom': showBottom,
  };

  factory DanmakuSettings.fromJson(Map<String, dynamic> json) {
    double number(String key, double fallback) =>
        json[key] is num ? (json[key] as num).toDouble() : fallback;
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    return DanmakuSettings(
      enabled: flag('enabled', true),
      opacity: number('opacity', 0.86).clamp(0.2, 1),
      fontScale: number('fontScale', 1).clamp(0.75, 1.5),
      speed: number('speed', 1).clamp(0.65, 1.5),
      displayArea: number('displayArea', 0.5).clamp(0.25, 1),
      showScrolling: flag('showScrolling', true),
      showTop: flag('showTop', true),
      showBottom: flag('showBottom', true),
    );
  }
}

class DanmakuSettingsStore {
  DanmakuSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? FlutterSecureStorage();

  static const _key = 'danmaku_settings_v1';
  final FlutterSecureStorage _storage;

  Future<DanmakuSettings> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return const DanmakuSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return DanmakuSettings.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Invalid or unavailable non-sensitive preferences use safe defaults.
    }
    return const DanmakuSettings();
  }

  Future<void> save(DanmakuSettings settings) =>
      _storage.write(key: _key, value: jsonEncode(settings.toJson()));
}

class DanmakuOverlay extends StatefulWidget {
  const DanmakuOverlay({
    super.key,
    required this.controller,
    required this.items,
    required this.settings,
  });

  final VideoPlayerController controller;
  final List<DanmakuItem> items;
  final DanmakuSettings settings;

  @override
  State<DanmakuOverlay> createState() => _DanmakuOverlayState();
}

/// Caps animated danmaku painting at 30 fps. Text remains smooth at this rate,
/// while avoiding 60/90/120 repaint requests per second on high-refresh phones.
class DanmakuFrameLimiter {
  // Slightly below 33.3 ms so a 60 Hz display paints every second vsync
  // instead of occasionally waiting for a third one due to rounding.
  static const _minimumInterval = Duration(milliseconds: 30);
  Duration? _lastPaint;

  bool shouldPaint(Duration elapsed) {
    final lastPaint = _lastPaint;
    if (lastPaint == null ||
        elapsed < lastPaint ||
        elapsed - lastPaint >= _minimumInterval) {
      _lastPaint = elapsed;
      return true;
    }
    return false;
  }

  void reset() => _lastPaint = null;
}

class _DanmakuOverlayState extends State<DanmakuOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final _DanmakuPlaybackClock _clock;
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);
  final _DanmakuTextCache _textCache = _DanmakuTextCache();
  final DanmakuFrameLimiter _frameLimiter = DanmakuFrameLimiter();

  @override
  void initState() {
    super.initState();
    _clock = _DanmakuPlaybackClock(widget.controller.value);
    widget.controller.addListener(_onControllerChanged);
    _ticker = createTicker((elapsed) {
      if (mounted &&
          widget.settings.enabled &&
          widget.controller.value.isPlaying &&
          !widget.controller.value.isBuffering &&
          _frameLimiter.shouldPaint(elapsed)) {
        _repaint.value++;
      }
    });
    _updateTicker();
  }

  @override
  void didUpdateWidget(covariant DanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _clock.sync(widget.controller.value);
    }
    if (!identical(oldWidget.items, widget.items) ||
        oldWidget.settings.fontScale != widget.settings.fontScale ||
        oldWidget.settings.opacity != widget.settings.opacity) {
      _textCache.clear();
    }
    _updateTicker();
    _repaint.value++;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _ticker.dispose();
    _textCache.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    _clock.sync(widget.controller.value);
    _updateTicker();
    // Playback ticks are driven by the vsync ticker. While paused, controller
    // notifications keep danmaku in sync after a seek without rebuilding UI.
    if (mounted &&
        (!widget.controller.value.isPlaying ||
            widget.controller.value.isBuffering)) {
      _repaint.value++;
    }
  }

  void _updateTicker() {
    final value = widget.controller.value;
    final shouldRun =
        widget.settings.enabled && value.isPlaying && !value.isBuffering;
    if (shouldRun && !_ticker.isActive) {
      _frameLimiter.reset();
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.settings.enabled || widget.items.isEmpty) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          isComplex: true,
          willChange: true,
          painter: _DanmakuPainter(
            controller: widget.controller,
            clock: _clock,
            items: widget.items,
            settings: widget.settings,
            cache: _textCache,
            repaint: _repaint,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _DanmakuPlaybackClock {
  _DanmakuPlaybackClock(VideoPlayerValue value) {
    sync(value);
  }

  final Stopwatch _elapsed = Stopwatch();
  int _positionMs = 0;
  double _speed = 1;

  void sync(VideoPlayerValue value) {
    _positionMs = value.position.inMilliseconds;
    _speed = value.playbackSpeed;
    _elapsed
      ..reset()
      ..stop();
    if (value.isPlaying && !value.isBuffering) _elapsed.start();
  }

  int get positionMs =>
      _positionMs + (_elapsed.elapsedMilliseconds * _speed).round();
}

class _CacheKey {
  const _CacheKey(this.index, this.itemId);

  final int index;
  final String itemId;

  @override
  bool operator ==(Object other) =>
      other is _CacheKey && other.index == index && other.itemId == itemId;

  @override
  int get hashCode => Object.hash(index, itemId);
}

class _DanmakuTextCache {
  static const _capacity = 256;
  final LinkedHashMap<_CacheKey, TextPainter> _values = LinkedHashMap();

  TextPainter text(int index, DanmakuItem item, DanmakuSettings settings) {
    final key = _CacheKey(index, item.id);
    final cached = _values.remove(key);
    if (cached != null) {
      _values[key] = cached;
      return cached;
    }
    if (_values.length >= _capacity) {
      final oldest = _values.keys.first;
      _values.remove(oldest)?.dispose();
    }
    final fontSize = (15 * settings.fontScale * (item.fontSize / 25))
        .clamp(10, 32)
        .toDouble();
    final painter = TextPainter(
      text: TextSpan(
        text: item.text,
        style: TextStyle(
          color: Color(
            0xFF000000 | item.colorValue,
          ).withValues(alpha: settings.opacity),
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          shadows: const [
            Shadow(color: Colors.black, blurRadius: 2),
            Shadow(color: Colors.black, offset: Offset(1, 1)),
          ],
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    _values[key] = painter;
    return painter;
  }

  void clear() {
    for (final painter in _values.values) {
      painter.dispose();
    }
    _values.clear();
  }

  void dispose() => clear();
}

class _DanmakuPainter extends CustomPainter {
  _DanmakuPainter({
    required this.controller,
    required this.clock,
    required this.items,
    required this.settings,
    required this.cache,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final VideoPlayerController controller;
  final _DanmakuPlaybackClock clock;
  final List<DanmakuItem> items;
  final DanmakuSettings settings;
  final _DanmakuTextCache cache;

  bool _isVisibleType(DanmakuType type) => switch (type) {
    DanmakuType.top => settings.showTop,
    DanmakuType.bottom => settings.showBottom,
    DanmakuType.scrolling || DanmakuType.reverse => settings.showScrolling,
  };

  @override
  void paint(Canvas canvas, Size size) {
    if (!settings.enabled || items.isEmpty || size.isEmpty) return;
    final position = clock.positionMs;
    final scrollingDuration = (8000 / settings.speed).round();
    final fixedDuration = (4000 / settings.speed).round();
    final maxDuration = scrollingDuration > fixedDuration
        ? scrollingDuration
        : fixedDuration;
    final window = visibleDanmakuWindow(
      items,
      positionMs: position,
      lookbackMs: maxDuration,
    );
    final areaHeight = size.height * settings.displayArea;
    var drawn = 0;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, areaHeight));
    for (var index = window.start; index < window.end; index++) {
      final item = items[index];
      if (!_isVisibleType(item.type)) continue;
      final duration = switch (item.type) {
        DanmakuType.top || DanmakuType.bottom => fixedDuration,
        _ => scrollingDuration,
      };
      final age = position - item.timeMs;
      if (age < 0 || age > duration) continue;

      final text = cache.text(index, item, settings);
      final lineHeight = text.height + 7;
      final laneCount = (areaHeight / lineHeight).floor().clamp(1, 30);
      // Avoid pathological bursts overwhelming either a virtual device or a
      // low-end phone while retaining three comments per visible lane.
      if (drawn >= laneCount * 3) break;
      final lane = (item.id.hashCode & 0x7fffffff) % laneCount;
      final progress = age / duration;
      final top = switch (item.type) {
        DanmakuType.bottom => areaHeight - (lane + 1) * lineHeight,
        _ => lane * lineHeight,
      };
      final left = switch (item.type) {
        DanmakuType.scrolling =>
          size.width - progress * (size.width + text.width),
        DanmakuType.reverse =>
          -text.width + progress * (size.width + text.width),
        _ => (size.width - text.width) / 2,
      };
      text.paint(canvas, Offset(left, top));
      drawn++;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DanmakuPainter oldDelegate) =>
      !identical(items, oldDelegate.items) ||
      controller != oldDelegate.controller ||
      settings != oldDelegate.settings;
}

Future<void> showDanmakuSettingsSheet({
  required BuildContext context,
  required DanmakuSettings initial,
  required int itemCount,
  required ValueChanged<DanmakuSettings> onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: const Color(0xFF151923),
  builder: (context) {
    var settings = initial;
    return StatefulBuilder(
      builder: (context, setModalState) {
        void update(DanmakuSettings next) {
          setModalState(() => settings = next);
          onChanged(next);
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0x44FFFFFF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '弹幕设置',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '已加载 $itemCount 条',
                      style: const TextStyle(
                        color: Color(0xFF818B9C),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示弹幕'),
                  subtitle: const Text('关闭后仍保留其他设置'),
                  value: settings.enabled,
                  onChanged: (value) =>
                      update(settings.copyWith(enabled: value)),
                ),
                _SettingSlider(
                  title: '不透明度',
                  value: settings.opacity,
                  min: 0.2,
                  max: 1,
                  label: '${(settings.opacity * 100).round()}%',
                  onChanged: (value) =>
                      update(settings.copyWith(opacity: value)),
                ),
                _SettingSlider(
                  title: '字号',
                  value: settings.fontScale,
                  min: 0.75,
                  max: 1.5,
                  label: '${(settings.fontScale * 100).round()}%',
                  onChanged: (value) =>
                      update(settings.copyWith(fontScale: value)),
                ),
                const SizedBox(height: 12),
                const Text(
                  '速度',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in const [
                      (0.75, '慢'),
                      (1.0, '标准'),
                      (1.35, '快'),
                    ])
                      ChoiceChip(
                        selected: (settings.speed - option.$1).abs() < 0.01,
                        label: Text(option.$2),
                        onSelected: (_) =>
                            update(settings.copyWith(speed: option.$1)),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  '显示区域',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in const [
                      (0.25, '1/4 屏'),
                      (0.5, '半屏'),
                      (0.75, '3/4 屏'),
                      (1.0, '全屏'),
                    ])
                      ChoiceChip(
                        selected:
                            (settings.displayArea - option.$1).abs() < 0.01,
                        label: Text(option.$2),
                        onSelected: (_) =>
                            update(settings.copyWith(displayArea: option.$1)),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  '弹幕类型',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      selected: settings.showScrolling,
                      label: const Text('滚动'),
                      onSelected: (value) =>
                          update(settings.copyWith(showScrolling: value)),
                    ),
                    FilterChip(
                      selected: settings.showTop,
                      label: const Text('顶部'),
                      onSelected: (value) =>
                          update(settings.copyWith(showTop: value)),
                    ),
                    FilterChip(
                      selected: settings.showBottom,
                      label: const Text('底部'),
                      onSelected: (value) =>
                          update(settings.copyWith(showBottom: value)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  },
);

class _SettingSlider extends StatelessWidget {
  const _SettingSlider({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final String label;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: Color(0xFF929CAC), fontSize: 11),
            ),
          ],
        ),
        Slider(value: value, min: min, max: max, onChanged: onChanged),
      ],
    );
  }
}

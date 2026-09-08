import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

enum VideoDecodeMode { auto, hardware, software }

String videoDecodeModeLabel(VideoDecodeMode mode) => switch (mode) {
  VideoDecodeMode.auto => '自动',
  VideoDecodeMode.hardware => '硬件解码',
  VideoDecodeMode.software => '软件解码',
};

class PlaybackSettings {
  const PlaybackSettings({
    this.preferredQuality = 80,
    this.codec = VideoCodecPreference.auto,
    this.decodeMode = VideoDecodeMode.auto,
    this.speed = 1,
    this.powerSaving = true,
  });

  final int preferredQuality;
  final VideoCodecPreference codec;
  final VideoDecodeMode decodeMode;
  final double speed;
  final bool powerSaving;

  int get effectivePreferredQuality =>
      powerSaving && preferredQuality > 64 ? 64 : preferredQuality;

  PlaybackSettings copyWith({
    int? preferredQuality,
    VideoCodecPreference? codec,
    VideoDecodeMode? decodeMode,
    double? speed,
    bool? powerSaving,
  }) => PlaybackSettings(
    preferredQuality: preferredQuality ?? this.preferredQuality,
    codec: codec ?? this.codec,
    decodeMode: decodeMode ?? this.decodeMode,
    speed: speed ?? this.speed,
    powerSaving: powerSaving ?? this.powerSaving,
  );

  Map<String, Object> toJson() => {
    'preferredQuality': preferredQuality,
    'codec': codec.name,
    'decodeMode': decodeMode.name,
    'speed': speed,
    'powerSaving': powerSaving,
  };

  factory PlaybackSettings.fromJson(Map<String, dynamic> json) {
    T enumValue<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.where((value) => value.name == raw).firstOrNull ?? fallback;
    final quality = json['preferredQuality'] is num
        ? (json['preferredQuality'] as num).toInt()
        : 80;
    final speed = json['speed'] is num
        ? (json['speed'] as num).toDouble()
        : 1.0;
    return PlaybackSettings(
      preferredQuality: quality.clamp(16, 127),
      codec: enumValue(
        VideoCodecPreference.values,
        json['codec'],
        VideoCodecPreference.auto,
      ),
      decodeMode: enumValue(
        VideoDecodeMode.values,
        json['decodeMode'],
        VideoDecodeMode.auto,
      ),
      speed: const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0].contains(speed)
          ? speed
          : 1.0,
      // Settings saved by older versions are migrated to the cooler default.
      powerSaving: json['powerSaving'] is bool
          ? json['powerSaving'] as bool
          : true,
    );
  }
}

class PlaybackSettingsStore {
  PlaybackSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'playback_settings_v1';
  final FlutterSecureStorage _storage;

  Future<PlaybackSettings> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return const PlaybackSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return PlaybackSettings.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Invalid or unavailable non-sensitive preferences use safe defaults.
    }
    return const PlaybackSettings();
  }

  Future<void> save(PlaybackSettings settings) =>
      _storage.write(key: _key, value: jsonEncode(settings.toJson()));
}

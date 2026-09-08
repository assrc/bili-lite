import 'package:bili_lite/src/playback_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('power saving playback caps an older 1080P preference at 720P', () {
    final settings = PlaybackSettings.fromJson({
      'preferredQuality': 80,
      'codec': 'auto',
      'decodeMode': 'auto',
      'speed': 1.0,
    });

    expect(settings.powerSaving, isTrue);
    expect(settings.effectivePreferredQuality, 64);
  });

  test('disabling power saving restores the preferred quality', () {
    final settings = const PlaybackSettings(
      preferredQuality: 80,
    ).copyWith(powerSaving: false);

    expect(settings.effectivePreferredQuality, 80);
  });
}

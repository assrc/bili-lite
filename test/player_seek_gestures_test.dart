import 'package:bili_lite/src/player_seek_gesture_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSurface({
    required ValueChanged<Duration> onSeek,
    ValueChanged<Duration?>? onPreviewChanged,
    VoidCallback? onPause,
    VoidCallback? onPlay,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 225,
            child: PlayerSeekGestureLayer(
              currentPosition: () => const Duration(seconds: 50),
              videoDuration: () => const Duration(minutes: 5),
              isPlaying: () => true,
              onSeek: onSeek,
              onPreviewChanged: onPreviewChanged ?? (_) {},
              onPause: onPause ?? () {},
              onPlay: onPlay ?? () {},
              onTap: () {},
              onTogglePlayPause: () {},
              child: const ColoredBox(
                key: Key('video-surface'),
                color: Colors.black,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('horizontal drag on video previews and commits a seek', (
    tester,
  ) async {
    final previews = <Duration?>[];
    final seeks = <Duration>[];
    var pauses = 0;
    var plays = 0;
    await tester.pumpWidget(
      buildSurface(
        onSeek: seeks.add,
        onPreviewChanged: previews.add,
        onPause: () => pauses++,
        onPlay: () => plays++,
      ),
    );

    await tester.drag(
      find.byKey(const Key('video-surface')),
      const Offset(100, 0),
    );
    await tester.pump();

    expect(previews.whereType<Duration>(), isNotEmpty);
    expect(seeks, hasLength(1));
    expect(seeks.single, greaterThan(const Duration(seconds: 50)));
    expect(pauses, 1);
    expect(plays, 1);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets(
    'repeated right-side double taps seek 5, 10, 20, then 30 seconds',
    (tester) async {
      final seeks = <Duration>[];
      await tester.pumpWidget(buildSurface(onSeek: seeks.add));
      const point = Offset(350, 100);

      for (var index = 0; index < 4; index++) {
        await tester.tapAt(point);
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(point);
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(seeks, const [
        Duration(seconds: 55),
        Duration(seconds: 60),
        Duration(seconds: 70),
        Duration(seconds: 80),
      ]);
      expect(find.text('+30 秒'), findsOneWidget);
    },
  );

  testWidgets('left-side double tap seeks backward from the current position', (
    tester,
  ) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(buildSurface(onSeek: seeks.add));

    await tester.tapAt(const Offset(50, 100));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(const Offset(50, 100));
    await tester.pump();

    expect(seeks, const [Duration(seconds: 45)]);
    expect(find.text('-5 秒'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
  });
}

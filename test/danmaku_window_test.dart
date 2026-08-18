import 'package:bili_lite/src/danmaku_window.dart';
import 'package:bili_lite/src/models.dart';
import 'package:test/test.dart';

DanmakuItem _item(int timeMs) => DanmakuItem(
  id: '$timeMs',
  timeMs: timeMs,
  type: DanmakuType.scrolling,
  fontSize: 25,
  colorValue: 0xFFFFFF,
  text: '弹幕 $timeMs',
);

void main() {
  test('selects only the active time window from a long video', () {
    final items = List.generate(100000, (index) => _item(index * 100));

    final window = visibleDanmakuWindow(
      items,
      positionMs: 5000000,
      lookbackMs: 8000,
    );

    expect(window.start, 49920);
    expect(window.end, 50001);
    expect(window.end - window.start, 81);
  });

  test('includes comments exactly at the current position', () {
    final items = [_item(1000), _item(2000), _item(3000)];

    final window = visibleDanmakuWindow(
      items,
      positionMs: 2000,
      lookbackMs: 1000,
    );

    expect(window.start, 0);
    expect(window.end, 2);
  });
}

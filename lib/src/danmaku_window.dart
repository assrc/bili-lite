import 'models.dart';

class DanmakuWindow {
  const DanmakuWindow(this.start, this.end);

  final int start;
  final int end;
}

DanmakuWindow visibleDanmakuWindow(
  List<DanmakuItem> sortedItems, {
  required int positionMs,
  required int lookbackMs,
}) {
  int lowerBound(int target) {
    var low = 0;
    var high = sortedItems.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (sortedItems[middle].timeMs < target) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  return DanmakuWindow(
    lowerBound(positionMs - lookbackMs),
    lowerBound(positionMs + 1),
  );
}

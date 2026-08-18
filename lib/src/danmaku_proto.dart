import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';

List<DanmakuItem> parseDanmakuSegment(List<int> bytes) {
  final reader = _ProtoReader(Uint8List.fromList(bytes));
  final items = <DanmakuItem>[];
  while (!reader.isAtEnd) {
    final key = reader.readVarint();
    final field = key >> 3;
    final wireType = key & 7;
    if (field == 1 && wireType == 2) {
      final item = _parseElement(reader.readBytes());
      if (item != null) items.add(item);
    } else {
      reader.skip(wireType);
    }
  }
  return items;
}

DanmakuItem? _parseElement(Uint8List bytes) {
  final reader = _ProtoReader(bytes);
  var numericId = 0;
  var progress = 0;
  var mode = 1;
  var fontSize = 25;
  var color = 0xFFFFFF;
  var content = '';
  var idString = '';

  while (!reader.isAtEnd) {
    final key = reader.readVarint();
    final field = key >> 3;
    final wireType = key & 7;
    if (wireType == 0) {
      final value = reader.readVarint();
      switch (field) {
        case 1:
          numericId = value;
          break;
        case 2:
          progress = value;
          break;
        case 3:
          mode = value;
          break;
        case 4:
          fontSize = value;
          break;
        case 5:
          color = value;
          break;
      }
    } else if (wireType == 2 && (field == 7 || field == 12)) {
      final value = utf8.decode(reader.readBytes(), allowMalformed: true);
      if (field == 7) {
        content = value;
      } else {
        idString = value;
      }
    } else {
      reader.skip(wireType);
    }
  }

  if (content.trim().isEmpty || mode == 7 || mode == 8 || mode == 9) {
    return null;
  }
  final type = switch (mode) {
    4 => DanmakuType.bottom,
    5 => DanmakuType.top,
    6 => DanmakuType.reverse,
    _ => DanmakuType.scrolling,
  };
  return DanmakuItem(
    id: idString.isNotEmpty ? idString : numericId.toString(),
    timeMs: progress,
    type: type,
    fontSize: fontSize.toDouble(),
    colorValue: color,
    text: content.trim(),
  );
}

class _ProtoReader {
  _ProtoReader(this.bytes);

  final Uint8List bytes;
  int offset = 0;

  bool get isAtEnd => offset >= bytes.length;

  int readVarint() {
    var result = 0;
    var shift = 0;
    while (offset < bytes.length && shift < 70) {
      final byte = bytes[offset++];
      result |= (byte & 0x7F) << shift;
      if ((byte & 0x80) == 0) return result;
      shift += 7;
    }
    throw const FormatException('Invalid protobuf varint');
  }

  Uint8List readBytes() {
    final length = readVarint();
    final end = offset + length;
    if (length < 0 || end > bytes.length) {
      throw const FormatException('Invalid protobuf length');
    }
    final value = Uint8List.sublistView(bytes, offset, end);
    offset = end;
    return value;
  }

  void skip(int wireType) {
    switch (wireType) {
      case 0:
        readVarint();
        break;
      case 1:
        offset += 8;
        break;
      case 2:
        final length = readVarint();
        offset += length;
        break;
      case 5:
        offset += 4;
        break;
      default:
        throw FormatException('Unsupported protobuf wire type: $wireType');
    }
    if (offset > bytes.length) {
      throw const FormatException('Protobuf field exceeds input');
    }
  }
}

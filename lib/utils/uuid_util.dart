import 'dart:math';

/// Generates an RFC 4122 v4 UUID without external dependencies.
String generateUuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;

  String hexRange(int start, int end) {
    final buffer = StringBuffer();
    for (var i = start; i < end; i++) {
      buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  return '${hexRange(0, 4)}-${hexRange(4, 6)}-${hexRange(6, 8)}-${hexRange(8, 10)}-${hexRange(10, 16)}';
}

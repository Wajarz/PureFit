import 'dart:convert';

/// Ubah aliran byte Server-Sent Events menjadi event JSON.
///
/// Format yang dikirim Edge Function `ai-coach`:
///   data: {"type":"delta","text":"..."}\n\n
Stream<Map<String, dynamic>> parseSseEvents(Stream<List<int>> bytes) async* {
  final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());
  final buffer = StringBuffer();

  Map<String, dynamic>? flush() {
    if (buffer.isEmpty) return null;
    final raw = buffer.toString();
    buffer.clear();
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  await for (final line in lines) {
    if (line.isEmpty) {
      final event = flush();
      if (event != null) yield event;
      continue;
    }
    if (line.startsWith(':')) continue; // komentar / keep-alive
    if (line.startsWith('data:')) {
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write(line.substring(5).trimLeft());
    }
  }
  final last = flush();
  if (last != null) yield last;
}

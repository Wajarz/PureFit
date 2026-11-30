import 'package:flutter/material.dart';

/// Potongan teks dengan penanda tebal.
typedef TextSegment = ({String text, bool bold});

/// Pecah teks berdasarkan penanda **tebal** ala Markdown.
List<TextSegment> parseBoldSegments(String input) {
  final segments = <TextSegment>[];
  final pattern = RegExp(r'\*\*(.+?)\*\*');
  var index = 0;
  for (final match in pattern.allMatches(input)) {
    if (match.start > index) {
      segments.add((text: input.substring(index, match.start), bold: false));
    }
    segments.add((text: match.group(1)!, bold: true));
    index = match.end;
  }
  if (index < input.length) {
    segments.add((text: input.substring(index), bold: false));
  }
  return segments;
}

/// Render Markdown sederhana dari AI: paragraf, daftar (-, *, 1.), heading,
/// dan teks **tebal**.
class FormattedMessage extends StatelessWidget {
  final String text;
  final TextStyle style;

  const FormattedMessage({super.key, required this.text, required this.style});

  static final _bullet = RegExp(r'^\s*[-*•]\s+');
  static final _numbered = RegExp(r'^\s*(\d+)[.)]\s+');
  static final _heading = RegExp(r'^\s*#{1,6}\s+');

  TextSpan _inline(String line, TextStyle base) {
    return TextSpan(
      style: base,
      children: [
        for (final segment in parseBoldSegments(line))
          TextSpan(
            text: segment.text,
            style: segment.bold ? const TextStyle(fontWeight: FontWeight.w500) : null,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final rawLine in text.trimRight().split('\n')) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 6));
        continue;
      }
      final bullet = _bullet.firstMatch(line);
      final numbered = _numbered.firstMatch(line);
      if (bullet != null || numbered != null) {
        final marker = bullet != null ? '•' : '${numbered!.group(1)}.';
        final content = line.substring((bullet ?? numbered)!.end);
        children.add(Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: bullet != null ? 14 : 20,
                child: Text(marker, style: style.copyWith(fontWeight: FontWeight.w500)),
              ),
              Expanded(child: Text.rich(_inline(content, style))),
            ],
          ),
        ));
        continue;
      }
      if (_heading.hasMatch(line)) {
        children.add(Text.rich(_inline(
          line.replaceFirst(_heading, ''),
          style.copyWith(fontWeight: FontWeight.w500),
        )));
        continue;
      }
      children.add(Text.rich(_inline(line, style)));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

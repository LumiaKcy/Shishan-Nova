import 'package:html/parser.dart' as html;

/// Native text rendering; preserve paragraphs without running upstream HTML.
String libraryDescription(String source) {
  final fragment = html.parseFragment(
    source.replaceAll(
      RegExp(r'<br\s*/?>|</(?:p|div|li)>', caseSensitive: false),
      '\n',
    ),
  );
  for (final node in fragment.querySelectorAll('script,style,iframe')) {
    node.remove();
  }
  return (fragment.text ?? '').trim();
}

/// Tokenizes the Dart subset needed for entry points and library annotations.
/// Quoted text and comments cannot introduce declarations or change nesting.
final class SourceScanner {
  SourceScanner(this.source);

  final String source;
  int _offset = 0;

  static final _word = RegExp(r'[a-zA-Z_$][a-zA-Z_$0-9]*|[0-9]+(?:\.[0-9]+)?');
  static final _lineEnd = RegExp(r'[\r\n]');

  List<String> scan() {
    final tokens = <String>[];
    while (_offset < source.length) {
      final token = _next();
      if (token != null) tokens.add(token);
    }
    return tokens;
  }

  bool _at(String text) => source.startsWith(text, _offset);

  String? _next() {
    final start = _offset;
    final char = source[_offset];
    if (char.trim().isEmpty) {
      _offset++;
      return null;
    }
    if (_at('//') || (_offset == 0 && _at('#!'))) {
      final end = source.indexOf(_lineEnd, _offset);
      _offset = end < 0 ? source.length : end;
      return null;
    }
    if (_at('/*')) {
      _comment();
      return null;
    }
    final raw = _at("r'") || _at('r"');
    if (raw || char == '"' || char == "'") {
      if (raw) _offset++;
      _string(raw);
    } else {
      _offset = _word.matchAsPrefix(source, _offset)?.end ?? _offset + 1;
    }
    return source.substring(start, _offset);
  }

  void _comment() {
    _offset += 2;
    var depth = 1;
    while (_offset < source.length) {
      if (_at('/*')) {
        depth++;
        _offset += 2;
      } else if (_at('*/')) {
        _offset += 2;
        if (--depth == 0) return;
      } else {
        _offset++;
      }
    }
    throw const FormatException('Unclosed block comment');
  }

  void _string(bool raw) {
    final quote = source[_offset];
    final end = _at(quote * 3) ? quote * 3 : quote;
    _offset += end.length;
    while (_offset < source.length) {
      if (_at(end)) {
        _offset += end.length;
        return;
      }
      if (!raw && _at(r'\')) {
        _offset += 2;
      } else if (!raw && _at(r'${')) {
        _offset += 2;
        var depth = 1;
        while (_offset < source.length && depth > 0) {
          final token = _next();
          if (token == '{') depth++;
          if (token == '}') depth--;
        }
      } else {
        _offset++;
      }
    }
    throw const FormatException('Unclosed string');
  }
}

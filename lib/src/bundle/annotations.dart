/// Converts literal annotation arguments only. Project constants, interpolated
/// strings and arbitrary expressions must stay in the original library.
final class LibraryAnnotations {
  LibraryAnnotations(this.tokens);

  final List<String> tokens;
  int _offset = 0;

  Map<String, String> groupArguments() {
    final result = <String, String>{};
    while (_take('@')) {
      final (key, value) = switch (_next()) {
        'Skip' => ('skip', _skip()),
        'TestOn' => ('testOn', _singleString()),
        'Tags' => ('tags', _tags()),
        'Timeout' => ('timeout', _timeout()),
        _ => throw const FormatException('Unsupported annotation'),
      };
      if (result.containsKey(key)) {
        throw FormatException('Repeated $key annotation');
      }
      result[key] = value;
    }
    return result;
  }

  String _skip() {
    _expect('(');
    if (_take(')')) return 'true';
    final value = _literal();
    _endCall();
    return value;
  }

  String _singleString() {
    _expect('(');
    final value = _literal();
    _endCall();
    return value;
  }

  String _tags() {
    _expect('(');
    _take('const');
    if (_take('<')) {
      _expect('String');
      _expect('>');
    }
    _expect('[');
    final tags = <String>[];
    while (!_take(']')) {
      tags.add(_literal());
      if (!_take(',')) {
        _expect(']');
        break;
      }
    }
    _endCall();
    return '[${tags.join(', ')}]';
  }

  String _timeout() {
    if (_take('.')) {
      if (_take('none')) return 'api.Timeout.none';
      _expect('factor');
      _expect('(');
      final factor = _next();
      if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(factor)) {
        throw const FormatException('Invalid timeout factor');
      }
      _endCall();
      return 'api.Timeout.factor($factor)';
    }
    _expect('(');
    _take('const');
    _expect('Duration');
    _expect('(');
    final parts = <String>[];
    const units = {
      'days',
      'hours',
      'minutes',
      'seconds',
      'milliseconds',
      'microseconds',
    };
    while (!_take(')')) {
      final unit = _next();
      _expect(':');
      final amount = _next();
      if (!units.contains(unit) || int.tryParse(amount) == null) {
        throw const FormatException('Invalid timeout duration');
      }
      parts.add('$unit: $amount');
      if (!_take(',')) {
        _expect(')');
        break;
      }
    }
    _endCall();
    return 'api.Timeout(Duration(${parts.join(', ')}))';
  }

  String _literal() {
    final value = _next();
    if (!RegExp('^r?["\']').hasMatch(value) ||
        (!value.startsWith('r') && value.contains(r'$'))) {
      throw const FormatException('Expected a literal string');
    }
    return value;
  }

  void _endCall() {
    _take(',');
    _expect(')');
  }

  bool _take(String token) {
    if (_offset == tokens.length || tokens[_offset] != token) return false;
    _offset++;
    return true;
  }

  void _expect(String token) {
    if (!_take(token)) throw FormatException('Expected $token');
  }

  String _next() {
    if (_offset == tokens.length) {
      throw const FormatException('Unexpected end of annotation');
    }
    return tokens[_offset++];
  }
}
